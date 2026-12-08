import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Formatea una fecha como `dd/mm/aaaa`.
String formatDdMmYyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/'
    '${d.month.toString().padLeft(2, '0')}/'
    '${d.year.toString().padLeft(4, '0')}';

/// Interpreta `dd/mm/aaaa`. Devuelve `null` si el texto no es una fecha real
/// (p. ej. 31/02/2000).
DateTime? parseDdMmYyyy(String text) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(text.trim());
  if (m == null) return null;
  final day = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final year = int.parse(m.group(3)!);
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

/// Mientras se escribe, mete las barras: `15041995` → `15/04/1995`.
///
/// La barra se añade solo cuando ya hay un dígito después, así el borrado
/// hacia atrás nunca se queda "atascado" en una barra.
class DdMmYyyyInputFormatter extends TextInputFormatter {
  const DdMmYyyyInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 8) digits = digits.substring(0, 8);
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) buf.write('/');
      buf.write(digits[i]);
    }
    final text = buf.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Diálogo para la fecha de nacimiento: se escribe a mano en `dd/mm/aaaa`
/// (las barras se ponen solas) o se elige en el calendario.
Future<DateTime?> showBirthDateDialog(
  BuildContext context, {
  DateTime? initialDate,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (_) => _BirthDateDialog(initialDate: initialDate),
  );
}

class _BirthDateDialog extends StatefulWidget {
  const _BirthDateDialog({this.initialDate});

  final DateTime? initialDate;

  @override
  State<_BirthDateDialog> createState() => _BirthDateDialogState();
}

class _BirthDateDialogState extends State<_BirthDateDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialDate == null ? '' : formatDdMmYyyy(widget.initialDate!),
  );
  String? _error;

  DateTime get _firstDate => DateTime(1920);
  DateTime get _lastDate {
    final now = DateTime.now();
    return DateTime(now.year - 18, now.month, now.day);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final date = parseDdMmYyyy(_controller.text);
    if (date == null) {
      setState(() => _error = 'Fecha no válida (dd/mm/aaaa)');
      return;
    }
    if (date.isBefore(_firstDate) || date.isAfter(_lastDate)) {
      setState(() => _error = 'Debes tener al menos 18 años');
      return;
    }
    Navigator.of(context).pop(date);
  }

  Future<void> _openCalendar() async {
    final now = DateTime.now();
    final current = parseDdMmYyyy(_controller.text) ?? widget.initialDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null &&
              !current.isBefore(_firstDate) &&
              !current.isAfter(_lastDate)
          ? current
          : DateTime(now.year - 25, now.month, now.day),
      firstDate: _firstDate,
      lastDate: _lastDate,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      locale: const Locale('es', 'MX'),
    );
    if (picked != null && mounted) Navigator.of(context).pop(picked);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Fecha de nacimiento'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: const [DdMmYyyyInputFormatter()],
        decoration: InputDecoration(
          hintText: 'dd/mm/aaaa',
          errorText: _error,
          suffixIcon: IconButton(
            tooltip: 'Elegir en el calendario',
            icon: const Icon(Icons.calendar_month_rounded),
            onPressed: _openCalendar,
          ),
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Aceptar')),
      ],
    );
  }
}
