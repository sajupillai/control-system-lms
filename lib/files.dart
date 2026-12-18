import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'file_open_io.dart' if (dart.library.js_interop) 'file_open_web.dart';
import 'session.dart';

/// File attachments kept in Firestore (works on the free Spark plan; no Cloud Storage needed).
///
/// A file is one `files/{id}` document (name, size, type, owner) plus its bytes split into
/// `files/{id}/chunks/{0..n-1}` documents of up to 700 KB each.
///   scope 'course'     : uploaded by a teacher, every signed-in user can open it
///   scope 'submission' : uploaded by a student, only that student and teachers can open it

const kMaxFileBytes = 10 * 1024 * 1024; // 10 MB
const _chunkBytes = 700 * 1024;

class FileRef {
  final String id;
  final String name;
  final int size;
  final String mime;
  final int chunks;
  const FileRef({required this.id, required this.name, required this.size, required this.mime, required this.chunks});

  Map<String, Object?> toMap() => {'id': id, 'name': name, 'size': size, 'mime': mime, 'chunks': chunks};

  static FileRef? fromMap(Object? v) {
    if (v is! Map) return null;
    final id = v['id'];
    if (id is! String || id.isEmpty) return null;
    return FileRef(
      id: id,
      name: (v['name'] as String?) ?? 'file',
      size: (v['size'] as num?)?.toInt() ?? 0,
      mime: (v['mime'] as String?) ?? 'application/octet-stream',
      chunks: (v['chunks'] as num?)?.toInt() ?? 1,
    );
  }

  String get sizeText => formatBytes(size);
  String get extension => name.contains('.') ? name.split('.').last.toUpperCase() : 'FILE';
}

String formatBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String mimeFor(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  return const {
        'pdf': 'application/pdf',
        'doc': 'application/msword',
        'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'ppt': 'application/vnd.ms-powerpoint',
        'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'xls': 'application/vnd.ms-excel',
        'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'csv': 'text/csv',
        'txt': 'text/plain',
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'gif': 'image/gif',
        'webp': 'image/webp',
        'heic': 'image/heic',
        'mp3': 'audio/mpeg',
        'mp4': 'video/mp4',
        'zip': 'application/zip',
        'py': 'text/x-python',
        'm': 'text/plain',
        'slx': 'application/octet-stream',
      }[ext] ??
      'application/octet-stream';
}

IconData iconForFile(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  if (ext == 'pdf') return Icons.picture_as_pdf_outlined;
  if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'].contains(ext)) return Icons.image_outlined;
  if (['ppt', 'pptx'].contains(ext)) return Icons.slideshow_outlined;
  if (['xls', 'xlsx', 'csv'].contains(ext)) return Icons.table_chart_outlined;
  if (['doc', 'docx', 'txt'].contains(ext)) return Icons.description_outlined;
  if (['mp4', 'mp3'].contains(ext)) return Icons.play_circle_outline;
  return Icons.insert_drive_file_outlined;
}

class FileStore {
  FileStore._();
  static final instance = FileStore._();

  CollectionReference<Map<String, dynamic>> get _files => FirebaseFirestore.instance.collection('files');

  Future<FileRef> upload(
    Uint8List bytes,
    String name, {
    required String scope,
    String assignmentId = '',
    void Function(double)? onProgress,
  }) async {
    if (bytes.length > kMaxFileBytes) {
      throw Exception('$name is ${formatBytes(bytes.length)}. The limit is ${formatBytes(kMaxFileBytes)}.');
    }
    final uid = Session.instance.current?.uid ?? '';
    final doc = _files.doc();
    final n = bytes.isEmpty ? 1 : (bytes.length / _chunkBytes).ceil();
    final mime = mimeFor(name);
    await doc.set({
      'name': name,
      'size': bytes.length,
      'mime': mime,
      'chunks': n,
      'ownerUid': uid,
      'scope': scope,
      'assignmentId': assignmentId,
      'ready': false,
      'createdMs': DateTime.now().millisecondsSinceEpoch,
    }).timeout(const Duration(seconds: 30));
    try {
      for (var i = 0; i < n; i++) {
        final end = ((i + 1) * _chunkBytes).clamp(0, bytes.length);
        await doc
            .collection('chunks')
            .doc('$i')
            .set({'d': Blob(Uint8List.sublistView(bytes, i * _chunkBytes, end))})
            .timeout(const Duration(seconds: 90));
        onProgress?.call((i + 1) / n);
      }
      await doc.update({'ready': true}).timeout(const Duration(seconds: 30));
    } catch (e) {
      unawaited(delete(doc.id, n));
      rethrow;
    }
    return FileRef(id: doc.id, name: name, size: bytes.length, mime: mime, chunks: n);
  }

  Future<Uint8List> download(FileRef f, {void Function(double)? onProgress}) async {
    final out = BytesBuilder(copy: false);
    final chunks = _files.doc(f.id).collection('chunks');
    for (var i = 0; i < f.chunks; i++) {
      final d = await chunks.doc('$i').get();
      final b = d.data()?['d'];
      if (b is! Blob) throw Exception('Part ${i + 1} of ${f.name} is missing. Ask the teacher to upload it again.');
      out.add(b.bytes);
      onProgress?.call((i + 1) / f.chunks);
    }
    return out.takeBytes();
  }

  /// Best effort: removes the chunks, then the file record.
  Future<void> delete(String id, [int chunks = 16]) async {
    try {
      final ref = _files.doc(id);
      for (var i = 0; i < chunks; i++) {
        await ref.collection('chunks').doc('$i').delete().timeout(const Duration(seconds: 10));
      }
      await ref.delete().timeout(const Duration(seconds: 10));
    } catch (_) {
      // offline or already gone
    }
  }

  Future<void> deleteRef(FileRef? f) async {
    if (f != null) await delete(f.id, f.chunks);
  }
}

// ---------------- UI helpers ----------------

/// Shows a small dialog with a progress bar while [job] runs.
Future<T?> _withProgress<T>(BuildContext context, String title, Future<T> Function(ValueNotifier<double>) job) async {
  final progress = ValueNotifier<double>(0);
  final nav = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 16)),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: v == 0 ? null : v),
            const SizedBox(height: 8),
            Text('${(v * 100).round()}%'),
          ]),
        ),
      ),
    ),
  ));
  try {
    return await job(progress);
  } finally {
    nav.pop();
  }
}

void _err(BuildContext context, Object e) {
  if (!context.mounted) return;
  final msg = e.toString().replaceFirst('Exception: ', '');
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 6)));
}

/// Lets the user choose files, uploads them and returns their references (empty if cancelled).
Future<List<FileRef>> pickAndUpload(
  BuildContext context, {
  required String scope,
  String assignmentId = '',
  bool multiple = false,
  FileType type = FileType.any,
}) async {
  final List<PlatformFile> picked;
  try {
    picked = multiple
        ? await FilePicker.pickFiles(type: type)
        : [if (await FilePicker.pickFile(type: type) case final f?) f];
  } catch (e) {
    if (context.mounted) _err(context, 'Could not open the file chooser: $e');
    return const [];
  }
  if (picked.isEmpty || !context.mounted) return const [];
  final ok = <(String, Uint8List)>[];
  final tooBig = <String>[];
  for (final f in picked) {
    try {
      final bytes = await f.readAsBytes();
      if (bytes.length > kMaxFileBytes) {
        tooBig.add('${f.name} (${formatBytes(bytes.length)})');
      } else {
        ok.add((f.name, bytes));
      }
    } catch (e) {
      tooBig.add('${f.name} (could not be read)');
    }
  }
  if (!context.mounted) return const [];
  if (tooBig.isNotEmpty) {
    _err(context,
        '${tooBig.join(', ')}: not uploaded. Files must be under ${formatBytes(kMaxFileBytes)}. Compress (e.g. ilovepdf.com) or split, then try again.');
  }
  if (ok.isEmpty) return const [];
  final done = <FileRef>[];
  try {
    await _withProgress<void>(context, ok.length == 1 ? 'Uploading ${ok.first.$1}' : 'Uploading ${ok.length} files', (p) async {
      for (var k = 0; k < ok.length; k++) {
        done.add(await FileStore.instance.upload(
          ok[k].$2,
          ok[k].$1,
          scope: scope,
          assignmentId: assignmentId,
          onProgress: (v) => p.value = (k + v) / ok.length,
        ));
      }
    });
  } catch (e) {
    if (context.mounted) _err(context, 'Upload failed: $e');
  }
  return done;
}

/// Downloads a file and opens it (phone: in a PDF/Office/photo app; browser: download).
Future<void> openFile(BuildContext context, FileRef f) async {
  try {
    final bytes = await _withProgress<Uint8List>(context, 'Opening ${f.name}', (p) => FileStore.instance.download(f, onProgress: (v) => p.value = v));
    if (bytes != null) await openBytes(bytes, f.name, f.mime);
  } catch (e) {
    if (context.mounted) _err(context, 'Could not open ${f.name}: $e');
  }
}

/// Tracks the attachment of a form so that replaced files are deleted on save
/// and newly uploaded files are deleted on cancel.
class FileEdit {
  final FileRef? original;
  FileRef? current;
  final _uploaded = <FileRef>[];
  FileEdit(this.original) : current = original;

  void set(FileRef? f) {
    if (f != null) _uploaded.add(f);
    current = f;
  }

  /// Call after the parent document was saved.
  void saved() {
    for (final f in _uploaded) {
      if (f.id != current?.id) FileStore.instance.deleteRef(f);
    }
    if (original != null && original!.id != current?.id) FileStore.instance.deleteRef(original);
  }

  /// Call when the form is closed without saving.
  void cancelled() {
    for (final f in _uploaded) {
      FileStore.instance.deleteRef(f);
    }
  }
}

/// A tappable row for an attached file.
class FileTile extends StatelessWidget {
  final FileRef file;
  final VoidCallback? onRemove;
  final bool dense;
  const FileTile(this.file, {super.key, this.onRemove, this.dense = true});

  @override
  Widget build(BuildContext context) => ListTile(
        dense: dense,
        contentPadding: EdgeInsets.zero,
        leading: Icon(iconForFile(file.name)),
        title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text('${file.extension} • ${file.sizeText} • tap to open'),
        onTap: () => openFile(context, file),
        trailing: onRemove == null ? null : IconButton(tooltip: 'Remove', icon: const Icon(Icons.close), onPressed: onRemove),
      );
}

/// "Attach file" button + the attached file, for forms.
/// Calls [onChanged] with the new file (or null when removed). Use [FileEdit] to delete
/// the right file when the form is saved or cancelled.
class AttachField extends StatelessWidget {
  final FileRef? file;
  final String scope;
  final String assignmentId;
  final String label;
  final ValueChanged<FileRef?> onChanged;
  const AttachField({
    super.key,
    required this.file,
    required this.scope,
    required this.onChanged,
    this.assignmentId = '',
    this.label = 'Attach file',
  });

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (file != null) FileTile(file!, onRemove: () => onChanged(null)),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.attach_file),
            label: Text(file == null ? label : 'Replace file'),
            onPressed: () async {
              final got = await pickAndUpload(context, scope: scope, assignmentId: assignmentId);
              if (got.isNotEmpty) onChanged(got.first);
            },
          ),
        ),
        Text('PDF, Word, PowerPoint, Excel, photos… up to ${formatBytes(kMaxFileBytes)}',
            style: const TextStyle(fontSize: 11, color: Colors.grey)),
      ]);
}
