/// Modelo de perfil de usuario (mock por ahora, se conectará a Supabase después).
class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    this.fullName,
    required this.sex,
    required this.birthDate,
    required this.heightCm,
    required this.activityLevel,
    required this.goal,
    this.targetWeightKg,
    this.macroSplit = const MacroSplit.defaultSplit(),
  });

  final String id;
  final String email;
  final String? fullName;
  final Sex sex;
  final DateTime birthDate;
  final double heightCm;
  final ActivityLevel activityLevel;
  final Goal goal;
  final double? targetWeightKg;
  final MacroSplit macroSplit;

  int get age {
    final now = DateTime.now();
    int age = now.year - birthDate.year;
    if (now.month < birthDate.month ||
        (now.month == birthDate.month && now.day < birthDate.day)) {
      age--;
    }
    return age;
  }

  UserProfile copyWith({
    String? fullName,
    Sex? sex,
    DateTime? birthDate,
    double? heightCm,
    ActivityLevel? activityLevel,
    Goal? goal,
    double? targetWeightKg,
    MacroSplit? macroSplit,
  }) {
    return UserProfile(
      id: id,
      email: email,
      fullName: fullName ?? this.fullName,
      sex: sex ?? this.sex,
      birthDate: birthDate ?? this.birthDate,
      heightCm: heightCm ?? this.heightCm,
      activityLevel: activityLevel ?? this.activityLevel,
      goal: goal ?? this.goal,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      macroSplit: macroSplit ?? this.macroSplit,
    );
  }
}

enum Sex {
  male('Hombre'),
  female('Mujer');

  const Sex(this.label);
  final String label;
}

enum ActivityLevel {
  sedentary('Sedentario', 1.2),
  light('Ligero', 1.375),
  moderate('Moderado', 1.55),
  very('Muy activo', 1.725),
  extra('Extra activo', 1.9);

  const ActivityLevel(this.label, this.factor);
  final String label;
  final double factor;
}

enum Goal {
  lose('Perder peso'),
  maintain('Mantener peso'),
  gain('Ganar peso');

  const Goal(this.label);
  final String label;
}

/// Configuración de macros basada en gramos por kg de peso corporal.
///
/// Flujo de cálculo:
/// 1. Proteína = weightKg × proteinGPerKg → kcal = grams × 4
/// 2. Grasa    = weightKg × fatGPerKg    → kcal = grams × 9
/// 3. Carbos   = (targetKcal − proteinKcal − fatKcal) / 4
class MacroSplit {
  const MacroSplit({
    required this.proteinGPerKg,
    required this.fatGPerKg,
  });

  /// Defaults: 2.0g/kg proteína, 1.0g/kg grasa
  const MacroSplit.defaultSplit()
      : proteinGPerKg = 2.0,
        fatGPerKg = 1.0;

  /// Gramos de proteína por kg de peso (rango típico: 1.6–2.2)
  final double proteinGPerKg;

  /// Gramos de grasa por kg de peso (rango típico: 0.8–1.0)
  final double fatGPerKg;

  MacroSplit copyWith({double? proteinGPerKg, double? fatGPerKg}) {
    return MacroSplit(
      proteinGPerKg: proteinGPerKg ?? this.proteinGPerKg,
      fatGPerKg: fatGPerKg ?? this.fatGPerKg,
    );
  }

  /// Convierte a Map para guardar en Supabase (JSONB).
  Map<String, double> toMap() => {
        'protein_g_per_kg': proteinGPerKg,
        'fat_g_per_kg': fatGPerKg,
      };
}
