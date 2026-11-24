import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/user_profile.dart';

/// Estado de la edición del perfil (pantalla "Mi perfil").
class ProfileEditState {
  const ProfileEditState({
    required this.fullName,
    required this.sex,
    required this.birthDate,
    this.dirty = false,
  });

  final String fullName;
  final Sex? sex;
  final DateTime? birthDate;
  final bool dirty;

  bool get canSave =>
      fullName.trim().isNotEmpty && sex != null && birthDate != null;

  ProfileEditState copyWith({
    String? fullName,
    Sex? sex,
    DateTime? birthDate,
    bool? dirty,
  }) {
    return ProfileEditState(
      fullName: fullName ?? this.fullName,
      sex: sex ?? this.sex,
      birthDate: birthDate ?? this.birthDate,
      dirty: dirty ?? this.dirty,
    );
  }
}

/// Estado de la edición de objetivos (pantalla "Objetivos").
class TargetsEditState {
  const TargetsEditState({
    required this.weightKg,
    required this.heightCm,
    required this.activityLevel,
    required this.goal,
    required this.macroSplit,
    this.targetWeightKg,
    this.bodyFatPct,
    this.calorieAdjustmentPct,
    this.weightEdited = false,
    this.dirty = false,
  });

  final double weightKg;
  final double heightCm;
  final ActivityLevel activityLevel;
  final Goal goal;
  final MacroSplit macroSplit;
  final double? targetWeightKg;

  /// % de grasa corporal (null = desconocido → Mifflin + g/kg peso total).
  final double? bodyFatPct;

  /// Ajuste calórico en % del TDEE (null = default del objetivo).
  final int? calorieAdjustmentPct;

  /// Ajuste efectivo: el elegido, o el default del objetivo.
  int get effectiveAdjustmentPct =>
      calorieAdjustmentPct ?? goal.defaultAdjustmentPct;

  /// `true` si el usuario editó manualmente el campo de peso. Evita persistir
  /// un `weight_log` ficticio (70.0) cuando no hay registro previo.
  final bool weightEdited;
  final bool dirty;

  bool get canSave =>
      weightKg >= 20 && weightKg <= 300 && heightCm >= 50 && heightCm <= 250;

  TargetsEditState copyWith({
    double? weightKg,
    double? heightCm,
    ActivityLevel? activityLevel,
    Goal? goal,
    MacroSplit? macroSplit,
    double? targetWeightKg,
    double? Function()? bodyFatPct,
    int? Function()? calorieAdjustmentPct,
    bool? weightEdited,
    bool? dirty,
  }) {
    return TargetsEditState(
      weightKg: weightKg ?? this.weightKg,
      heightCm: heightCm ?? this.heightCm,
      activityLevel: activityLevel ?? this.activityLevel,
      goal: goal ?? this.goal,
      macroSplit: macroSplit ?? this.macroSplit,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      bodyFatPct: bodyFatPct != null ? bodyFatPct() : this.bodyFatPct,
      calorieAdjustmentPct: calorieAdjustmentPct != null
          ? calorieAdjustmentPct()
          : this.calorieAdjustmentPct,
      weightEdited: weightEdited ?? this.weightEdited,
      dirty: dirty ?? this.dirty,
    );
  }
}

/// Notifier de la edición del perfil. Estilo de `OnboardingNotifier`.
class ProfileEditNotifier extends StateNotifier<ProfileEditState> {
  ProfileEditNotifier(super.state);

  /// Pobla el estado con los datos cargados del perfil.
  void load({
    required String fullName,
    required Sex sex,
    required DateTime? birthDate,
  }) {
    state = ProfileEditState(
      fullName: fullName,
      sex: sex,
      birthDate: birthDate,
    );
  }

  void setFullName(String value) {
    state = state.copyWith(fullName: value, dirty: true);
  }

  void setSex(Sex value) {
    state = state.copyWith(sex: value, dirty: true);
  }

  void setBirthDate(DateTime value) {
    state = state.copyWith(birthDate: value, dirty: true);
  }
}

/// Notifier de la edición de objetivos. Estilo de `OnboardingNotifier`.
class TargetsEditNotifier extends StateNotifier<TargetsEditState> {
  TargetsEditNotifier(super.state);

  /// Pobla el estado con los datos cargados.
  void load({
    required double weightKg,
    required double heightCm,
    required ActivityLevel activityLevel,
    required Goal goal,
    required MacroSplit macroSplit,
    double? targetWeightKg,
    double? bodyFatPct,
    int? calorieAdjustmentPct,
  }) {
    state = TargetsEditState(
      weightKg: weightKg,
      heightCm: heightCm,
      activityLevel: activityLevel,
      goal: goal,
      macroSplit: macroSplit,
      targetWeightKg: targetWeightKg,
      bodyFatPct: bodyFatPct,
      calorieAdjustmentPct: calorieAdjustmentPct,
    );
  }

  void setWeight(double value) {
    state = state.copyWith(weightKg: value, weightEdited: true, dirty: true);
  }

  void setTargetWeight(double value) {
    state = state.copyWith(targetWeightKg: value, dirty: true);
  }

  void setHeight(double value) {
    state = state.copyWith(heightCm: value, dirty: true);
  }

  void setActivityLevel(ActivityLevel value) {
    state = state.copyWith(activityLevel: value, dirty: true);
  }

  /// Al cambiar de objetivo el ajuste vuelve al default del nuevo objetivo
  /// (un -20 % de definición no tiene sentido en volumen).
  void setGoal(Goal value) {
    if (value == state.goal) return;
    state = state.copyWith(
      goal: value,
      calorieAdjustmentPct: () => null,
      dirty: true,
    );
  }

  void setCalorieAdjustmentPct(int value) {
    state = state.copyWith(calorieAdjustmentPct: () => value, dirty: true);
  }

  /// `null` borra el % de grasa (vuelve a Mifflin + g/kg sobre peso total).
  void setBodyFatPct(double? value) {
    state = state.copyWith(bodyFatPct: () => value, dirty: true);
  }

  void setProteinGPerKg(double value) {
    state = state.copyWith(
      macroSplit: MacroSplit(
        proteinGPerKg: value,
        fatGPerKg: state.macroSplit.fatGPerKg,
      ),
      dirty: true,
    );
  }

  void setFatGPerKg(double value) {
    state = state.copyWith(
      macroSplit: MacroSplit(
        proteinGPerKg: state.macroSplit.proteinGPerKg,
        fatGPerKg: value,
      ),
      dirty: true,
    );
  }

  void setMacros(MacroSplit split) {
    state = state.copyWith(macroSplit: split, dirty: true);
  }
}
