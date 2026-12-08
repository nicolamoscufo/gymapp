// Transitional compatibility with the rest of the app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../exercise_catalog.dart';
import '../scientific_core/catalog.dart';
import '../scientific_core/scientific_local_review.dart';
import '../scientific_core/scientific_persistence.dart';

Future<void> showScientificSpecialization(BuildContext context,
    ScientificPersistence storage) async {
  try {
    final catalog = await loadExerciseCatalog();
    if (!context.mounted) return;
    final service = ScientificLocalReview(storage, catalog);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ScientificSpecializationScreen(
        review: (target) => service.review('specialization_status', target: target),
      ),
    ));
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Revisione specializzazione non disponibile.'),
    ));
  }
}

/// Explicit local target selection; no model, generated plan, save or apply
/// control. A staged prescription is never accepted as an observed baseline.
class ScientificSpecializationScreen extends StatefulWidget {
  final Future<Map<String, Object>> Function(String target) review;
  const ScientificSpecializationScreen({super.key, required this.review});

  @override
  State<ScientificSpecializationScreen> createState() =>
      _ScientificSpecializationScreenState();
}

class _ScientificSpecializationScreenState extends State<ScientificSpecializationScreen> {
  String? _target;
  Map<String, Object>? _result;
  bool _busy = false;
  bool _error = false;

  static String _label(String id) => const {
    'chest': 'Petto', 'back': 'Dorso', 'biceps': 'Bicipiti',
    'triceps': 'Tricipiti', 'front_delts': 'Deltoidi anteriori',
    'side_delts': 'Deltoidi laterali', 'rear_delts': 'Deltoidi posteriori',
    'quads': 'Quadricipiti', 'hamstrings': 'Femorali', 'glutes': 'Glutei',
    'lateral_glutes': 'Glutei laterali', 'adductors': 'Adduttori',
    'calves': 'Polpacci', 'abs': 'Addominali', 'traps': 'Trapezi',
    'forearms': 'Avambracci',
  }[id] ?? id;

  Future<void> _review() async {
    final target = _target;
    if (target == null || _busy) return;
    setState(() { _busy = true; _result = null; _error = false; });
    try {
      final result = await widget.review(target);
      if (!mounted) return;
      if (result['status'] != 'local_review_only' ||
          result['read_only'] != true ||
          result['specialization_eligible'] != false ||
          result['active_scientific_program'] != false ||
          (result['program_state'] == 'staged_not_active' &&
            result['target'] != target)) {
        throw StateError('unexpected review result');
      }
      setState(() => _result = result);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Specializzazione · prerequisiti')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Anteprima in sola lettura. Seleziona un solo distretto. '
          'Il volume preparato non è uno storico osservato né una misura di crescita.'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final id in scientificMuscles.toList()..sort())
            ChoiceChip(key: ValueKey('specialization-$id'),
              label: Text(_label(id)), selected: _target == id,
              onSelected: _busy ? null : (selected) => setState(() {
                _target = selected ? id : null;
                _result = null;
                _error = false;
              })),
        ]),
        const SizedBox(height: 12),
        FilledButton(key: const ValueKey('specialization-review'),
          onPressed: _target == null || _busy ? null : _review,
          child: const Text('Verifica prerequisiti')),
        if (_busy) const LinearProgressIndicator(),
        if (_error) const Text('Revisione non disponibile. Nessun programma modificato.'),
        if (result != null) ...[
          const Divider(),
          Text('Distretto: ${_label(_target!)}'),
          if (result['program_state'] == 'no_staged_program')
            const Text('Nessun programma preparato.')
          else ...[
            Text('Serie dirette preparate: ${result['staged_direct_sets']}'),
            Text('Serie indirette preparate: ${result['staged_indirect_sets']}'),
            Text('Serie frazionali preparate: ${result['staged_fractional_sets']}'),
          ],
          Text('Check-in degli ultimi 7 giorni: ${result['recorded_days_last_7']}/7'),
          if (result['symptom_flag_present'] == true)
            const Text('Sintomi segnalati: non procedere con modifiche automatiche.'),
          const Text('Specializzazione non abilitata. Occorrono varianti approvate, '
            'collegamento a una versione attiva verificata e storico longitudinale comparabile.'),
          const Text('Nessuna scheda o carico modificato.'),
        ],
      ]),
    );
  }
}
