import 'dart:convert';

// Transitional compatibility with the rest of the app; migrate together.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app_data_store.dart';
import '../scientific_core/workout_observation_store.dart';

Future<void> showScientificObservations(BuildContext context) async {
  try {
    final storage = await AppDataStore.openScientificStorage();
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ScientificObservationScreen(store: storage.observations),
    ));
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Osservazioni scientifiche non disponibili.'),
    ));
  }
}

class ScientificObservationScreen extends StatefulWidget {
  final WorkoutObservationStore store;
  const ScientificObservationScreen({super.key, required this.store});
  @override
  State<ScientificObservationScreen> createState() => _ScientificObservationScreenState();
}

class _ScientificObservationScreenState extends State<ScientificObservationScreen> {
  late Future<List<Map<String, Object?>>> _recent;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _recent = widget.store.recentExercises();
  }

  Future<void> _open(Map<String, Object?> row) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await widget.store.read(row['session_id'] as String,
        row['exercise_id'] as String, now: DateTime.now());
      if (!mounted) return;
      if (result.source == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Seduta non disponibile o modificata.'),
        ));
        return;
      }
      await showDialog<void>(
        context: context, barrierDismissible: false,
        builder: (_) => ScientificObservationDialog(
          store: widget.store, observation: result,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Impossibile leggere l’osservazione.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Osservazioni allenamento')),
    body: FutureBuilder<List<Map<String, Object?>>>(
      future: _recent,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: TextButton(
            onPressed: () => setState(() => _recent = widget.store.recentExercises()),
            child: const Text('Riprova'),
          ));
        }
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Ultimi 100 esercizi delle sedute concluse. Le osservazioni sono locali e soggettive; non vengono inviate a Gemma. Non completare retroattivamente dati che non ricordi: seleziona Incerto. Nessuna progressione automatica.'),
          const SizedBox(height: 12),
          if (snapshot.data!.isEmpty) const Text('Nessuna seduta conclusa disponibile.'),
          for (final row in snapshot.data!)
            ListTile(
              title: Text(row['name'] as String),
              subtitle: Text(row['end_time'] as String),
              onTap: _busy ? null : () => _open(row),
            ),
        ]);
      },
    ),
  );
}

class ScientificObservationDialog extends StatefulWidget {
  final WorkoutObservationStore store;
  final WorkoutObservation observation;
  final DateTime Function()? clock;
  const ScientificObservationDialog({
    super.key, required this.store, required this.observation, this.clock,
  });
  @override
  State<ScientificObservationDialog> createState() => _ScientificObservationDialogState();
}

class _ScientificObservationDialogState extends State<ScientificObservationDialog> {
  final _setup = TextEditingController();
  String? _mode, _unit, _basis, _rom, _technique, _comparable, _pain;
  bool _saving = false, _confirmed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final values = widget.observation.values;
    if (values != null) {
      _setup.text = values['setup_id'] as String;
      _mode = values['resistance_mode'] as String;
      _unit = values['unit'] as String;
      _basis = values['load_basis'] as String;
      _rom = values['rom'] as String;
      _technique = values['technique'] as String;
      _comparable = values['comparable'] as String;
      _pain = values['pain'] as String;
    }
  }

  @override
  void dispose() {
    _setup.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) => setState(() {
    change();
    _confirmed = false;
    _error = null;
  });

  bool get _ready => _confirmed && _setup.text.trim().isNotEmpty &&
      _setup.text.length <= 256 && _mode != null && _unit != null && _basis != null &&
      _rom != null && _technique != null && _comparable != null && _pain != null;

  Future<void> _save() async {
    if (!_ready || _saving) return;
    final source = widget.observation.source!;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.store.save(source.sessionId, source.exerciseId, jsonEncode({
        'setup_id': _setup.text, 'resistance_mode': _mode, 'unit': _unit,
        'load_basis': _basis,
        'rom': _rom, 'technique': _technique, 'comparable': _comparable, 'pain': _pain,
      }), reviewedSourceFingerprint: source.fingerprint,
          expectedRevision: widget.observation.revision,
          now: widget.clock?.call() ?? DateTime.now());
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Salvataggio non riuscito: riapri la seduta e controlla i dati.';
        });
      }
    }
  }

  Widget _choices(String id, String label, String? current,
      Map<String,String> options, ValueChanged<String> change) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10), Text(label),
      Wrap(spacing: 6, runSpacing: 4, children: [
        for (final entry in options.entries)
          ChoiceChip(key: ValueKey('obs-$id-${entry.key}'),
            label: Text(entry.value), selected: current == entry.key,
            onSelected: _saving ? null : (selected) {
              if (selected) _edit(() => change(entry.key));
            }),
      ]),
    ]);

  @override
  Widget build(BuildContext context) {
    final source = widget.observation.source!;
    const consistency = {'consistent':'Coerente','changed':'Variata','unknown':'Incerto'};
    const yesNo = {'yes':'Sì','no':'No','unknown':'Incerto'};
    final units = switch (_mode) {
      'bodyweight' => const {'none':'Non applicabile'},
      'external' || 'assisted' => const {'kg':'kg','lb':'lb','unknown':'Incerto'},
      'unknown' => const {'unknown':'Incerto'},
      _ => const <String,String>{},
    };
    final bases = switch (_mode) {
      'bodyweight' => const {'not_applicable':'Non applicabile'},
      'external' || 'assisted' => const {'total':'Totale','per_side':'Per lato','machine_display':'Display macchina','unknown':'Incerto'},
      'unknown' => const {'unknown':'Incerto'},
      _ => const <String,String>{},
    };
    return PopScope(canPop: !_saving, child: AlertDialog(
      title: Text('Osservazione · ${source.exercise['name']}'),
      content: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Valori già registrati nella seduta (unità da confermare):'),
          for (final row in source.sets)
            Text("${row['set_type']} · ${row['weight']} × ${row['reps']} · RIR ${row['rir'] ?? 'non registrato'} · ${row['is_completed'] == 1 ? 'completata' : 'incompleta'}"),
          Text(source.exactVersionLink && source.versionExerciseMatches
            ? 'Esercizio verificato nella versione storica; manca il collegamento alla prescrizione scientifica.'
            : 'Versione storica non verificabile.'),
          if (widget.observation.status == 'stale_source')
            const Text('La seduta è cambiata. Le precedenti osservazioni non sono utilizzabili: conferma nuovamente tutti i dati.'),
          TextField(key: const ValueKey('obs-setup'), controller: _setup,
            enabled: !_saving, maxLength: 256,
            decoration: const InputDecoration(labelText: 'Identificatore configurazione',
              helperText: 'Es. macchina A, sedile 3, presa neutra.'),
            onChanged: (_) => _edit(() {})),
          _choices('mode','Tipo di resistenza',_mode, const {
            'external':'Carico esterno','bodyweight':'Corpo libero',
            'assisted':'Assistito','unknown':'Incerto',
          }, (v) { _mode = v; _unit = null; _basis = null; }),
          _choices('unit','Unità del carico registrato',_unit,units,(v) => _unit = v),
          _choices('basis','Convenzione del carico registrato',_basis,bases,(v) => _basis = v),
          _choices('rom','ROM coerente con il riferimento?',_rom,consistency,(v) => _rom = v),
          _choices('technique','Tecnica coerente con il riferimento?',_technique,consistency,(v) => _technique = v),
          _choices('comparable','Seduta confrontabile con il riferimento?',_comparable,yesNo,(v) => _comparable = v),
          _choices('pain','Dolore durante l’esercizio?',_pain,yesNo,(v) => _pain = v),
          if (_pain == 'yes') const Text('Non intensificare in presenza di dolore; rivaluta con un professionista se necessario.'),
          CheckboxListTile(key: const ValueKey('obs-confirm'), value: _confirmed,
            onChanged: _saving ? null : (v) => setState(() => _confirmed = v == true),
            title: const Text('Confermo i valori della seduta e le osservazioni inserite.')),
          if (_error != null) Text(_error!),
        ],
      )),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Annulla')),
        FilledButton(key: const ValueKey('obs-save'),
          onPressed: _ready && !_saving ? _save : null,
          child: const Text('Salva osservazione')),
      ],
    ));
  }
}
