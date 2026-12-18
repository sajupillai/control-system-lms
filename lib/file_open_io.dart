import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Phone: saves the file in the app's cache and opens it in a suitable app
/// (PDF viewer, Office, Gallery…). If no app can open it, shows the share sheet.
Future<void> openBytes(Uint8List bytes, String name, String mime) async {
  final dir = await getTemporaryDirectory();
  final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final file = File('${dir.path}/$safe');
  await file.writeAsBytes(bytes, flush: true);
  final r = await OpenFilex.open(file.path, type: mime);
  if (r.type != ResultType.done) {
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: mime, name: safe)]));
  }
}
