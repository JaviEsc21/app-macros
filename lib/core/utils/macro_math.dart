/// Utilidades de aritmética de macros.
///
/// Fuente única de verdad para redondeos consistentes con la BD
/// (`ROUND(x, 2)` del trigger `calculate_ingredient_macros`, §2.2 del
/// PROJECT_PLAN). Tanto [Food] como [DishCalculator] dependen de aquí
/// para evitar fórmulas duplicadas con diferentes precisiones.
library;

/// Redondea a 2 decimales.
double round2(double v) => (v * 100).roundToDouble() / 100;