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
  'E14': ScientificEvidence("E14", "https://pubmed.ncbi.nlm.nih.gov/36199287/", "indexed_results_rechecked_2026-12-07_v011", "Progression through load or repetitions can both be used.", "Double progression; choose increments based on equipment and performance."),
  'E51': ScientificEvidence("E51", "https://pubmed.ncbi.nlm.nih.gov/34542869/", "indexed_results_rechecked_2026-12-07_v011", "12 studies, 414 participants; mean RIR underprediction 0.95 reps.", "Very high heterogeneity; do not correct estimates by a fixed offset."),
  'E85': ScientificEvidence("E85", "https://pubmed.ncbi.nlm.nih.gov/38393985/", "indexed_results_reviewed_2026-12-07_v011", "Similar observed quadriceps growth at 1–2 RIR and failure over eight weeks; greater acute fatigue with failure.", "Specific trained population and lower-body protocol; no universal equivalence."),
  'E86': ScientificEvidence("E86", "https://doi.org/10.3390/jfmk9010009", "indexed_results_reviewed_2026-12-07_v011", "Narrative review of ROM, tempo and execution.", "Limited direct evidence for strict technique; comfortable repeatable ROM is a software policy."),
  'E88': ScientificEvidence("E88", "https://pubmed.ncbi.nlm.nih.gov/43090668/", "full_text_sections_reviewed_2026-12-07_v011", "33 reviews; no joint acute–chronic interpretation for 13 selected combinations.", "Low or critically low review confidence; non-exhaustive combinations; not prospectively registered."),
  'E90': ScientificEvidence("E90", "https://pubmed.ncbi.nlm.nih.gov/29541130/", "indexed_abstract_or_excerpt_reviewed_2026-12-07_v012", "18 young men, eight weeks; low-load press and modified push-up showed comparable growth in studied protocol.", "Small sample; not proof of equivalence or a universal progression ladder."),
  'E91': ScientificEvidence("E91", "https://pubmed.ncbi.nlm.nih.gov/29466268/", "indexed_abstract_or_excerpt_reviewed_2026-12-07_v012", "Progressive calisthenic push-up intervention studied strength and thickness.", "Short trial; do not infer hypertrophy superiority."),
  'E92': ScientificEvidence("E92", "https://pubmed.ncbi.nlm.nih.gov/34125411/", "full_text_sections_reviewed_2026-12-07_v012", "Narrative review of time-efficient resistance training.", "Not a validated time predictor; density is not growth."),
  'E28': ScientificEvidence("E28", "https://pubmed.ncbi.nlm.nih.gov/32108724/", "abstract_rechecked_2026-12-07", "Individualizing volume relative to previous training improved CSA compared with standardized volume in trained individuals.", "Not validation of any exact adjustment step."),
  'E29': ScientificEvidence("E29", "https://doi.org/10.1152/japplphysiol.00284.2026", "indexed_results_rechecked_2026-12-07_v010", "+120% did not improve hypertrophy over +20% of habitual volume.", "Not proof large increases are always unsafe or ineffective; small changes are conservative policy."),
  'E52': ScientificEvidence("E52", "https://pubmed.ncbi.nlm.nih.gov/26280652/", "indexed_abstract_checked_2026-12-07", "Early muscle cross-sectional changes can include edema.", "Ten untrained young men, ultrasound; does not establish a universal measurement interval."),
  'E54': ScientificEvidence("E54", "https://doi.org/10.1152/japplphysiol.00476.2024", "indexed_results_checked_2026-12-07", "No clear advantage for hypertrophy from 30% or 60% volume increase over maintenance in this study.", "Trained men, lower body; full text fetch failed; no universal dose threshold."),
  'E68': ScientificEvidence("E68", "https://pubmed.ncbi.nlm.nih.gov/26423706/", "abstract_reviewed_2026-12-07_v08", "Subjective well-being indicators respond to training changes.", "Mixed sports and heterogeneous instruments; no validated GymApp threshold."),
  'E69': ScientificEvidence("E69", "https://doi.org/10.1007/s40279-022-01706-y", "full_text_sections_reviewed_2026-12-07_v08", "Acute sleep loss negatively affects exercise performance; strength subgroup pooled change -2.85%.", "Heterogeneous protocols; predominantly men; acute performance not longitudinal hypertrophy."),
  'E09': ScientificEvidence("E09", "https://pmc.ncbi.nlm.nih.gov/articles/PMC12922048/", "abstract_rechecked_2026-12-07", "No clear collective advantage; signal for rest-pause.", "Optional methods; avoid simultaneous increases in volume and fatigue."),
  'E10': ScientificEvidence("E10", "https://doi.org/10.1007/s40279-026-02428-1", "abstract_rechecked_2026-12-07_v010", "No consistently superior advanced method for growth.", "Hypertrophy network insufficient; 16 studies some concerns and 1 high risk of bias. Strength ranking does not establish hypertrophy ranking."),
  'E11': ScientificEvidence("E11", "https://pubmed.ncbi.nlm.nih.gov/39903375/", "full_text_sections_reviewed_2026-12-07_v012", "Shorter sessions; similar chronic adaptation estimates.", "Antagonist/noncompeting pairs when time is limited; monitor effort."),
  'E12': ScientificEvidence("E12", "https://pmc.ncbi.nlm.nih.gov/articles/PMC13043944/", "abstract_rechecked_2026-12-07", "Time-efficient technique with fatigue cost to consider.", "Track segments separately; replace work rather than adding indiscriminately."),
  'E80': ScientificEvidence("E80", "https://pubmed.ncbi.nlm.nih.gov/41718208/", "abstract_rechecked_2026-12-07_v010", "No aggregate hypertrophy superiority of advanced systems over traditional sets.", "Heterogeneous methods; not evidence for a specific myo-rep dose."),
  'E87': ScientificEvidence("E87", "https://pubmed.ncbi.nlm.nih.gov/41920484/", "full_text_sections_reviewed_2026-12-07_v011", "12 studies, 274 participants; hypertrophy SMD 0.04 (95% CI -0.29 to 0.36); perceived exertion higher.", "Heterogeneous protocols; not equivalence proof; text is internally inconsistent on lactate significance."),
  'E07': ScientificEvidence("E07", "https://pubmed.ncbi.nlm.nih.gov/35438660/", "abstract_or_indexed_results_rechecked_2026-12-07_v07", "Systematic exercise variation may contribute to regional growth.", "Keep exercises stable for monitoring progression; use purposeful variation."),
  'E08': ScientificEvidence("E08", "https://pubmed.ncbi.nlm.nih.gov/40570881/", "indexed_results_rechecked_2026-12-07_v09", "12 young-adult studies; small or trivial average site differences.", "Contrasts in mean length often small; not equivalent to every full vs partial ROM comparison."),
  'E34': ScientificEvidence("E34", "https://pmc.ncbi.nlm.nih.gov/articles/PMC12951042/", "full_text_sections_reviewed_2026-12-07_v07", "Narrative review highlights external torque in lengthened position.", "Mechanistic rationale not direct efficacy rating; no universal stretch rule."),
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
