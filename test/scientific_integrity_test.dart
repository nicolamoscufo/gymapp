import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/integrity.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';

import 'scientific_prescription_audit_test.dart' as fixture;

void main() {
  test('Python hashlib golden for versioned audit fingerprint', () {
    expect(scientificFingerprint('{"a":1}'),
      '05ded9d6b23dfc8aca68f6f4065fed1eaf631500d74f726cf77a412ddbbd16a7');
  });

  test('strict JSON agrees with standard decoder for supported inputs', () {
    const raw = r'{"a":[true,false,null,-2,3.5,1e2,{"text":"a\n\u00e8\ud83d\ude00"}],"b":{}}';
    expect(StrictScientificJson.decode(raw), jsonDecode(raw));
    expect(StrictScientificJson.decode(' \r\n [] \t '), []);
  });

  final invalid = <String, String>{
    'top-level duplicates': '{"a":1,"a":2}',
    'nested duplicates': '{"a":{"x":1,"x":2}}',
    'escaped duplicate keys': r'{"a":1,"\u0061":2}',
    'nonfinite number': '1e9999',
    'NaN': 'NaN',
    'leading zero': '01',
    'incomplete exponent': '2e',
    'leading plus': '+1',
    'object trailing comma': '{"a":1,}',
    'array trailing comma': '[1,]',
    'trailing data': 'true false',
    'unpaired surrogate': r'"\ud800"',
    'bad escape': r'"\q"',
    'unescaped control': '"a\nb"',
    'integer too large': '9007199254740992',
    'negative integer too large': '-9223372036854775808',
  };
  for (final e in invalid.entries) {
    test('strict JSON refuses ${e.key}', () {
      expect(() => StrictScientificJson.decode(e.value), throwsFormatException);
    });
  }

  test('parser bounds bytes depth and nodes', () {
    final tooDeep = '${List.filled(34, '[').join()}0${List.filled(34, ']').join()}';
    final tooMany = '[${List.filled(20001, '0').join(',')}]';
    final tooLong = '"${List.filled(StrictScientificJson.maxBytes, 'x').join()}"';
    for (final raw in [tooDeep, tooMany, tooLong]) {
      expect(() => StrictScientificJson.decode(raw), throwsFormatException);
    }
  });

  test('audit canonical key order is independent of object insertion order', () {
    const a = PrescriptionAudit();
    final x = fixture.fixture();
    final reversed = {for (final k in x.keys.toList().reversed) k: x[k]};
    final first = a.audit(x);
    expect(first.fingerprint, hasLength(64));
    expect(a.audit(reversed).fingerprint, first.fingerprint);
    expect(a.auditJson(jsonEncode(x)).fingerprint, first.fingerprint);
    x['plan'][0][0]['rir'] = 4;
    expect(a.audit(x).fingerprint, isNot(first.fingerprint));
    x['agreement']['confirmed'] = false;
    expect(a.audit(x).fingerprint, isNull);
  });

  test('raw duplicate confirmation blocked even though normal JSON accepts it', () {
    const a = PrescriptionAudit();
    final x = jsonEncode(fixture.fixture());
    final duplicate = x.replaceFirst('"confirmed":true', '"confirmed":false,"confirmed":true');
    expect(a.audit(jsonDecode(duplicate)).issues, isEmpty);
    final r = a.auditJson(duplicate);
    expect(r.status, 'blocked');
    expect(r.fingerprint, isNull);
    expect(r.issues.single, contains('duplicate'));
  });

  test('unknown or unusable evidence cannot enter accepted prescription', () {
    final x = fixture.fixture();
    x['plan'][0][0]['evidence'].add('E43');
    final r = const PrescriptionAudit().auditJson(jsonEncode(x));
    expect(r.status, 'blocked');
    expect(r.fingerprint, isNull);
  });
}
