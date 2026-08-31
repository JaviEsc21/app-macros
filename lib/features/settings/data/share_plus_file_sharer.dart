import 'package:share_plus/share_plus.dart';

import 'export_service.dart';

/// Implementación real de [FileSharer] usando `share_plus`.
class SharePlusFileSharer implements FileSharer {
  const SharePlusFileSharer();

  @override
  Future<void> shareFiles(List<String> paths, {String? subject}) {
    return SharePlus.instance.share(
      ShareParams(
        files: paths.map((p) => XFile(p)).toList(),
        subject: subject,
      ),
    );
  }
}
