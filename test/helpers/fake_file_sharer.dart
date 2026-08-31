import 'dart:io';

import 'package:app_macros/features/settings/data/export_service.dart';

/// Fake de [FileSharer]: registra los paths compartidos y puede fallar.
class FakeFileSharer implements FileSharer {
  /// Últimos paths pasados a [shareFiles].
  List<String> lastSharedPaths = [];

  /// Subject del último `shareFiles`.
  String? lastSubject;

  /// Si true, `shareFiles` lanza [ExportException].
  bool failShare = false;

  /// Conteo de invocaciones de [shareFiles].
  int shareCount = 0;

  @override
  Future<void> shareFiles(List<String> paths, {String? subject}) async {
    shareCount++;
    lastSharedPaths = List.of(paths);
    lastSubject = subject;
    if (failShare) {
      throw ExportException('No se pudieron compartir los datos');
    }
  }
}

/// Crea (o devuelve) un directorio temporal limpio para pruebas de exportación.
Directory fakeExportTempDir() {
  return Directory.systemTemp.createTempSync('export_test');
}
