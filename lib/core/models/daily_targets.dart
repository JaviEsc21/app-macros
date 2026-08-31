/// Metas diarias calculadas por Mifflin-St Jeor.
class DailyTargets {
  const DailyTargets({
    required this.targetCaloriesKcal,
    required this.targetProteinG,
    required this.targetCarbsG,
    required this.targetFatG,
    required this.bmrKcal,
    required this.tdeeKcal,
  });

  final int targetCaloriesKcal;
  final double targetProteinG;
  final double targetCarbsG;
  final double targetFatG;
  final int bmrKcal;
  final int tdeeKcal;
}
