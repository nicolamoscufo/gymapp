import 'catalog.dart';

/// Selected evidence records from Python v0.13, translated/condensed.
/// Review statuses are inherited from the source; not a new paper audit.
/// A related study is not proof of efficacy of each linked exercise.
class ScientificEvidence {
  final String id;
  final String url;
  final String reviewStatus;
  final String finding;
  final String limitation;
  const ScientificEvidence(this.id, this.url, this.reviewStatus,
      this.finding, this.limitation);
}

const scientificEvidence = <String, ScientificEvidence>{
  'E01': ScientificEvidence("E01", "https://pubmed.ncbi.nlm.nih.gov/41843416/", "abstract_or_indexed_results_rechecked_2026-12-07_v07", "Overview of 137 reviews; greater volume can favor hypertrophy.", "Healthy adults; ten sets per week is not a necessary threshold or individual optimum."),
  'E03': ScientificEvidence("E03", "https://pubmed.ncbi.nlm.nih.gov/41343037/", "abstract_rechecked_2026-12-07_v010", "67 studies, 2058 participants; diminishing returns and fractional counting model.", "Indirect weight 0.5 is an accounting estimate, not biological stimulus."),
  'E04': ScientificEvidence("E04", "https://pubmed.ncbi.nlm.nih.gov/38970765/", "indexed_results_rechecked_2026-12-07_v011", "Closer proximity to failure associated with hypertrophy.", "Exploratory meta-regression; exact dose response uncertain; failure not mandatory."),
  'E05': ScientificEvidence("E05", "https://pmc.ncbi.nlm.nih.gov/articles/PMC11349676/", "full_text_sections_reviewed_2026-12-07_v07", "Possible small benefit from longer rest intervals.", "No absolute optimum; consider performance."),
  'E06': ScientificEvidence("E06", "https://pubmed.ncbi.nlm.nih.gov/37414459/", "fulltext_abstract_methods_results_sections_accessible_2026-12-07", "Multiple load, set and frequency combinations effective.", "Select rep range for tolerability, exercise and time."),
  'E17': ScientificEvidence("E17", "https://pubmed.ncbi.nlm.nih.gov/32922646/", "indexed_results_rechecked_2026-12-07_v09", "47 untrained men, eight weeks; incline advantage at one ultrasound site.", "Not a universal angle; not a dumbbell trial."),
  'E18': ScientificEvidence("E18", "https://pubmed.ncbi.nlm.nih.gov/35819335/", "indexed_results_rechecked_2026-12-07_v09", "21 adults, 12 weeks; overhead cable extension favored long head and total triceps.", "Protocol-specific; other heads also grew."),
  'E19': ScientificEvidence("E19", "https://pubmed.ncbi.nlm.nih.gov/42829982/", "indexed_results_rechecked_2026-12-07_v09", "21 untrained adults, 12 weeks; regional differences with incline versus preacher curl.", "Single dumbbell study; no significant overall flexor difference; no isolation of individual heads."),
  'E20': ScientificEvidence("E20", "https://pubmed.ncbi.nlm.nih.gov/40692697/", "full_text_sections_rechecked_2026-12-07_v010", "24 trained adults, eight weeks; similar results with cable and dumbbell lateral raises.", "Small sample and standardized ROM."),
  'E21': ScientificEvidence("E21", "https://pubmed.ncbi.nlm.nih.gov/33009197/", "indexed_results_rechecked_2026-12-07_v09", "20 adults, 12 weeks; seated leg curl favored biarticular hamstrings.", "No clear short-head advantage; not a comparison with hip hinge."),
  'E22': ScientificEvidence("E22", "https://pubmed.ncbi.nlm.nih.gov/38156065/", "full_text_sections_reviewed_2026-12-07_v09", "14 untrained adults, 12 weeks; standing favored gastrocnemius; soleus similar.", "Does not establish seated superiority for soleus."),
  'E23': ScientificEvidence("E23", "https://pubmed.ncbi.nlm.nih.gov/41630124/", "indexed_results_rechecked_2026-12-07_v09", "17 untrained adults, 12 weeks; knee extension favored rectus femoris compared with leg press.", "Leg press also grew other muscles; not interchangeable in a whole program."),
  'E26': ScientificEvidence("E26", "https://pubmed.ncbi.nlm.nih.gov/39809454/", "abstract_checked_2026-12-07", "63 young women, eight weeks; site-specific differences with preacher versus incline curls.", "Ultrasound sites do not demonstrate head isolation."),
  'E37': ScientificEvidence("E37", "https://pubmed.ncbi.nlm.nih.gov/40276368/", "targeted_review", "12 articles; hip extension training can increase gluteus maximus.", "Does not rank exercises head to head; overlaps E24."),
  'E45': ScientificEvidence('E45', 'https://pubmed.ncbi.nlm.nih.gov/40082069/', 'abstract_checked_2026-12-07', '15 young men; 10 weeks within-person; matched resistance profiles, preacher and Bayesian cable curls showed similar muscle thickness changes', 'Small sample, ultrasound; does not disprove dumbbell-specific comparisons'),
  'E46': ScientificEvidence('E46', 'https://pubmed.ncbi.nlm.nih.gov/41379528/', 'abstract_checked_2026-12-07', 'Leg extension favored rectus femoris; squat favored vastus lateralis especially distal site', 'Abstract only; not a universal rank of exercises'),
  'E15': ScientificEvidence('E15', 'https://pubmed.ncbi.nlm.nih.gov/21131862/', 'abstract_or_indexed_results_rechecked_2026-12-07_v07', 'Reduced training doses maintained adaptations under specific conditions; age differences matter.', 'No universally applicable maintenance fraction.'),
  'E56': ScientificEvidence('E56', 'https://pubmed.ncbi.nlm.nih.gov/33629972/', 'abstract_or_indexed_results_rechecked_2026-12-07_v07', 'Narrative review: lower doses can maintain adaptations in some populations.', 'Sparse athlete-specific evidence; no universal maintenance percentage.'),
};

const scientificAccountingEvidence = 'E03';

/// Returns only existing records, in deterministic order. Fail closed on
/// unknown references, without suggesting that their scientific claims are
/// automatically applicable to the user.
List<ScientificEvidence> resolveScientificEvidence(Iterable<String> ids) {
  final sorted = ids.toSet().toList()..sort();
  return List.unmodifiable([
    for (final id in sorted)
      scientificEvidence[id] ??
          (throw FormatException('Unknown scientific reference: $id')),
  ]);
}

void checkScientificEvidenceCoverage() {
  resolveScientificEvidence({
    'E01', 'E03', 'E04', 'E05', 'E06',
    for (final e in scientificCatalog.values) ...e.evidence,
  });
}
