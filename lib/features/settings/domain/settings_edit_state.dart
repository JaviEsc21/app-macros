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
    this.weightEdited = false,
    this.dirty = false,
  });

  final double weightKg;
  final double heightCm;
  final ActivityLevel activityLevel;
  final Goal goal;
  final MacroSplit macroSplit;
  final double? targetWeightKg;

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
  }) {
    state = TargetsEditState(
      weightKg: weightKg,
      heightCm: heightCm,
      activityLevel: activityLevel,
      goal: goal,
      macroSplit: macroSplit,
      targetWeightKg: targetWeightKg,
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

  void setGoal(Goal value) {
    state = state.copyWith(goal: value, dirty: true);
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
