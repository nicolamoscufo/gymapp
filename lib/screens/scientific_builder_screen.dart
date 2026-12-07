import 'dart:convert';

// Transitional compatibility with the rest of the app; migrate together.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app_data_store.dart';
import '../exercise_catalog.dart';
import '../scientific_core/catalog.dart';
import '../scientific_core/scientific_draft_gateway.dart';
import '../scientific_core/scientific_builder_session.dart';
import '../scientific_core/scientific_intake.dart';
import '../scientific_core/scientific_persistence.dart';
import 'scientific_archive_screen.dart';
import 'scientific_catalog_review_screen.dart';

Future<void> showScientificBuilder(BuildContext context) async {
  try {
    final storage = await AppDataStore.openScientificStorage();
    final catalog = await loadExerciseCatalog();
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ScientificBuilderScreen(storage: storage, catalog: catalog),
    ));
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Builder scientifico locale non disponibile.'),
    ));
  }
}

class ScientificBuilderScreen extends StatefulWidget {
  final ScientificPersistence storage;
  final List<ExerciseCatalogEntry> catalog;
  const ScientificBuilderScreen({
    super.key, required this.storage, required this.catalog,
  });
  @override
  State<ScientificBuilderScreen> createState() => _ScientificBuilderScreenState();
}

class _ScientificBuilderScreenState extends State<ScientificBuilderScreen> {
  final _budget = TextEditingController();
  final _minutes = TextEditingController();
  final _search = TextEditingController();
  final _equipment = <String>{};
  final _excluded = <String>{};
  final _familiar = <String>{};
  bool? _adult, _clear, _pain;
  String? _age, _experience, _recovery;
  int? _days;
  bool _inventoryConfirmed = false;
  bool _confirmed = false;
  bool _busy = false;
  String? _error;
  ScientificDraftPreview? _preview;
  String? _saved;
  LocalDraftReview? _localReview;
  ScientificIntake? _localIntake;

  @override
  void dispose() {
    _budget.dispose(); _minutes.dispose(); _search.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) {
    if (_busy) return;
    setState(() {
      change();
      _confirmed = false;
      _preview = null;
      _localReview = null;
      _localIntake = null;
      _saved = null;
      _error = null;
    });
  }

  bool get _ready => _adult == true && _clear == true && _pain == false &&
      _age != null && _experience != null && _recovery == 'good' &&
      _days != null && int.tryParse(_minutes.text) != null &&
      int.tryParse(_budget.text) != null && _inventoryConfirmed && _confirmed;

  Future<void> _generate() async {
    if (!_ready || _busy) return;
    final intake = ScientificIntake(
      adult: _adult!, healthClear: _clear!, acutePain: _pain!,
      confirmed: _confirmed, ageBand: _age!, experience: _experience!,
      recovery: _recovery!, days: _days!, minutes: int.parse(_minutes.text),
      weeklySets: int.parse(_budget.text), equipment: _equipment,
      excluded: _excluded, familiar: _familiar,
    );
    setState(() { _busy = true; _preview = null; _saved = null; _error = null; });
    try {
      final review = await ScientificBuilderSession(widget.storage).generate(intake, widget.catalog);
      final result = review.preview;
      if (!mounted) return;
      setState(() {
        _preview = result;
        _localReview = review;
        _localIntake = intake;
        _error = result.audit == null
          ? '${result.status}: ${result.issues.join("; ")}' : null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Generazione non disponibile. Nessuna bozza salvata.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final draft = _preview;
    final review = _localReview;
    final intake = _localIntake;
    if (_busy || draft?.draftJson == null || draft?.fingerprint == null ||
        review == null || intake == null) {
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final digest = await ScientificBuilderSession(widget.storage).archive(review, intake);
      if (mounted) setState(() => _saved = digest);
    } on FormatException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Archiviazione non riuscita.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _choices<T>(String label, T? current, Map<T, String> options,
      ValueChanged<T> change) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label), Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in options.entries)
          ChoiceChip(label: Text(e.value), selected: current == e.key,
            onSelected: _busy ? null : (selected) {
              if (selected) _edit(() => change(e.key));
            }),
      ]),
      const SizedBox(height: 12),
    ],
  );

  Widget _previewWidget(ScientificDraftPreview draft) {
    final report = draft.audit!;
    final plan = (jsonDecode(draft.draftJson!) as Map)['plan'] as List;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(),
      Text('Bozza da revisionare', style: Theme.of(context).textTheme.titleLarge),
      Text('Serie settimanali: ${report.volume!.totalSets} · ${draft.solverStatus}'),
      const Text('Tempi stimati, nessun carico prescritto. Identità scientifiche separate; le associazioni legacy sono provvisorie. Non è possibile attivare questa scheda.'),
      for (var d = 0; d < plan.length; d++) ...[
        Text('Seduta ${d + 1} · ${report.minutes[d]} min stimati',
          style: Theme.of(context).textTheme.titleMedium),
        for (final row in plan[d] as List)
          ListTile(
            dense: true,
            title: Text(scientificCatalog[row['exercise']]!.name),
            subtitle: Text(
              "${row['sets']} serie × ${row['reps'][0]}–${row['reps'][1]} rip. · RIR ${row['rir']} · ${row['rest']} s\n"
              "ID: ${draft.variants[row['exercise']]!.catalogId}\n"
              "Legacy: ${legacyReviewLabel(draft.legacyReviews[row['exercise']]!.status)} · Fonti: ${(row['evidence'] as List).join(', ')}"),
          ),
      ],
      const Text('Esposizione diretta / indiretta (contabilità, non crescita prevista)'),
      for (final m in (scientificMuscles.toList()..sort()))
        Text('$m: ${report.volume!.direct[m]} / ${report.volume!.indirect[m]}'),
      for (final flag in report.reviewFlags) Text('Revisione: $flag'),
      FilledButton(key: const ValueKey('scientific-save-draft'),
        onPressed: _busy || _saved != null ? null : _save,
        child: const Text('Archivia solo la bozza')),
      if (_saved != null) const Text('Bozza archiviata localmente. Nessuna scheda attiva modificata.'),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final keys = ScientificIntake.equipmentOptions.toList()..sort();
    final q = _search.text.trim().toLowerCase();
    final exercises = scientificCatalog.values.where((e) =>
      q.isNotEmpty && (e.id.contains(q) || e.name.toLowerCase().contains(q))).toList();
    const yesNo = {true: 'Sì', false: 'No'};
    return Scaffold(
      appBar: AppBar(title: const Text('Scientific Workout Builder'), actions: [
        IconButton(icon: const Icon(Icons.menu_book_outlined),
          key: const ValueKey('scientific-catalog-review'),
          tooltip: 'Catalogo scientifico',
          onPressed: _busy ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ScientificCatalogReviewScreen(catalog: widget.catalog),
          ))),
        IconButton(icon: const Icon(Icons.archive_outlined),
          tooltip: 'Archivio scientifico',
          onPressed: _busy ? null : () async {
            await Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ScientificArchiveScreen(storage: widget.storage),
            ));
            if (mounted) _edit(() {});
          }),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Anteprima sperimentale: ipertrofia generale, adulti, nessuno storico verificato. Non è una valutazione medica. Dati locali non inclusi nel backup ordinario. Compila prima il check-in di oggi; se manca una settimana completa di dati, il recupero longitudinale rimane non valutato.'),
        const SizedBox(height: 12),
        _choices('Hai almeno 18 anni?', _adult, yesNo, (v) => _adult = v),
        _choices('Non hai impedimenti noti all’allenamento con resistenze e non ti è stato indicato di evitarlo?', _clear, yesNo, (v) => _clear = v),
        _choices('Hai dolore acuto o sintomi che richiedono una valutazione?', _pain, yesNo, (v) => _pain = v),
        _choices('Fascia d’età', _age, const {'18-64':'18–64','65+':'65+','not_disclosed':'Preferisco non dirlo'}, (v) => _age = v),
        _choices('Esperienza', _experience, const {'beginner':'Principiante','intermediate':'Intermedio','advanced':'Avanzato'}, (v) => _experience = v),
        _choices('Recupero attuale percepito', _recovery, const {'good':'Buono','poor':'Scarso','unknown':'Incerto'}, (v) => _recovery = v),
        _choices('Sedute settimanali', _days, {for (var d=2; d<=6; d++) d:'$d'}, (v) => _days = v),
        TextField(key: const ValueKey('scientific-minutes'), controller: _minutes,
          enabled: !_busy, keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Minuti per seduta (20–150)'),
          onChanged: (_) => _edit(() {})),
        TextField(key: const ValueKey('scientific-budget'), controller: _budget,
          enabled: !_busy, keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Budget esplicito di serie settimanali'),
          onChanged: (_) => _edit(() {})),
        const Text('Senza storico: massimo provvisorio 24 serie per principianti, 40 per altri. Non è una dose ottimale.'),
        const SizedBox(height: 12),
        const Text('Attrezzatura effettivamente disponibile (ID del catalogo scientifico)'),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final k in keys)
            FilterChip(label: Text(k), selected: _equipment.contains(k),
              onSelected: _busy ? null : (v) => _edit(() {
                if (v) { _equipment.add(k); } else { _equipment.remove(k); }
                _inventoryConfirmed = false;
              })),
        ]),
        CheckboxListTile(value: _inventoryConfirmed, onChanged: _busy ? null :
          (v) => _edit(() => _inventoryConfirmed = v == true),
          title: const Text('Confermo di aver elencato l’attrezzatura utilizzabile in sicurezza.')),
        TextField(controller: _search, enabled: !_busy,
          decoration: const InputDecoration(labelText: 'Cerca esercizi da escludere o già conosciuti'),
          onChanged: (_) => setState(() {})),
        for (final e in exercises)
          ListTile(title: Text(e.name), subtitle: Wrap(spacing: 6, children: [
            FilterChip(label: const Text('Escludi'), selected: _excluded.contains(e.id),
              onSelected: _busy ? null : (v) => _edit(() {
                if (v) { _excluded.add(e.id); _familiar.remove(e.id); }
                else { _excluded.remove(e.id); }
              })),
            FilterChip(label: const Text('Conosciuto'), selected: _familiar.contains(e.id),
              onSelected: _busy || _excluded.contains(e.id) ? null : (v) => _edit(() {
                if (v) { _familiar.add(e.id); } else { _familiar.remove(e.id); }
              })),
          ])),
        Text('Esclusi: ${_excluded.join(", ")} · Conosciuti: ${_familiar.join(", ")}'),
        CheckboxListTile(key: const ValueKey('scientific-intake-confirm'),
          value: _confirmed, onChanged: _busy ? null : (v) => setState(() {
            _confirmed = v == true; _preview = null; _localReview = null;
            _localIntake = null; _saved = null;
          }),
          title: const Text('Confermo dati e budget per una bozza non attiva, senza storico o specializzazione.')),
        if (_adult == false || _clear == false || _pain == true || _recovery == 'poor')
          const Text('Generazione bloccata. Rivaluta l’idoneità o il recupero; chiedi una valutazione appropriata se necessario.'),
        FilledButton(key: const ValueKey('scientific-generate-draft'),
          onPressed: _ready && !_busy ? _generate : null,
          child: Text(_busy ? 'Operazione in corso…' : 'Genera bozza')),
        if (_error != null) Text(_error!),
        if (_preview?.audit != null) _previewWidget(_preview!),
      ]),
    );
  }
}
