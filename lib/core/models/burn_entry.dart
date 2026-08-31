/// Una entrada de "calorías gastadas del día" en `burn_logs`.
///
/// Decisión D8: solo existe UN valor total por día y usuario (kcal quemadas por
/// actividad), editable vía upsert. La fuente inicial es `'manual'`; los campos
/// `garmin_*` quedan preparados para cuando Garmin reabra (Vívosmart 5), pero
/// el webhook todavía NO se implementa.
class BurnEntry {
  const BurnEntry({
    required this.id,
    required this.userId,
    required this.loggedDate,
    required this.caloriesKcal,
    required this.source, // 'manual' | 'garmin' (valores CHECK de BD)
    this.garminSummaryId,
  });

  /// Convierte una fila de `burn_logs` (snake_case de Supabase) al modelo.
  ///
  /// `calories_kcal` llega como `int` (INTEGER de Postgres); las fechas se
  /// reciben en ISO8601 y `garmin_summary_id` puede venir como `null`. El
  /// parseo es defensivo: ante datos malformados se usan defaults seguros.
  factory BurnEntry.fromJson(Map<String, dynamic> json) {
    return BurnEntry(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? '',
      loggedDate: DateTime.tryParse(json['logged_date'] as String? ?? '') ??
          DateTime.now(),
      caloriesKcal: json['calories_kcal'] as int? ?? 0,
      source: json['source'] as String? ?? 'manual',
      garminSummaryId: json['garmin_summary_id'] as String?,
    );
  }

  final String id;
  final String userId;
  final DateTime loggedDate;
  final int caloriesKcal;
  final String source; // 'manual' | 'garmin'
  final String? garminSummaryId;

  /// Etiqueta en español para la UI.
  String get sourceLabel => source == 'garmin' ? 'Garmin' : 'Manual';

  BurnEntry copyWith({
    String? id,
    String? userId,
    DateTime? loggedDate,
    int? caloriesKcal,
    String? source,
    String? garminSummaryId,
  }) {
    return BurnEntry(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      loggedDate: loggedDate ?? this.loggedDate,
      caloriesKcal: caloriesKcal ?? this.caloriesKcal,
      source: source ?? this.source,
      garminSummaryId: garminSummaryId ?? this.garminSummaryId,
    );
  }
}
