import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// Transitional compatibility with the rest of the app; migrate together.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../exercise_catalog.dart';
import '../scientific_core/scientific_backup.dart';
import '../scientific_core/integrity.dart';

import '../scientific_core/catalog.dart';
import '../scientific_core/scientific_persistence.dart';
import 'scientific_program_screen.dart';
import 'scientific_specialization_screen.dart';

/// Local archival only. Never reconstructs or activates a legacy schedule.
class ScientificArchiveScreen extends StatefulWidget {
  final ScientificPersistence storage;
  const ScientificArchiveScreen({super.key, required this.storage});

  @override
  State<ScientificArchiveScreen> createState() => _ScientificArchiveScreenState();
}

class _ScientificArchiveScreenState extends State<ScientificArchiveScreen> {
  late Future<List<Map<String, Object?>>> _records;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _records = widget.storage.listDrafts();
  }

  void _reload() => setState(() => _records = widget.storage.listDrafts());

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm(String title,String message,String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title:Text(title),content:Text(message),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Annulla')),
          FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:Text(action)),
        ],
      ),
    ) ?? false;

  Future<void> _backup({required bool restore}) async {
    if (_busy) return;
    setState(()=>_busy=true);
    try {
      final catalog=await loadExerciseCatalog();
      final backup=ScientificBackup(widget.storage.db,widget.storage.programs(catalog));
      if (!mounted) return;
      if (!restore) {
        if (!await _confirm('Esporta archivio scientifico?',
            'Il file JSON non è cifrato e contiene dati di salute e allenamento. Scegli una posizione privata. Il backup ordinario resta separato.','Esporta')) {
          return;
        }
        final raw=await backup.exportJson();
        final path=await FilePicker.saveFile(dialogTitle:'Esporta archivio scientifico',
          fileName:'gymapp_scientific_backup.json',type:FileType.custom,
          allowedExtensions:['json'],bytes:Uint8List.fromList(utf8.encode(raw)));
        if (path!=null) _message('Archivio scientifico esportato.');
      } else {
        final picked=await FilePicker.pickFiles(type:FileType.custom,
          allowedExtensions:['json'],withData:false);
        if (picked==null || picked.files.isEmpty) return;
        final file=picked.files.single;
        if(file.path==null || file.size>StrictScientificJson.maxBytes) {
          throw const FormatException('unsupported or oversized file');
        }
        final input=File(file.path!);
        // Read at most the allowed size plus one byte, even if the file grows.
        final handle=await input.open();
        late final List<int> bytes;
        try {
          bytes=await handle.read(StrictScientificJson.maxBytes+1);
        } finally {
          await handle.close();
        }
        if(bytes.length>StrictScientificJson.maxBytes) {
          throw const FormatException('oversized file');
        }
        final review=ScientificBackup.inspect(utf8.decode(bytes));
        if(!mounted) return;
        final counts=review.counts.entries.map((e)=>'${e.key}: ${e.value}').join('\n');
        if(!await _confirm('Ripristina archivio scientifico?',
            'Solo in archivio scientifico vuoto. Nessuna scheda ordinaria verrà modificata. Le osservazioni richiedono le fonti originali.\n\n$counts','Ripristina')) {
          return;
        }
        await backup.restore(review,confirmedFingerprint:review.fingerprint);
        if(mounted) _reload();
        _message('Archivio scientifico ripristinato.');
      }
    } catch (_) {
      _message('Operazione non riuscita: verifica integrità, dimensione del file e archivio di destinazione.');
    } finally {
      if(mounted) setState(()=>_busy=false);
    }
  }

  Future<void> _open(String digest) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final audited = await widget.storage.loadDraft(digest);
      if (!mounted) return;
      if (audited == null || audited.inputSnapshot == null || audited.volume == null) {
        _message('Bozza non disponibile.');
        _reload();
        return;
      }
      final plan = (jsonDecode(audited.inputSnapshot!) as Map)['plan'] as List;
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Bozza scientifica archiviata'),
          content: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Audit ricalcolato. Bozza non attiva; non costituisce una prescrizione aggiornata o una conferma di idoneità.'),
              Text('Serie settimanali: ${audited.volume!.totalSets}'),
              for (var d = 0; d < plan.length; d++) ...[
                const SizedBox(height: 8),
                Text('Seduta ${d + 1} · ${audited.minutes[d]} min stimati'),
                for (final row in plan[d] as List)
                  Text("${scientificCatalog[row['exercise']]!.name}: ${row['sets']} × ${row['reps'][0]}–${row['reps'][1]}, RIR ${row['rir']}, recupero ${row['rest']} s"),
              ],
              const SizedBox(height: 12),
              for (final flag in audited.reviewFlags) Text('Revisione: $flag'),
              const SizedBox(height: 8),
              SelectableText('SHA-256: $digest'),
            ],
          )),
          actions: [TextButton(onPressed: () => Navigator.pop(dialog),
            child: const Text('Chiudi'))],
        ),
      );
    } catch (_) {
      _message('Bozza non leggibile o non più compatibile con l’audit. Nessun programma attivato.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove({String? digest}) async {
    if (_busy) return;
    final all = digest == null;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(all ? 'Cancella dati scientifici?' : 'Elimina questa bozza?'),
        content: Text(all
          ? 'Verranno cancellate tutte le bozze, le revisioni di programma, i check-in e le osservazioni scientifiche locali. Le schede e gli allenamenti ordinari non saranno modificati. L’operazione non è reversibile dall’app.'
          : 'Verrà eliminata solo la bozza selezionata.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Elimina')),
        ],
      ),
    );
    if (!mounted || accepted != true || _busy) return;
    setState(() => _busy = true);
    try {
      if (digest == null) {
        await widget.storage.clearScientificData();
      } else {
        await widget.storage.deleteDraft(digest);
      }
      if (mounted) _reload();
    } catch (_) {
      _message('Cancellazione non riuscita. Le bozze collegate a revisioni preparate richiedono la cancellazione dell’archivio scientifico completo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Archivio scientifico'), actions: [
      IconButton(key: const ValueKey('scientific-program-history'),
        icon: const Icon(Icons.history), tooltip: 'Versioni programma scientifico',
        onPressed: _busy ? null : () => showScientificPrograms(context, widget.storage)),
    ]),
    body: FutureBuilder<List<Map<String, Object?>>>(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: TextButton(onPressed: _busy ? null : _reload,
            child: const Text('Archivio non disponibile. Riprova')));
        }
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final records = snapshot.data!;
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Archivio locale sperimentale. Le bozze non sono schede attive. Usa il backup scientifico separato; il backup ordinario non include queste tabelle. La cancellazione non elimina eventuali copie di backup del dispositivo.'),
          const SizedBox(height: 12),
          if (records.isEmpty) const Text('Nessuna bozza archiviata.'),
          for (final r in records)
            ListTile(
              title: Text('Bozza · ${r['created_at']}'),
              subtitle: Text(r['fingerprint'] as String, maxLines: 1,
                overflow: TextOverflow.ellipsis),
              onTap: _busy ? null : () => _open(r['fingerprint'] as String),
              trailing: IconButton(icon: const Icon(Icons.delete_outline),
                tooltip: 'Elimina bozza', onPressed: _busy ? null :
                  () => _remove(digest: r['fingerprint'] as String)),
            ),
          const Divider(),
          OutlinedButton(key: const ValueKey('scientific-specialization-review'),
            onPressed: _busy ? null : () => showScientificSpecialization(context, widget.storage),
            child: const Text('Specializzazione · verifica prerequisiti')),
          OutlinedButton(onPressed:_busy ? null : ()=>_backup(restore:false),
            child:const Text('Esporta backup scientifico')),
          OutlinedButton(onPressed:_busy ? null : ()=>_backup(restore:true),
            child:const Text('Ripristina backup scientifico')),
          OutlinedButton(key: const ValueKey('scientific-clear-data'),
            onPressed: _busy ? null : () => _remove(),
            child: const Text('Cancella tutti i dati scientifici locali')),
        ]);
      },
    ),
  );
}
