/// Metadata only: this binding is not an approval or proof of provenance.
class ScientificRowBinding {
  final String revisionId, draftFingerprint, variantFingerprint;
  final int day, row, targetRir;
  ScientificRowBinding({
    required this.revisionId, required this.draftFingerprint,
    required this.variantFingerprint, required this.day,
    required this.row, required this.targetRir,
  }) {
    final digest = RegExp(r'^[a-f0-9]{64}$');
    if (!RegExp(r'^scientific-program-[a-f0-9]{32}$').hasMatch(revisionId) ||
        !digest.hasMatch(draftFingerprint) || !digest.hasMatch(variantFingerprint) ||
        day < 0 || day > 5 || row < 0 || row > 99 || targetRir < 1 || targetRir > 4) {
      throw const FormatException('invalid scientific row binding');
    }
  }

  Map<String, Object> toJson() => {
    'revisionId': revisionId, 'draftFingerprint': draftFingerprint,
    'variantFingerprint': variantFingerprint, 'day': day, 'row': row,
    'targetRir': targetRir,
  };

  static ScientificRowBinding? fromJson(Object? value) {
    if (value == null) return null;
    const keys = {'revisionId','draftFingerprint','variantFingerprint','day','row','targetRir'};
    if (value is! Map || value.length != keys.length ||
        !value.keys.every(keys.contains) ||
        value['revisionId'] is! String || value['draftFingerprint'] is! String ||
        value['variantFingerprint'] is! String || value['day'] is! int ||
        value['row'] is! int || value['targetRir'] is! int) {
      throw const FormatException('invalid scientific row metadata');
    }
    return ScientificRowBinding(
      revisionId: value['revisionId'] as String,
      draftFingerprint: value['draftFingerprint'] as String,
      variantFingerprint: value['variantFingerprint'] as String,
      day: value['day'] as int, row: value['row'] as int,
      targetRir: value['targetRir'] as int,
    );
  }
}
