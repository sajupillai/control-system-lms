import 'package:flutter/material.dart';

import '../db.dart';
import '../files.dart';
import '../session.dart';
import 'common.dart';

/// Announcements + units with notes, uploaded files, PDFs, videos and links.
class CourseTab extends StatelessWidget {
  const CourseTab({super.key});

  @override
  Widget build(BuildContext context) {
    final db = LmsDb.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Control Systems'), actions: appBarActions(context)),
      floatingActionButton: isTeacher
          ? FloatingActionButton.extended(
              onPressed: () => _addMenu(context),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            )
          : null,
      body: StreamBuilder<List<Unit>>(
        stream: db.unitsStream(),
        builder: (context, us) => StreamBuilder<List<CourseMaterial>>(
          stream: db.materialsStream(),
          builder: (context, ms) {
            if (us.hasError) return Center(child: Text('Could not load the course.\n${us.error}'));
            if (!us.hasData || !ms.hasData) return const Center(child: CircularProgressIndicator());
            final units = us.data!;
            final mats = ms.data!;
            return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
              const _Announcements(),
              if (units.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(children: [
                    Text(isTeacher ? 'No units yet.' : 'Course content will appear here.', textAlign: TextAlign.center),
                    if (isTeacher) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => db.addDefaultUnits(),
                        icon: const Icon(Icons.auto_awesome),
                        label: const Text('Add the 5 standard Control Systems units'),
                      ),
                      const SizedBox(height: 6),
                      const Text('You can rename, add or remove units afterwards.', style: TextStyle(color: Colors.grey)),
                    ],
                  ]),
                ),
              for (final u in units) _UnitCard(unit: u, materials: mats.where((m) => m.unitId == u.id).toList()),
            ]);
          },
        ),
      ),
    );
  }

  void _addMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.campaign),
            title: const Text('Announcement'),
            onTap: () {
              Navigator.pop(ctx);
              _announce(context);
            },
          ),
          ListTile(
            leading: const Icon(Icons.library_add),
            title: const Text('Unit'),
            onTap: () {
              Navigator.pop(ctx);
              editUnit(context, null);
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _announce(BuildContext context) async {
    final title = TextEditingController();
    final body = TextEditingController();
    final file = FileEdit(null);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('New announcement'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
              TextField(controller: body, minLines: 2, maxLines: 6, decoration: const InputDecoration(labelText: 'Message')),
              const SizedBox(height: 12),
              AttachField(
                file: file.current,
                scope: 'course',
                label: 'Attach file (circular, timetable…)',
                onChanged: (f) => set(() => file.set(f)),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Post')),
          ],
        ),
      ),
    );
    if (ok == true && title.text.trim().isNotEmpty) {
      await LmsDb.instance
          .addAnnouncement(title.text.trim(), body.text.trim(), Session.instance.current?.name ?? '', file: file.current);
      file.saved();
    } else {
      file.cancelled();
    }
  }
}

Future<void> editUnit(BuildContext context, Unit? u) async {
  final title = TextEditingController(text: u?.title ?? '');
  final order = TextEditingController(text: '${u?.order ?? ''}');
  var co = u?.co ?? '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(u == null ? 'New unit' : 'Edit unit'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: order, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Unit number')),
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
          DropdownButtonFormField<String>(
            initialValue: co,
            decoration: const InputDecoration(labelText: 'Course outcome'),
            items: [
              const DropdownMenuItem(value: '', child: Text('—')),
              for (final c in kCOs) DropdownMenuItem(value: c, child: Text(c)),
            ],
            onChanged: (v) => set(() => co = v ?? ''),
          ),
        ]),
        actions: [
          if (u != null)
            TextButton(
              onPressed: () async {
                if (await confirm(ctx, 'Delete unit?', 'The unit and all its materials will be removed.')) {
                  await LmsDb.instance.deleteUnit(u.id!);
                  if (ctx.mounted) Navigator.pop(ctx, false);
                }
              },
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (ok == true && title.text.trim().isNotEmpty) {
    await LmsDb.instance.saveUnit(Unit(id: u?.id, order: int.tryParse(order.text) ?? 0, title: title.text.trim(), co: co));
  }
}

class _Announcements extends StatelessWidget {
  const _Announcements();

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Announcement>>(
        stream: LmsDb.instance.announcementsStream(),
        builder: (context, snap) {
          final list = snap.data ?? const <Announcement>[];
          if (list.isEmpty) return const SizedBox.shrink();
          return Card(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const ListTile(leading: Icon(Icons.campaign), title: Text('Announcements')),
              for (final a in list.take(5)) ...[
                ListTile(
                  dense: true,
                  title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text([if (a.body.isNotEmpty) a.body, dateTimeFmt.format(a.created)].join('\n')),
                  trailing: isTeacher
                      ? IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            if (await confirm(context, 'Delete announcement?', a.title)) {
                              await LmsDb.instance.deleteAnnouncement(a);
                            }
                          },
                        )
                      : null,
                ),
                if (a.file != null) Padding(padding: const EdgeInsets.only(left: 16, right: 16), child: FileTile(a.file!)),
              ],
            ]),
          );
        },
      );
}

class _UnitCard extends StatelessWidget {
  final Unit unit;
  final List<CourseMaterial> materials;
  const _UnitCard({required this.unit, required this.materials});

  static IconData iconFor(MaterialKind k) => switch (k) {
        MaterialKind.note => Icons.article_outlined,
        MaterialKind.pdf => Icons.picture_as_pdf_outlined,
        MaterialKind.video => Icons.play_circle_outline,
        MaterialKind.link => Icons.link,
        MaterialKind.file => Icons.attach_file,
      };

  Future<void> _uploadMany(BuildContext context) async {
    final files = await pickAndUpload(context, scope: 'course', multiple: true);
    for (final f in files) {
      final dot = f.name.lastIndexOf('.');
      await LmsDb.instance.saveMaterial(CourseMaterial(
        unitId: unit.id!,
        title: dot > 0 ? f.name.substring(0, dot) : f.name,
        kind: MaterialKind.file,
        file: f,
      ));
    }
    if (files.isNotEmpty && context.mounted) {
      snack(context, files.length == 1 ? 'File added to Unit ${unit.order}.' : '${files.length} files added to Unit ${unit.order}.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: ExpansionTile(
        leading: CircleAvatar(child: Text('${unit.order}')),
        title: Text(unit.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([if (unit.co.isNotEmpty) unit.co, '${materials.length} items'].join('  •  ')),
        children: [
          if (materials.isEmpty) const ListTile(dense: true, title: Text('Nothing here yet.')),
          for (final m in materials)
            ListTile(
              leading: Icon(m.file != null ? iconForFile(m.file!.name) : iconFor(m.kind)),
              title: Text(m.title),
              subtitle: m.kind == MaterialKind.note
                  ? Text(m.body, maxLines: 2, overflow: TextOverflow.ellipsis)
                  : m.file != null
                      ? Text('${m.file!.extension} • ${m.file!.sizeText}', style: const TextStyle(fontSize: 11))
                      : Text(m.kind.name.toUpperCase(), style: const TextStyle(fontSize: 11)),
              trailing: isTeacher
                  ? IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => editMaterial(context, unit, m))
                  : null,
              onTap: () {
                if (m.kind == MaterialKind.note) {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => _NoteScreen(m)));
                } else if (m.file != null) {
                  openFile(context, m.file!);
                } else {
                  openUrl(context, m.url);
                }
              },
            ),
          if (isTeacher)
            OverflowBar(alignment: MainAxisAlignment.end, children: [
              TextButton.icon(onPressed: () => editUnit(context, unit), icon: const Icon(Icons.edit), label: const Text('Unit')),
              OutlinedButton.icon(
                onPressed: () => _uploadMany(context),
                icon: const Icon(Icons.upload_file),
                label: const Text('Upload files'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => editMaterial(context, unit, null),
                icon: const Icon(Icons.add),
                label: const Text('Add material'),
              ),
              const SizedBox(width: 8),
            ]),
        ],
      ),
    );
  }
}

class _NoteScreen extends StatelessWidget {
  final CourseMaterial m;
  const _NoteScreen(this.m);
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(m.title)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          SelectableText(m.body, style: const TextStyle(fontSize: 16, height: 1.5)),
          if (m.file != null) ...[const SizedBox(height: 16), FileTile(m.file!, dense: false)],
          if (m.url.isNotEmpty) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(onPressed: () => openUrl(context, m.url), icon: const Icon(Icons.open_in_new), label: const Text('Open link')),
          ],
        ]),
      );
}

Future<void> editMaterial(BuildContext context, Unit unit, CourseMaterial? m) async {
  final title = TextEditingController(text: m?.title ?? '');
  final url = TextEditingController(text: m?.url ?? '');
  final body = TextEditingController(text: m?.body ?? '');
  final order = TextEditingController(text: '${m?.order ?? 0}');
  var kind = m?.kind ?? MaterialKind.file;
  final file = FileEdit(m?.file);
  var deleted = false;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(m == null ? 'Add to Unit ${unit.order}' : 'Edit material'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<MaterialKind>(
              segments: const [
                ButtonSegment(value: MaterialKind.file, label: Text('File')),
                ButtonSegment(value: MaterialKind.pdf, label: Text('PDF link')),
                ButtonSegment(value: MaterialKind.video, label: Text('Video')),
                ButtonSegment(value: MaterialKind.note, label: Text('Note')),
                ButtonSegment(value: MaterialKind.link, label: Text('Link')),
              ],
              selected: {kind},
              showSelectedIcon: false,
              onSelectionChanged: (v) => set(() => kind = v.first),
              ),
            ),
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
            if (kind == MaterialKind.file || kind == MaterialKind.note || file.current != null) ...[
              const SizedBox(height: 12),
              AttachField(
                file: file.current,
                scope: 'course',
                label: kind == MaterialKind.file ? 'Choose file from device' : 'Attach file (optional)',
                onChanged: (f) => set(() {
                  file.set(f);
                  if (f != null && title.text.trim().isEmpty) {
                    final dot = f.name.lastIndexOf('.');
                    title.text = dot > 0 ? f.name.substring(0, dot) : f.name;
                  }
                }),
              ),
            ],
            if ((kind != MaterialKind.note && kind != MaterialKind.file) || url.text.isNotEmpty)
              TextField(
                controller: url,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: switch (kind) {
                    MaterialKind.pdf => 'Google Drive / PDF link',
                    MaterialKind.video => 'YouTube / video link',
                    _ => 'Link',
                  },
                  helperText: kind == MaterialKind.pdf ? 'Upload the PDF to Google Drive, share as "Anyone with the link", paste here' : null,
                  helperMaxLines: 3,
                ),
              ),
            if (kind == MaterialKind.note)
              TextField(controller: body, minLines: 5, maxLines: 14, decoration: const InputDecoration(labelText: 'Note text')),
            TextField(controller: order, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Order (optional)')),
          ]),
        ),
        actions: [
          if (m != null)
            TextButton(
              onPressed: () async {
                if (await confirm(ctx, 'Delete?', m.title)) {
                  file.cancelled();
                  deleted = true;
                  await LmsDb.instance.deleteMaterial(m);
                  if (ctx.mounted) Navigator.pop(ctx, false);
                }
              },
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (kind == MaterialKind.file && file.current == null) {
                snack(ctx, 'Choose a file first.');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (deleted) return;
  if (ok != true || title.text.trim().isEmpty) {
    file.cancelled();
    return;
  }
  {
    await LmsDb.instance.saveMaterial(CourseMaterial(
      id: m?.id,
      unitId: unit.id!,
      order: int.tryParse(order.text) ?? 0,
      title: title.text.trim(),
      kind: kind,
      url: url.text.trim(),
      body: body.text.trim(),
      file: file.current,
    ));
    file.saved();
  }
}
