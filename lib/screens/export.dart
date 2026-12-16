import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

String _esc(Object? v) {
  final s = (v ?? '').toString();
  return (s.contains(',') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;
}

String toCsv(List<List<Object?>> rows) => rows.map((r) => r.map(_esc).join(',')).join('\r\n');

/// Shares a CSV file (opens in Excel / Google Sheets). Works on phone and browser.
Future<void> shareCsv(String fileName, List<List<Object?>> rows) async {
  final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9 _.\-]'), '_');
  final bytes = Uint8List.fromList(utf8.encode('﻿${toCsv(rows)}'));
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'text/csv', name: safe)],
    fileNameOverrides: [safe],
  ));
}
