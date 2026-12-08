// Transitional compatibility with the rest of the app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../exercise_catalog.dart';
import '../scientific_core/variant_registry.dart';

class ScientificCatalogReviewScreen extends StatefulWidget {
  final List<ExerciseCatalogEntry> catalog;
  const ScientificCatalogReviewScreen({super.key, required this.catalog});
  @override
  State<ScientificCatalogReviewScreen> createState() => _ScientificCatalogReviewScreenState();
}

String legacyReviewLabel(LegacyVariantStatus status) => switch (status) {
  LegacyVariantStatus.textCompatiblePendingReview => 'Testo compatibile, revisione necessaria',
  LegacyVariantStatus.requiresVariantReview => 'Variante da verificare',
  LegacyVariantStatus.noCandidate => 'Nessuna associazione legacy',
  LegacyVariantStatus.missing => 'Voce legacy mancante',
  LegacyVariantStatus.ambiguous => 'Identificatore legacy ambiguo',
  LegacyVariantStatus.changed => 'Voce legacy cambiata',
};

class _ScientificCatalogReviewScreenState extends State<ScientificCatalogReviewScreen> {
  late final ScientificVariantRegistry _registry;
  late final List<ScientificVariant> _variants;
  String _query = '';
  bool _onlyProblems = false;

  @override
  void initState() {
    super.initState();
    _registry = ScientificVariantRegistry(widget.catalog);
    _variants = scientificVariants.values.toList()
      ..sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  @override
  Widget build(BuildContext context) {
    final reviews = {for (final v in _variants) v.scientificId: _registry.review(v.scientificId)};
    final count = reviews.values.where((r) =>
      r.status == LegacyVariantStatus.textCompatiblePendingReview).length;
    final visible = _variants.where((v) =>
      (!_onlyProblems || reviews[v.scientificId]!.status != LegacyVariantStatus.textCompatiblePendingReview) &&
      (v.name.toLowerCase().contains(_query) || v.catalogId.contains(_query))).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Catalogo scientifico')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_variants.length} varianti definite · $count testi legacy compatibili'),
            const Text('Identità separate per nuove bozze. Nessuna variante è ancora approvata per l’attivazione. Nessuna associazione retroattiva.'),
            TextField(key: const ValueKey('scientific-variant-search'),
              decoration: const InputDecoration(labelText: 'Cerca variante o ID'),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase())),
            SwitchListTile(key: const ValueKey('scientific-variant-filter'),
              title: const Text('Solo associazioni da verificare'),
              value: _onlyProblems,
              onChanged: (v) => setState(() => _onlyProblems = v)),
          ],
        )),
        Expanded(child: ListView.builder(
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final v = visible[index];
            final r = reviews[v.scientificId]!;
            final available = _registry.byCatalogId(v.catalogId) != null;
            return ExpansionTile(
              key: ValueKey(v.catalogId),
              title: Text(v.name),
              subtitle: Text(legacyReviewLabel(r.status)),
              children: [
                ListTile(title: const Text('Identità canonica'), subtitle: SelectableText(v.catalogId)),
                ListTile(title: const Text('Configurazione proposta'), subtitle: Text(v.definition)),
                ListTile(title: const Text('Attrezzatura del motore'),
                  subtitle: Text(v.exercise.equipment.isEmpty ? 'Corpo libero' :
                    (v.exercise.equipment.toList()..sort()).join(', '))),
                ListTile(title: const Text('Revisione del catalogo esistente'),
                  subtitle: Text('${r.mobileId ?? "Nessun ID"} · ${r.reason}')),
                if (!available) const ListTile(title: Text('Collisione ID: variante non utilizzabile.')),
                ListTile(title: const Text('Fingerprint definizione'), subtitle: SelectableText(v.fingerprint)),
                const ListTile(title: Text('Configurazione da confermare e revisione indipendente necessaria.')),
              ],
            );
          },
        )),
      ]),
    );
  }
}
