enum HealthCategory {
  excellent,
  good,
  fair,
  caution,
  needsAttention,
}

class HealthScoreResult {
  final double totalScore;
  final HealthCategory category;
  final Map<String, double> subScores;
  final String message;
  final String stabilityStatus;

  HealthScoreResult({
    required this.totalScore,
    required this.category,
    required this.subScores,
    required this.message,
    required this.stabilityStatus,
  });
}
