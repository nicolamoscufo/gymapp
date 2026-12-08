import 'engine.dart';
import 'evidence.dart';

/// Ordinal self-reports, not a medical assessment or readiness score.
class RecoveryReview {
  final String decision;
  final String reason;
  final Map<String, int> recentFlags;
  final Map<String, int> weeklyMedians;

  RecoveryReview(this.decision, this.reason, {
    Map<String, int> recentFlags = const {},
    Map<String, int> weeklyMedians = const {},
  }) : recentFlags = Map.unmodifiable(recentFlags),
       weeklyMedians = Map.unmodifiable(weeklyMedians);

  bool get planChanged => false;
  List<ScientificEvidence> get evidence =>
      resolveScientificEvidence(['E68', 'E69']);
}

class RecoveryIntelligence {
  const RecoveryIntelligence();

  static const _ratings = ['sleep_quality', 'readiness', 'stress', 'soreness'];
  static const _keys = {
    'date', 'pain', 'concerning_symptoms',
    'sleep_quality', 'readiness', 'stress', 'soreness',
  };

  static DateTime? _date(Object? x) {
    if (x is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(x)) {
      return null;
    }
    final d = DateTime.tryParse('${x}T00:00:00Z');
    if (d == null || d.year < 1 ||
        d.toIso8601String().substring(0, 10) != x) {
      return null;
    }
    return d;
  }

  /// asOf is supplied by the trusted local caller, not an LLM.
  /// Require the last check-in to be current; Python did not enforce this.
  RecoveryReview review(ScientificProfile profile, Object? logs, {
    required String asOf,
  }) {
    if (logs is! List || logs.length > 90 || !logs.every((x) => x is Map)) {
      return RecoveryReview('blocked', 'invalid check-ins');
    }
    final recent = logs.skip(logs.length > 7 ? logs.length - 7 : 0)
        .cast<Map>().toList();
    if (profile.acutePain || recent.any((x) =>
        x['pain'] == true || x['concerning_symptoms'] == true)) {
      return RecoveryReview('stop_and_seek_assessment',
          'pain or concerning symptoms; no automated modification');
    }
    try {
      profile.check();
    } on FormatException catch (err) {
      return RecoveryReview('blocked', err.message);
    }
    if (profile.recovery == 'poor') {
      return RecoveryReview('review_recovery', 'profile reports poor recovery');
    }
    if (recent.length < 7) {
      return RecoveryReview('collect_history', 'seven daily observations required');
    }
    final dates = <DateTime>[];
    for (final x in recent) {
      if (x['pain'] != false || x['concerning_symptoms'] != false) {
        return RecoveryReview('collect_screening', 'explicit negative symptom screen required');
      }
      if (x.length != _keys.length || !x.keys.every(_keys.contains)) {
        return RecoveryReview('collect_history', 'invalid check-in fields');
      }
      final d = _date(x['date']);
      if (d == null || _ratings.any((k) =>
          x[k] is! int || (x[k] as int) < 1 || (x[k] as int) > 5)) {
        return RecoveryReview('collect_history', 'invalid date or ordinal ratings');
      }
      dates.add(d);
    }
    final today = _date(asOf);
    if (today == null || dates.last != today) {
      return RecoveryReview('collect_history', 'current check-in required');
    }
    for (var i = 1; i < dates.length; i++) {
      if (dates[i].difference(dates[i - 1]).inDays != 1) {
        return RecoveryReview('collect_history', 'dates must be ordered and consecutive');
      }
    }
    if (profile.recovery != 'good') {
      return RecoveryReview('review_recovery', 'baseline recovery uncertain');
    }
    final flags = <String, int>{};
    final medians = <String, int>{};
    for (final k in _ratings) {
      final lowerIsUnfavorable = k == 'sleep_quality' || k == 'readiness';
      flags[k] = recent.skip(4).where((x) => lowerIsUnfavorable
          ? (x[k] as int) <= 2 : (x[k] as int) >= 4).length;
      final values = recent.map((x) => x[k] as int).toList()..sort();
      medians[k] = values[3];
    }
    final unfavorable = flags.values.any((n) => n >= 2);
    return RecoveryReview(
      unfavorable ? 'review_recovery' : 'no_persistent_flag_detected',
      unfavorable ? 'repeated recent unfavorable self-report' :
          'no persistent flag under this policy; not clearance for progression',
      recentFlags: flags, weeklyMedians: medians,
    );
  }
}
