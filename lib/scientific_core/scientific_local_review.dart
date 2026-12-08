import 'dart:convert';

import '../exercise_catalog.dart';
import 'catalog.dart';
import 'engine.dart';
import 'recovery_intelligence.dart';
import 'scientific_persistence.dart';

/// Read-only bridge to real local data. Pending scientific programs are
/// never treated as training history, even if they have a valid fingerprint.
class ScientificLocalReview {
  final ScientificPersistence storage;
  final List<ExerciseCatalogEntry> catalog;
  final DateTime Function()? clock;

  ScientificLocalReview(this.storage,Iterable<ExerciseCatalogEntry> catalog,{this.clock})
    : catalog=List.unmodifiable(catalog);

  Future<Map<String,Object>> review(String tool,{String? target}) async {
    if(!{'program_status','recovery_review','specialization_status'}.contains(tool) ||
        (tool=='specialization_status'
          ? !scientificMuscles.contains(target) : target!=null)) {
      return {'status':'blocked','reason':'unsupported local review','read_only':true};
    }
    final now=clock?.call() ?? DateTime.now();
    final date=now.toLocal().toIso8601String().substring(0,10);
    final snapshot=await storage.programs(catalog).localReviewSnapshot(date);
    if ((clock?.call() ?? DateTime.now()).toLocal()
        .toIso8601String().substring(0,10)!=date) {
      return {'status':'blocked','reason':'local date changed during review','read_only':true};
    }
    final checkins=snapshot.checkins;
    final symptomFlag=checkins.any((r) =>
      r['pain']==true || r['concerning_symptoms']==true);
    final result=<String,Object>{
      'status':'local_review_only','read_only':true,
      'current_checkin_present':checkins.isNotEmpty && checkins.last['date']==date,
      'recorded_days_last_7':checkins.length,
      'symptom_flag_present':symptomFlag,
      'active_scientific_program':false,'progression_eligible':false,
      'specialization_eligible':false,
      'blockers':['approved_variant_and_active_version_binding_missing',
        'verified_longitudinal_history_required'],
    };
    final revision=snapshot.revision;
    final audit=snapshot.audit;
    if(revision==null) {
      return {...result,'program_state':'no_staged_program',
        if(tool=='recovery_review')
          'recovery_decision':symptomFlag ? 'stop_and_seek_assessment' :
            checkins.length<7 ? 'collect_history' : 'no_staged_profile',
      };
    }
    if(audit?.inputSnapshot==null || audit?.volume==null) {
      return {'status':'blocked','reason':'invalid staged audit','read_only':true};
    }
    final volume=audit!.volume!;
    result['program_state']='staged_not_active';
    result['weekly_sets']=volume.totalSets;
    result['session_count']=revision.sessions.length;
    if(tool=='specialization_status') {
      result['target']=target!;
      result['staged_direct_sets']=volume.direct[target] ?? 0;
      result['staged_indirect_sets']=volume.indirect[target] ?? 0;
      result['staged_fractional_sets']=volume.fractional()[target] ?? 0;
      result['limitation']='Staged exposure accounting is not an observed baseline or measured hypertrophy.';
    }
    if(tool=='recovery_review') {
      final p=(jsonDecode(audit.inputSnapshot!) as Map)['profile'] as Map;
      final profile=ScientificProfile(adult:p['adult'] as bool,
        healthClear:p['health_clear'] as bool,acutePain:p['acute_pain'] as bool,
        experience:p['experience'] as String,days:p['days'] as int,
        minutes:p['minutes'] as int,equipment:Set<String>.from(p['equipment'] as List),
        excluded:Set<String>.from(p['excluded'] as List),recovery:p['recovery'] as String);
      final recovery=const RecoveryIntelligence().review(profile,checkins,asOf:date);
      result['recovery_decision']=recovery.decision;
      result['recovery_limitation']='Subjective records and staged profile, not current clinical screening or permission to train.';
    }
    return result;
  }
}
