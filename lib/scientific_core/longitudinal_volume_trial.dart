import 'engine.dart';
import 'mesocycle_intelligence.dart';
import 'recovery_intelligence.dart';
import 'weak_point_specialization.dart';

class VolumeTrialReview {
  final String status;
  final String? reason;
  final MesocycleReview? mesocycle;
  final RecoveryReview? recovery;
  final SpecializationResult? proposal;

  const VolumeTrialReview(this.status, {
    this.reason, this.mesocycle, this.recovery, this.proposal,
  });

  bool get planChanged => false;
}

/// The supported longitudinal trial path recomputes both reviews and passes
/// only a matching plateau target to specialization. No caller-supplied
/// eligibility boolean, alternative baseline, or precomputed review accepted.
class LongitudinalVolumeTrial {
  const LongitudinalVolumeTrial();

  VolumeTrialReview propose(Object? payload) {
    const keys = {'mesocycle', 'recovery_logs', 'as_of', 'request'};
    if (payload is! Map || payload.length != keys.length ||
        !payload.keys.every(keys.contains) || payload['as_of'] is! String) {
      return const VolumeTrialReview('blocked', reason: 'invalid trial fields');
    }
    final rawReview = payload['mesocycle'];
    final review = const MesocycleIntelligence().review(rawReview);
    if (review.auditFingerprint == null) {
      return VolumeTrialReview(review.status, reason: review.reason, mesocycle: review);
    }
    // review() has independently audited this exact prescription.
    final baseline = (rawReview as Map)['prescription'] as Map;
    final p = baseline['profile'] as Map;
    final profile = ScientificProfile(
      adult: p['adult'] as bool,
      healthClear: p['health_clear'] as bool,
      acutePain: p['acute_pain'] as bool,
      experience: p['experience'] as String,
      days: p['days'] as int,
      minutes: p['minutes'] as int,
      equipment: Set<String>.from(p['equipment'] as List),
      excluded: Set<String>.from(p['excluded'] as List),
      recovery: p['recovery'] as String,
    );
    final recovery = const RecoveryIntelligence().review(profile,
        payload['recovery_logs'], asOf: payload['as_of'] as String);
    if (recovery.decision != 'no_persistent_flag_detected') {
      return VolumeTrialReview('recovery_review_required',
          reason: recovery.reason, mesocycle: review, recovery: recovery);
    }
    if (review.status != 'discuss_one_bounded_change_no_automatic_increase') {
      return VolumeTrialReview(review.status, reason: 'longitudinal review not eligible',
          mesocycle: review, recovery: recovery);
    }
    final request = payload['request'];
    const requestKeys = {
      'agreement', 'target', 'confirmed', 'review_in_weeks',
      'direct_maintenance_floors', 'fractional_maintenance_floors',
    };
    if (request is! Map || request.length != requestKeys.length ||
        !request.keys.every(requestKeys.contains) ||
        request['target'] is! String ||
        !review.eligibleTargets.contains(request['target'])) {
      return VolumeTrialReview('blocked', reason: 'explicit eligible target request required',
          mesocycle: review, recovery: recovery);
    }
    final proposal = const WeakPointSpecialization().propose({
      ...request,
      'baseline': baseline,
      'eligibility_reviewed': true,
    });
    return VolumeTrialReview(proposal.status,
      reason: proposal.issues.isEmpty ? null : proposal.issues.join('; '),
      mesocycle: review, recovery: recovery, proposal: proposal);
  }
}
