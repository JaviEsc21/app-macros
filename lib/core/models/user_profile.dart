/// Modelo de perfil de usuario (persistido en `profiles` de Supabase).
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
    this.weightKg,
    this.targetWeightKg,
    this.bodyFatPct,
    this.calorieAdjustmentPct,
    this.macroSplit = const MacroSplit.defaultSplit(),
  });

  /// Convierte una fila de `profiles` (snake_case de Supabase) al modelo.
  ///
  /// `sex`/`activity_level`/`goal` se parsean por `.name` con fallback;
  /// `birth_date` es una fecha 'YYYY-MM-DD' (sin hora); `macro_split` es un
  /// JSONB con `protein_g_per_kg`/`fat_g_per_kg`.
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return UserProfile(
      id: json['id'] as String,
      email: json['email'] as String? ?? '',
      fullName: json['full_name'] as String?,
      sex: Sex.values.firstWhere(
        (s) => s.name == json['sex'],
        orElse: () => Sex.male,
      ),
      birthDate:
          DateTime.tryParse(json['birth_date'] as String? ?? '') ?? today,
      heightCm: (json['height_cm'] as num?)?.toDouble() ?? 0,
      activityLevel: ActivityLevel.values.firstWhere(
        (a) => a.name == json['activity_level'],
        orElse: () => ActivityLevel.moderate,
      ),
      goal: Goal.fromLegacy(json['goal'] as String?),
      weightKg: (json['weight_kg'] as num?)?.toDouble(),
      targetWeightKg: (json['target_weight_kg'] as num?)?.toDouble(),
      bodyFatPct: (json['body_fat_pct'] as num?)?.toDouble(),
      calorieAdjustmentPct: (json['calorie_adjustment_pct'] as num?)?.toInt(),
      macroSplit: json['macro_split'] is Map<String, dynamic>
          ? MacroSplit.fromMap(json['macro_split'] as Map<String, dynamic>)
          : const MacroSplit.defaultSplit(),
    );
  }

  final String id;
  final String email;
  final String? fullName;
  final Sex sex;
  final DateTime birthDate;
  final double heightCm;
  final ActivityLevel activityLevel;
  final Goal goal;

  /// Peso actual (kg) usado para calcular las metas. La app no guarda
  /// historial de peso: el seguimiento se hace en Garmin Connect.
  final double? weightKg;
  final double? targetWeightKg;

  /// % de grasa corporal (opcional). Si existe: BMR Katch-McArdle y g/kg
  /// sobre masa magra.
  final double? bodyFatPct;

  /// Ajuste calórico en % del TDEE; `null` = default del [goal].
  final int? calorieAdjustmentPct;
  final MacroSplit macroSplit;

  int get age => birthDate.ageYears;

  UserProfile copyWith({
    String? fullName,
    Sex? sex,
    DateTime? birthDate,
    double? heightCm,
    ActivityLevel? activityLevel,
    Goal? goal,
    double? weightKg,
    double? targetWeightKg,
    double? bodyFatPct,
    int? calorieAdjustmentPct,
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
      weightKg: weightKg ?? this.weightKg,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      bodyFatPct: bodyFatPct ?? this.bodyFatPct,
      calorieAdjustmentPct: calorieAdjustmentPct ?? this.calorieAdjustmentPct,
      macroSplit: macroSplit ?? this.macroSplit,
    );
  }
}

/// Edad en años cumplidos a partir de una fecha de nacimiento.
extension AgeOnDateTime on DateTime {
  int get ageYears {
    final now = DateTime.now();
    int age = now.year - year;
    if (now.month < month || (now.month == month && now.day < day)) {
      age--;
    }
    return age;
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
  cleanBulk('Volumen (limpio)'),
  cut('Definición'),
  recomp('Recomposición corporal');

  const Goal(this.label);
  final String label;

  /// Compatibilidad con valores antiguos guardados en BD
  static Goal fromLegacy(String? value) {
    return switch (value) {
      'gain' => Goal.cleanBulk,
      'lose' => Goal.cut,
      'maintain' => Goal.recomp,
      'cleanBulk' => Goal.cleanBulk,
      'cut' => Goal.cut,
      'recomp' => Goal.recomp,
      _ => Goal.recomp,
    };
  }

  /// Valor a guardar en BD (usamos los nuevos nombres)
  String toDbValue() => name;

  /// Ajuste calórico por defecto, en % del TDEE.
  int get defaultAdjustmentPct => switch (this) {
        Goal.cut => -15,
        Goal.recomp => -10,
        Goal.cleanBulk => 10,
      };

  /// Opciones de ajuste (en %) ofrecidas en la UI para este objetivo.
  List<int> get adjustmentOptions => switch (this) {
        Goal.cut => const [-10, -15, -20, -25],
        Goal.recomp => const [0, -5, -10],
        Goal.cleanBulk => const [5, 10, 15],
      };
}

/// Configuración de macros en gramos por kg. La masa de referencia es la
/// masa magra si el perfil tiene % de grasa, o el peso total si no.
///
/// Flujo de cálculo:
/// 1. Proteína = masa × proteinGPerKg → kcal = grams × 4
/// 2. Grasa    = masa × fatGPerKg    → kcal = grams × 9
/// 3. Carbos   = (targetKcal − proteinKcal − fatKcal) / 4
class MacroSplit {
  const MacroSplit({required this.proteinGPerKg, required this.fatGPerKg});

  /// Defaults: 2.0g/kg proteína, 1.0g/kg grasa
  const MacroSplit.defaultSplit() : proteinGPerKg = 2.0, fatGPerKg = 1.0;

  /// Convierte un map JSONB de `macro_split` a [MacroSplit]. Los valores
  /// faltantes/deformados caen a los defaults (2.0/1.0).
  factory MacroSplit.fromMap(Map<String, dynamic> map) {
    return MacroSplit(
      proteinGPerKg: (map['protein_g_per_kg'] as num?)?.toDouble() ?? 2.0,
      fatGPerKg: (map['fat_g_per_kg'] as num?)?.toDouble() ?? 1.0,
    );
  }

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
