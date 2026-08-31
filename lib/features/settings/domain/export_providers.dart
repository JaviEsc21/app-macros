import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../diary/domain/burn_providers.dart';
import '../../diary/domain/diary_providers.dart';
import '../../weight/domain/weight_providers.dart';
import '../data/export_service.dart';
import '../data/share_plus_file_sharer.dart';

/// Compartidor de archivos (por defecto `share_plus`; se puede sobreescribir
/// en tests con un fake).
final fileSharerProvider = Provider<FileSharer>((ref) => const SharePlusFileSharer());

/// Servicio de exportación a CSV + compartir.
final exportServiceProvider = Provider<ExportDataService>((ref) {
  return ExportDataService(
    mealLogs: ref.watch(mealLogRepositoryProvider),
    weights: ref.watch(weightRepositoryProvider),
    burns: ref.watch(burnLogRepositoryProvider),
    sharer: ref.watch(fileSharerProvider),
    tempDir: getTemporaryDirectory,
  );
});
