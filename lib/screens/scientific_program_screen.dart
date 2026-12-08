// Transitional compatibility with the rest of the app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../exercise_catalog.dart';
import '../scientific_core/scientific_persistence.dart';
import '../scientific_core/scientific_program_store.dart';

Future<void> showScientificPrograms(BuildContext context,
    ScientificPersistence storage) async {
  try {
    final catalog = await loadExerciseCatalog();
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ScientificProgramScreen(
        store: storage.programs(catalog), storage: storage),
    ));
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Registro programmi scientifici non disponibile.'),
    ));
  }
}

class ScientificProgramScreen extends StatefulWidget {
  final ScientificProgramStore store;
  final ScientificPersistence storage;
  const ScientificProgramScreen({super.key, required this.store, required this.storage});

  @override
  State<ScientificProgramScreen> createState() => _ScientificProgramScreenState();
}

class _ScientificProgramScreenState extends State<ScientificProgramScreen> {
  late Future<({List<Map<String,Object?>> drafts, List<Map<String,Object?>> revisions})> _data;
  bool _busy = false;

  Future<({List<Map<String,Object?>> drafts, List<Map<String,Object?>> revisions})> _load() async =>
    (drafts: await widget.storage.listDrafts(), revisions: await widget.store.history());

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _review(String id, {bool restore = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final review = restore
        ? await widget.store.prepareRollback(id)
        : await widget.store.prepare(id);
      if (!mounted) return;
      final agreed = await showDialog<bool>(
        context: context,
        builder: (_) => _ProgramReviewDialog(review: review),
      );
      if (!mounted || agreed != true) return;
      await widget.store.stage(review,
        confirmedReviewFingerprint: review.reviewFingerprint);
      if (!mounted) return;
      setState(() => _data = _load());
      _message('Nuova revisione di preparazione salvata. Nessuna scheda attivata.');
    } catch (_) {
      _message('Revisione non disponibile: verifica la bozza, il check-in di oggi e gli eventuali aggiornamenti concorrenti.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String id) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final revision = await widget.store.read(id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Revisione preparata, non attiva'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(revision.id),
              Text('Bozza: ${revision.draftFingerprint}'),
              if (revision.restoredFrom != null) Text('Ripristino di: ${revision.restoredFrom}'),
              _SessionSummary(sessions: revision.sessions),
            ],
          )),
          actions: [TextButton(onPressed: () => Navigator.pop(dialog),child: const Text('Chiudi'))],
        ),
      );
    } catch (_) {
      _message('Revisione non leggibile o non più compatibile.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Versioni programma scientifico')),
    body: FutureBuilder(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: TextButton(
            onPressed: _busy ? null : () => setState(() => _data = _load()),
            child: const Text('Riprova'),
          ));
        }
        final data = snapshot.data;
        if (data == null) return const Center(child: CircularProgressIndicator());
        return ListView(padding: const EdgeInsets.all(16),children: [
          const Text('Area sperimentale di preparazione. Nessuna scheda può essere attivata. Il ripristino aggiunge una nuova revisione, non modifica gli allenamenti.'),
          const SizedBox(height:12),
          Text('Bozze disponibili',style:Theme.of(context).textTheme.titleLarge),
          for (final r in data.drafts)
            ListTile(title:Text('Bozza · ${r['created_at']}'),
              subtitle:Text(r['fingerprint'] as String,maxLines:1,overflow:TextOverflow.ellipsis),
              trailing:TextButton(onPressed:_busy ? null : () => _review(r['fingerprint'] as String),
                child:const Text('Prepara'))),
          const Divider(),
          Text('Storico revisioni',style:Theme.of(context).textTheme.titleLarge),
          if (data.revisions.isEmpty) const Text('Nessuna revisione preparata.'),
          for (var i=0;i<data.revisions.length;i++)
            ListTile(
              title:Text(i==0 ? 'Ultima revisione preparata' : 'Revisione precedente'),
              subtitle:Text(data.revisions[i]['created_at'] as String),
              onTap:_busy ? null : () => _open(data.revisions[i]['id'] as String),
              trailing:i==0 ? null : TextButton(
                onPressed:_busy ? null : () => _review(data.revisions[i]['id'] as String,restore:true),
                child:const Text('Ripristina')),
            ),
        ]);
      },
    ),
  );
}

class _SessionSummary extends StatelessWidget {
  final List<dynamic> sessions;
  const _SessionSummary({required this.sessions});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final day in sessions) ...[
        const SizedBox(height: 8),
        Text("Seduta ${(day['day'] as int)+1} · ${day['estimated_minutes']} min stimati"),
        for (final row in day['rows'] as List)
          Text("${row['name']} · ${row['sets']} × ${row['reps'][0]}–${row['reps'][1]}, RIR ${row['target_rir']}, ${row['rest_seconds']} s\nID: ${row['catalog_id']}"),
      ],
    ],
  );
}

class _ProgramReviewDialog extends StatefulWidget {
  final ScientificProgramReview review;
  const _ProgramReviewDialog({required this.review});
  @override
  State<_ProgramReviewDialog> createState() => _ProgramReviewDialogState();
}

class _ProgramReviewDialogState extends State<_ProgramReviewDialog> {
  bool _confirmed = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.review.restoreFrom == null ? 'Prepara revisione' : 'Prepara ripristino'),
    content: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Le varianti devono ancora essere approvate; carichi iniziali e giorni non sono prescritti. Questa operazione non attiva un programma.'),
        _SessionSummary(sessions:widget.review.sessions),
        CheckboxListTile(
          key:const ValueKey('scientific-program-confirm'),
          value:_confirmed,onChanged:(v)=>setState(()=>_confirmed=v==true),
          title:const Text('Confermo la sola preparazione di questa revisione.'),
        ),
      ],
    )),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Annulla')),
      FilledButton(key:const ValueKey('scientific-program-stage'),
        onPressed:_confirmed ? ()=>Navigator.pop(context,true) : null,
        child:const Text('Salva revisione')),
    ],
  );
}
