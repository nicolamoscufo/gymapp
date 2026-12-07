import 'dart:convert';

// Transitional compatibility with the rest of the app; migrate together.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app_data_store.dart';
import '../scientific_core/scientific_persistence.dart';

Future<void> showScientificCheckin(BuildContext context) async {
  final date = DateTime.now().toIso8601String().substring(0, 10);
  try {
    final store = await AppDataStore.openScientificStorage();
    final initial = await store.loadDailyCheckin(date);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ScientificCheckinDialog(
        store: store, date: date, revision: initial.revision,
        initialValues: initial.values,
      ),
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Archivio scientifico locale non disponibile. Nessun dato salvato.'),
    ));
  }
}

class ScientificCheckinDialog extends StatefulWidget {
  final ScientificPersistence store;
  final String date;
  final int revision;
  final Map<String, Object>? initialValues;
  final DateTime Function()? clock;

  const ScientificCheckinDialog({
    super.key, required this.store, required this.date,
    required this.revision, this.initialValues, this.clock,
  });

  @override
  State<ScientificCheckinDialog> createState() => _ScientificCheckinDialogState();
}

class _ScientificCheckinDialogState extends State<ScientificCheckinDialog> {
  static const labels = {
    'sleep_quality': 'Qualità del sonno (1 scarsa, 5 ottima)',
    'readiness': 'Disponibilità percepita (1 bassa, 5 alta)',
    'stress': 'Stress (1 basso, 5 alto)',
    'soreness': 'Indolenzimento (1 basso, 5 alto)',
  };
  final _ratings = <String, int>{};
  bool? _pain;
  bool? _symptoms;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final old = widget.initialValues;
    if (old != null) {
      _pain = old['pain'] as bool;
      _symptoms = old['concerning_symptoms'] as bool;
      for (final k in labels.keys) {
        _ratings[k] = old[k] as int;
      }
    }
  }

  bool get _complete => _pain != null && _symptoms != null &&
      _ratings.length == labels.length;

  Future<void> _save() async {
    if (!_complete || _saving) return;
    setState(() { _saving = true; _error = null; });
    try {
      final now = widget.clock?.call() ?? DateTime.now();
      await widget.store.saveDailyCheckin(jsonEncode({
        'date': widget.date, 'pain': _pain, 'concerning_symptoms': _symptoms,
        ..._ratings,
      }), localToday: widget.date, expectedRevision: widget.revision, now: now);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Salvataggio non riuscito: data cambiata, dati modificati altrove o archivio non disponibile. Chiudi e riapri il check-in.';
      });
    }
  }

  Widget _screen(String key, String label, bool? value, ValueChanged<bool> changed) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label),
        Wrap(spacing: 8, children: [
          for (final v in [false, true])
            ChoiceChip(key: ValueKey('$key-$v'), label: Text(v ? 'Sì' : 'No'),
              selected: value == v,
              onSelected: _saving ? null : (selected) {
                if (selected) changed(v);
              }),
        ]),
      ]);

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text('Check-in scientifico · ${widget.date}'),
      content: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Dati locali sperimentali, non inviati a Gemma. Valutazione soggettiva, non diagnosi. Non inclusi nel backup ordinario attuale.'),
          const SizedBox(height: 12),
          _screen('scientific-pain', 'Dolore durante o dopo l’allenamento?', _pain,
            (v) => setState(() => _pain = v)),
          _screen('scientific-symptoms', 'Sintomi preoccupanti?', _symptoms,
            (v) => setState(() => _symptoms = v)),
          for (final e in labels.entries) ...[
            const SizedBox(height: 8),
            Text(e.value),
            Wrap(spacing: 6, children: [
              for (var n = 1; n <= 5; n++)
                ChoiceChip(key: ValueKey('${e.key}-$n'), label: Text('$n'),
                  selected: _ratings[e.key] == n,
                  onSelected: _saving ? null : (selected) {
                    if (selected) setState(() => _ratings[e.key] = n);
                  }),
            ]),
          ],
          if (_pain == true || _symptoms == true)
            const Text('Non intensificare l’allenamento. In caso di sintomi preoccupanti, richiedi una valutazione appropriata.'),
          if (_error != null) Text(_error!),
        ],
      )),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Annulla')),
        FilledButton(key: const ValueKey('scientific-checkin-save'),
          onPressed: _complete && !_saving ? _save : null,
          child: Text(_saving ? 'Salvataggio…' : 'Salva check-in')),
      ],
    ),
  );
}
