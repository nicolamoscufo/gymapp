import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Bounded parser for untrusted JSON ingress. Dart jsonDecode alone silently
/// discards duplicate object members, including escaped duplicate keys.
class StrictScientificJson {
  static const maxBytes = 512 * 1024;
  static const maxDepth = 32;
  static const maxNodes = 20000;

  static Object? decode(String source) {
    if (source.length > maxBytes || utf8.encode(source).length > maxBytes) {
      throw const FormatException('scientific JSON exceeds size limit');
    }
    final parser = _StrictParser(source);
    final value = parser.value(0);
    parser.space();
    if (parser.pos != source.length) {
      throw const FormatException('trailing JSON data');
    }
    return value;
  }
}

class _StrictParser {
  final String input;
  int pos = 0;
  int nodes = 0;
  _StrictParser(this.input);

  static final _number = RegExp(r'-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?');

  Never fail(String reason) => throw FormatException(reason);
  void space() {
    while (pos < input.length && const [32, 9, 10, 13].contains(input.codeUnitAt(pos))) {
      pos++;
    }
  }

  bool take(String token) {
    space();
    if (!input.startsWith(token, pos)) return false;
    pos += token.length;
    return true;
  }

  String string() {
    space();
    if (pos >= input.length || input[pos] != '"') fail('expected JSON string');
    final start = pos++;
    while (pos < input.length) {
      final c = input.codeUnitAt(pos++);
      if (c == 92) {
        if (pos == input.length) fail('unterminated escape');
        pos++;
      } else if (c == 34) {
        final s = jsonDecode(input.substring(start, pos));
        if (s is! String) fail('invalid string');
        // Reject unpaired UTF-16 surrogate code units: otherwise utf8.encode
        // can collapse distinct strings onto the same replacement character.
        for (var i = 0; i < s.length; i++) {
          final u = s.codeUnitAt(i);
          if (u >= 0xd800 && u <= 0xdbff) {
            if (++i >= s.length ||
                s.codeUnitAt(i) < 0xdc00 || s.codeUnitAt(i) > 0xdfff) {
              fail('invalid Unicode surrogate');
            }
          } else if (u >= 0xdc00 && u <= 0xdfff) {
            fail('invalid Unicode surrogate');
          }
        }
        return s;
      } else if (c < 32) {
        fail('unescaped control character');
      }
    }
    fail('unterminated string');
  }

  Object? value(int depth) {
    if (depth > StrictScientificJson.maxDepth || ++nodes > StrictScientificJson.maxNodes) {
      fail('scientific JSON exceeds structural limit');
    }
    space();
    if (pos >= input.length) fail('unexpected end of JSON');
    if (take('{')) {
      final map = <String, Object?>{};
      if (take('}')) return map;
      do {
        final key = string();
        if (map.containsKey(key)) fail('duplicate JSON member');
        if (!take(':')) fail('expected colon');
        map[key] = value(depth + 1);
      } while (take(','));
      if (!take('}')) fail('expected object close');
      return map;
    }
    if (take('[')) {
      final list = <Object?>[];
      if (take(']')) return list;
      do {
        list.add(value(depth + 1));
      } while (take(','));
      if (!take(']')) fail('expected array close');
      return list;
    }
    if (input[pos] == '"') return string();
    if (take('true')) return true;
    if (take('false')) return false;
    if (take('null')) return null;
    final match = _number.matchAsPrefix(input, pos);
    if (match == null) fail('invalid JSON value');
    final raw = match.group(0)!;
    pos = match.end;
    final n = jsonDecode(raw);
    if (n is! num || !n.isFinite) fail('nonfinite JSON number');
    // Reject oversized integers that jsonDecode would silently round.
    if (!raw.contains(RegExp(r'[.eE]')) &&
        (n is! int || n < -9007199254740991 || n > 9007199254740991)) {
      fail('integer outside exact interoperable range');
    }
    return n;
  }
}

/// Fingerprint v1 binds the exact canonical audit input and the core version.
/// It is not a signature, consent token, or anonymization mechanism.
String scientificFingerprint(String canonicalInput) =>
    sha256.convert(utf8.encode('gymapp-scientific-audit:v1:0.13.0\n$canonicalInput')).toString();
