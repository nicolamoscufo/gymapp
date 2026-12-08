import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'integrity.dart';
import 'prescription_audit.dart';
import 'scientific_program_store.dart';
import 'workout_observation_store.dart';

class ScientificBackupReview {
  final String fingerprint;
  final Map<String,int> counts;
  final String _raw;
  ScientificBackupReview._(this.fingerprint, Map<String,int> counts,this._raw)
    : counts=Map.unmodifiable(counts);
}

/// Separate, bounded plaintext scientific backup. User-controlled, no
/// networking, no automatic overwrite, no native schedule activation.
/// Legacy workouts and snapshots must be backed up separately.
class ScientificBackup {
  final Database db;
  final ScientificProgramStore programs;
  ScientificBackup(this.db,this.programs) {
    if (!identical(db,programs.db)) {
      throw ArgumentError('backup and program store must use the same database');
    }
  }

  static const _schema = 'gymapp-scientific-backup-v1';
  static const _tables = <String,List<String>>{
    'scientific_drafts':['fingerprint','canonical_json','created_at','state'],
    'scientific_daily_checkins':['date','revision','pain','concerning_symptoms',
      'sleep_quality','readiness','stress','soreness','updated_at'],
    'scientific_workout_observations':['session_id','exercise_id','source_fingerprint',
      'observation_json','revision','updated_at'],
    'scientific_program_revisions':['sequence','id','parent_id','restored_from',
      'draft_fingerprint','manifest_json','manifest_fingerprint','revision_fingerprint',
      'created_at','state'],
  };
  static const _order = {
    'scientific_drafts':'fingerprint ASC',
    'scientific_daily_checkins':'date ASC',
    'scientific_workout_observations':'session_id ASC, exercise_id ASC',
    'scientific_program_revisions':'sequence ASC',
  };

  static Never _fail(String reason) => throw FormatException(reason);
  static bool _digest(Object? x) => x is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(x);
  static bool _id(Object? x) => x is String && x.isNotEmpty && x.length <= 256;
  static bool _integer(Object? x,int lo,int hi) => x is int && x>=lo && x<=hi;
  static bool _timestamp(Object? x) {
    if (x is! String || !x.endsWith('Z')) return false;
    final d=DateTime.tryParse(x);
    return d!=null && d.year>=1 && d.toIso8601String()==x;
  }
  static bool _date(Object? x) {
    if(x is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(x)) return false;
    final d=DateTime.tryParse('${x}T00:00:00Z');
    return d!=null && d.year>=1 && d.toIso8601String().substring(0,10)==x;
  }

  static String _hash(Object? x) => sha256.convert(utf8.encode(jsonEncode([_schema,x]))).toString();

  static Map<String,List<Map<String,Object?>>> _normalize(Object? value) {
    if(value is! Map || value.length!=_tables.length ||
        !value.keys.every(_tables.containsKey)) {
      _fail('unexpected backup tables');
    }
    final result=<String,List<Map<String,Object?>>>{};
    for(final entry in _tables.entries) {
      final rows=value[entry.key];
      if(rows is! List || rows.length>1000) _fail('invalid or oversized backup table');
      final normalized=<Map<String,Object?>>[];
      for(final raw in rows) {
        if(raw is! Map || raw.length!=entry.value.length ||
            !raw.keys.every(entry.value.contains)) {
          _fail('unexpected backup record fields');
        }
        final r=<String,Object?>{for(final k in entry.value) k:raw[k]};
        switch(entry.key) {
          case 'scientific_drafts':
            final payload=r['canonical_json'];
            if(payload is! String || !_digest(r['fingerprint']) ||
                !_timestamp(r['created_at']) || r['state']!='review_required') {
              _fail('invalid draft record');
            }
            final a=const PrescriptionAudit().auditJson(payload);
            if(a.fingerprint!=r['fingerprint'] || a.inputSnapshot!=payload) {
              _fail('draft audit or canonical payload mismatch');
            }
          case 'scientific_daily_checkins':
            if(!_date(r['date']) || !_integer(r['revision'],1,2147483647) ||
                !_integer(r['pain'],0,1) || !_integer(r['concerning_symptoms'],0,1) ||
                !_timestamp(r['updated_at']) ||
                ['sleep_quality','readiness','stress','soreness'].any((k)=>!_integer(r[k],1,5))) {
              _fail('invalid daily record');
            }
          case 'scientific_workout_observations':
            if(!_id(r['session_id']) || !_id(r['exercise_id']) ||
                !_digest(r['source_fingerprint']) || !_integer(r['revision'],1,2147483647) ||
                !_timestamp(r['updated_at']) || r['observation_json'] is! String) {
              _fail('invalid observation record');
            }
            WorkoutObservationStore.validateStoredValues(r['observation_json'] as String);
          case 'scientific_program_revisions':
            bool revisionId(Object? id) => id is String &&
              RegExp(r'^scientific-program-[a-f0-9]{32}$').hasMatch(id);
            if(!_integer(r['sequence'],1,2147483647) || !revisionId(r['id']) ||
                (r['parent_id']!=null && !revisionId(r['parent_id'])) ||
                (r['restored_from']!=null && !revisionId(r['restored_from'])) ||
                !_digest(r['draft_fingerprint']) || !_digest(r['manifest_fingerprint']) ||
                !_digest(r['revision_fingerprint']) || r['manifest_json'] is! String ||
                !_timestamp(r['created_at']) || r['state']!='staged_review_required') {
              _fail('invalid staged revision');
            }
        }
        normalized.add(r);
      }
      result[entry.key]=normalized;
    }
    return result;
  }

  /// JSON is deliberately plaintext. Keep only in a user-selected private
  /// location. The existing strict JSON size/depth/node limits apply.
  Future<String> exportJson() => db.transaction((txn) async {
    await programs.validateJournal(txn);
    final tables=_normalize({
      for(final table in _tables.keys)
        table:await txn.query(table,columns:_tables[table],orderBy:_order[table]),
    });
    final raw=jsonEncode({'format':_schema,'tables':tables,'fingerprint':_hash(tables)});
    StrictScientificJson.decode(raw);
    return raw;
  });

  static ScientificBackupReview inspect(String raw) {
    final x=StrictScientificJson.decode(raw);
    if(x is! Map || x.length!=3 ||
        !x.keys.every({'format','tables','fingerprint'}.contains) || x['format']!=_schema) {
      _fail('unsupported scientific backup format');
    }
    final tables=_normalize(x['tables']);
    final digest=_hash(tables);
    if(x['fingerprint']!=digest) _fail('backup fingerprint mismatch');
    return ScientificBackupReview._(digest,{
      for(final e in tables.entries) e.key:e.value.length,
    },raw);
  }

  /// All-or-nothing restore into an empty scientific archive. Does not
  /// overwrite ordinary data. Restored observation sources must still be
  /// revalidated against local history on read; missing sources stay stale.
  Future<void> restore(ScientificBackupReview review,{
    required String confirmedFingerprint,
  }) async {
    final verified=inspect(review._raw);
    if(verified.fingerprint!=confirmedFingerprint ||
        verified.fingerprint!=review.fingerprint) {
      _fail('backup review changed');
    }
    final x=StrictScientificJson.decode(review._raw) as Map;
    final tables=_normalize(x['tables']);
    await db.transaction((txn) async {
      for(final table in _tables.keys) {
        if((await txn.query(table,limit:1)).isNotEmpty) {
          throw StateError('restore requires an empty scientific archive');
        }
      }
      for(final table in _tables.keys) {
        for(final row in tables[table]!) {
          await txn.insert(table,row);
        }
      }
      await programs.validateJournal(txn);
    });
  }
}
