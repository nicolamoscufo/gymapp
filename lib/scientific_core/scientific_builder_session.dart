import 'dart:convert';

import '../exercise_catalog.dart';
import 'engine.dart';
import 'recovery_intelligence.dart';
import 'scientific_draft_gateway.dart';
import 'scientific_intake.dart';
import 'scientific_persistence.dart';

/// Local builder review, tied to the exact observed daily records. Never an
/// activation token, clinical clearance or permission to expose data to an LLM.
class LocalDraftReview {
  final ScientificDraftPreview preview;
  final String? _checkinSnapshot;
  final String? localDate;

  const LocalDraftReview._(this.preview, [this._checkinSnapshot, this.localDate]);
}

/// Connects local user intake, recorded check-ins, audited generation and
/// explicit archival. Only general unknown-history drafts are supported.
/// Rechecks before archival; activation and atomic schedule binding are
/// intentionally outside this API.
class ScientificBuilderSession {
  final ScientificPersistence storage;
  final DateTime Function()? clock;

  const ScientificBuilderSession(this.storage, {this.clock});

  DateTime _now() => clock?.call() ?? DateTime.now();
  String _date(DateTime now) => now.toLocal().toIso8601String().substring(0, 10);

  Future<String> _check(String date, ScientificIntake intake) async {
    final current = await storage.loadDailyCheckin(date);
    if (current.values == null) {
      throw const FormatException('Compila il check-in scientifico di oggi.');
    }
    final logs = await storage.recoveryWindow(date);
    if (logs.isEmpty || logs.last['date'] != date ||
        jsonEncode(logs.last) != jsonEncode(current.values)) {
      throw const FormatException('Check-in cambiato; ripeti la verifica.');
    }
    if (logs.any((r) => r['pain'] == true || r['concerning_symptoms'] == true)) {
      throw const FormatException('Dolore o sintomi registrati: rivaluta prima di generare.');
    }
    // Complete windows use the existing recovery policy. Incomplete history
    // remains unknown: it cannot authorize progression or specialization.
    if (logs.length == 7) {
      final profile = ScientificProfile(
        adult: intake.adult, healthClear: intake.healthClear,
        acutePain: intake.acutePain, experience: intake.experience,
        days: intake.days, minutes: intake.minutes, equipment: intake.equipment,
        excluded: intake.excluded, recovery: intake.recovery,
      );
      final review = const RecoveryIntelligence().review(profile, logs, asOf: date);
      if (review.decision != 'no_persistent_flag_detected') {
        throw const FormatException('Recupero da rivalutare prima di generare.');
      }
    }
    return jsonEncode({'revision': current.revision, 'logs': logs});
  }

  Future<LocalDraftReview> generate(ScientificIntake intake,
      Iterable<ExerciseCatalogEntry> catalog) async {
    try {
      final date = _date(_now());
      final snapshot = await _check(date, intake);
      final preview = await intake.generate(catalog);
      if (preview.audit == null) return LocalDraftReview._(preview);
      if (_date(_now()) != date || await _check(date, intake) != snapshot) {
        throw const FormatException('Check-in o data cambiati durante la generazione.');
      }
      return LocalDraftReview._(preview, snapshot, date);
    } on FormatException catch (err) {
      return LocalDraftReview._(ScientificDraftPreview('blocked', issues: [err.message]));
    }
  }

  Future<String> archive(LocalDraftReview review, ScientificIntake intake) async {
    final now = _now();
    final date = _date(now);
    final preview = review.preview;
    if (preview.draftJson == null || preview.fingerprint == null ||
        review._checkinSnapshot == null || review.localDate != date) {
      throw const FormatException('Bozza non revisionabile o scaduta.');
    }
    // Ensure the exact intake used to generate is still selected, not a
    // different caller-supplied profile with a matching daily record.
    final request = intake.buildRequest();
    final draft = jsonDecode(preview.draftJson!) as Map;
    bool same(Object? a, Object? b) {
      if (a is Map && b is Map) {
        return a.length == b.length && a.keys.every((k) =>
          b.containsKey(k) && same(a[k], b[k]));
      }
      if (a is List && b is List) {
        if (a.length != b.length) return false;
        for (var i = 0; i < a.length; i++) {
          if (!same(a[i], b[i])) return false;
        }
        return true;
      }
      return a == b;
    }
    if (!same(request['profile'], draft['profile']) ||
        !same(request['agreement'], draft['agreement']) ||
        await _check(date, intake) != review._checkinSnapshot ||
        _date(_now()) != date) {
      throw const FormatException('Dati cambiati: rigenera e rivedi la bozza.');
    }
    return storage.saveDraft(preview.draftJson!,
      reviewedFingerprint: preview.fingerprint!, now: now);
  }
}
