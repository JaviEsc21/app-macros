import 'package:app_macros/core/utils/birth_date_input.dart';
import 'package:flutter_test/flutter_test.dart';

/// Entrada manual de la fecha de nacimiento en formato dd/mm/aaaa.
void main() {
  String type(String raw) => const DdMmYyyyInputFormatter()
      .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: raw))
      .text;

  test('mete las barras mientras se escribe', () {
    expect(type('3'), '3');
    expect(type('30'), '30');
    expect(type('301'), '30/1');
    expect(type('3010'), '30/10');
    expect(type('30102'), '30/10/2');
    expect(type('15041995'), '15/04/1995');
  });

  test('ignora lo que no son dígitos y corta a 8 dígitos', () {
    expect(type('15/04/1995'), '15/04/1995');
    expect(type('15-04-1995999'), '15/04/1995');
  });

  test('borrar hacia atrás no se atasca en la barra', () {
    // "30/1" → borrar el 1 deja "30/" → se normaliza a "30".
    expect(type('30/'), '30');
  });

  test('parse valida fechas reales', () {
    expect(parseDdMmYyyy('15/04/1995'), DateTime(1995, 4, 15));
    expect(parseDdMmYyyy('31/02/2000'), isNull);
    expect(parseDdMmYyyy('30/10/20'), isNull);
    expect(parseDdMmYyyy('3/10/2000'), isNull);
  });

  test('format con ceros a la izquierda', () {
    expect(formatDdMmYyyy(DateTime(2000, 3, 7)), '07/03/2000');
  });
}
