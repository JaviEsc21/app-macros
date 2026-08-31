/// Un registro de peso en `weight_logs` (manual o sincronizado desde Garmin).
///
/// Esta es una decisión D5: `source` solo admite `'garmin'` y `'manual'`
/// (constraint CHECK en BD). Los campos `garmin_*` son `null` cuando el
/// registro fue capturado manualmente.
class WeightEntry {
  const WeightEntry({
    required this.id,
    required this.weightKg,
    required this.source, // 'garmin' | 'manual' (valores CHECK de BD)
    this.garminSummaryId,
    this.garminTimestamp,
    required this.loggedAt,
  });

  /// Convierte una fila de `weight_logs` (snake_case de Supabase) al modelo.
  ///
  /// `weight_kg` puede llegar como `int` o `double` (numeric de Postgres);
  /// las fechas se reciben en ISO8601 y `garmin_*` pueden venir como `null`.
  factory WeightEntry.fromJson(Map<String, dynamic> json) {
    final garminTimestamp = json['garmin_timestamp'] as String?;
    return WeightEntry(
      id: json['id'] as String,
      weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0,
      source: json['source'] as String? ?? 'manual',
      garminSummaryId: json['garmin_summary_id'] as String?,
      garminTimestamp:
          garminTimestamp != null ? DateTime.tryParse(garminTimestamp) : null,
      loggedAt: DateTime.tryParse(json['logged_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  final String id;
  final double weightKg;
  final String source; // 'garmin' | 'manual'
  final String? garminSummaryId;
  final DateTime? garminTimestamp;
  final DateTime loggedAt;

  /// Etiqueta en español para la UI.
  String get sourceLabel => source == 'garmin' ? 'Garmin' : 'Manual';

  WeightEntry copyWith({
    String? id,
    double? weightKg,
    String? source,
    String? garminSummaryId,
    DateTime? garminTimestamp,
    DateTime? loggedAt,
  }) {
    return WeightEntry(
      id: id ?? this.id,
      weightKg: weightKg ?? this.weightKg,
      source: source ?? this.source,
      garminSummaryId: garminSummaryId ?? this.garminSummaryId,
      garminTimestamp: garminTimestamp ?? this.garminTimestamp,
      loggedAt: loggedAt ?? this.loggedAt,
    );
  }
}