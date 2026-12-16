import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr/qr.dart';

import '../db.dart';
import '../session.dart';
import 'common.dart';
import 'export.dart';

/// Teacher: start a class, show a QR code that changes every 10 seconds.
/// Students: scan it with their own phone to mark themselves present.
class AttendanceTab extends StatelessWidget {
  const AttendanceTab({super.key});

  @override
  Widget build(BuildContext context) => isTeacher ? const _TeacherAttendance() : const _StudentAttendance();
}

class _TeacherAttendance extends StatelessWidget {
  const _TeacherAttendance();

  Future<void> _start(BuildContext context) async {
    final topic = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Start class attendance'),
        content: TextField(controller: topic, decoration: const InputDecoration(labelText: 'Topic (optional)', hintText: 'e.g. Routh–Hurwitz criterion')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start')),
        ],
      ),
    );
    if (ok != true) return;
    final id = await LmsDb.instance.startSession(topic.text.trim());
    if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => SessionScreen(sessionId: id)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Attendance'), actions: appBarActions(context)),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _start(context),
          icon: const Icon(Icons.qr_code_2),
          label: const Text('Start class'),
        ),
        body: StreamBuilder<List<ClassSession>>(
          stream: LmsDb.instance.sessionsStream(),
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Could not load.\n${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final list = snap.data!;
            if (list.isEmpty) {
              return const EmptyNote(Icons.qr_code_2,
                  'No classes yet.\nTap "Start class": a QR code appears on your screen and students scan it with the app.');
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final s = list[i];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: s.open ? Colors.green.withValues(alpha: 0.2) : null,
                      child: Icon(s.open ? Icons.radio_button_checked : Icons.event_available, color: s.open ? Colors.green : null),
                    ),
                    title: Text(s.topic.isEmpty ? 'Class' : s.topic),
                    subtitle: Text('${dateTimeFmt.format(s.start)}${s.open ? '  •  OPEN' : ''}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SessionScreen(sessionId: s.id!))),
                  ),
                );
              },
            );
          },
        ),
      );
}

/// Teacher: one class. While open, shows the rotating QR code.
class SessionScreen extends StatefulWidget {
  final String sessionId;
  const SessionScreen({super.key, required this.sessionId});
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  Timer? _timer;
  String _token = '';
  bool _open = false;
  bool _showList = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_open && _token.isNotEmpty) LmsDb.instance.rotateToken(widget.sessionId, _token).catchError((Object _) {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<ClassSession?>(
        stream: LmsDb.instance.sessionStream(widget.sessionId),
        builder: (context, ss) {
          final s = ss.data;
          if (s == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
          _token = s.token;
          _open = s.open;
          return StreamBuilder<List<Presence>>(
            stream: LmsDb.instance.presenceStream(widget.sessionId),
            builder: (context, ps) {
              final present = ps.data ?? const <Presence>[];
              return Scaffold(
                appBar: AppBar(
                  title: Text(s.topic.isEmpty ? 'Class' : s.topic),
                  actions: [
                    IconButton(
                      tooltip: 'Delete class',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirm(context, 'Delete this class?', 'Its attendance records will be removed.')) {
                          if (context.mounted) Navigator.pop(context);
                          await LmsDb.instance.deleteSession(widget.sessionId);
                        }
                      },
                    ),
                  ],
                ),
                body: ListView(padding: const EdgeInsets.all(16), children: [
                  Text(dateTimeFmt.format(s.start), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  if (s.open && s.token.isNotEmpty) ...[
                    Center(
                      child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(width: 280, height: 280, child: CustomPaint(painter: _QrPainter(classQrText(s.id!, s.token)))),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text('Students: open the app → Attendance → Scan class QR.\nThe code changes every 10 seconds, so a photo shared on WhatsApp will not work.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.red),
                      onPressed: () => LmsDb.instance.setSessionOpen(widget.sessionId, false),
                      icon: const Icon(Icons.stop),
                      label: const Text('Close attendance'),
                    ),
                  ] else
                    OutlinedButton.icon(
                      onPressed: () => LmsDb.instance.setSessionOpen(widget.sessionId, true).then(
                          (_) => LmsDb.instance.rotateToken(widget.sessionId, '')),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Re-open attendance'),
                    ),
                  const SizedBox(height: 16),
                  Center(
                    child: Text('${present.length} present',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.green)),
                  ),
                  SwitchListTile(
                    title: const Text('Show class list (mark manually)'),
                    value: _showList,
                    onChanged: (v) => setState(() => _showList = v),
                  ),
                  if (_showList) _ClassList(sessionId: widget.sessionId, present: present, start: s.start),
                  if (!_showList)
                    for (final p in present.reversed.take(12))
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.check_circle, color: Colors.green),
                        title: Text(p.name),
                        subtitle: Text('${p.regNo} • ${TimeOfDay.fromDateTime(p.time).format(context)} • ${p.method}'),
                      ),
                ]),
              );
            },
          );
        },
      );
}

class _ClassList extends StatelessWidget {
  final String sessionId;
  final List<Presence> present;
  final DateTime start;
  const _ClassList({required this.sessionId, required this.present, required this.start});

  @override
  Widget build(BuildContext context) => FutureBuilder<List<AppUser>>(
        future: Session.instance.students(),
        builder: (context, snap) {
          final students = snap.data ?? const <AppUser>[];
          final here = {for (final p in present) p.uid};
          return Column(children: [
            Row(children: [
              Expanded(child: Text('${here.length} of ${students.length} present')),
              TextButton.icon(
                onPressed: students.isEmpty
                    ? null
                    : () => shareCsv('Attendance_${dateFmt.format(start)}.csv', [
                          ['Register No', 'Name', 'Status'],
                          for (final s in students) [s.regNo, s.name, here.contains(s.uid) ? 'Present' : 'Absent'],
                        ]),
                icon: const Icon(Icons.share),
                label: const Text('Export'),
              ),
            ]),
            for (final s in students)
              CheckboxListTile(
                dense: true,
                value: here.contains(s.uid),
                title: Text(s.name),
                subtitle: Text(s.regNo),
                onChanged: (v) => LmsDb.instance.markManual(sessionId, s.uid, s.name, s.regNo, v == true),
              ),
          ]);
        },
      );
}

class _QrPainter extends CustomPainter {
  final String text;
  _QrPainter(this.text);

  @override
  void paint(Canvas canvas, Size size) {
    final code = QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.M);
    final img = QrImage(code);
    final n = img.moduleCount;
    final cell = size.width / n;
    final paint = Paint()..color = Colors.black;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (img.isDark(y, x)) canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell + 0.5, cell + 0.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter old) => old.text != text;
}

// ---------------------------------------------------------------- student

class _StudentAttendance extends StatefulWidget {
  const _StudentAttendance();
  @override
  State<_StudentAttendance> createState() => _StudentAttendanceState();
}

class _StudentAttendanceState extends State<_StudentAttendance> {
  late Future<(List<ClassSession>, List<Presence>)> _data = _load();

  Future<(List<ClassSession>, List<Presence>)> _load() async {
    final uid = Session.instance.current!.uid;
    return (await LmsDb.instance.allSessions(), await LmsDb.instance.myPresence(uid));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Attendance'), actions: appBarActions(context)),
        body: RefreshIndicator(
          onRefresh: () async => setState(() => _data = _load()),
          child: FutureBuilder<(List<ClassSession>, List<Presence>)>(
            future: _data,
            builder: (context, snap) {
              final sessions = snap.data?.$1 ?? const <ClassSession>[];
              final mine = {for (final p in snap.data?.$2 ?? const <Presence>[]) p.sessionId: p};
              sessions.sort((a, b) => b.start.compareTo(a.start));
              final pct = sessions.isEmpty ? 0.0 : mine.length * 100 / sessions.length;
              final color = pct >= 75 ? Colors.green : (pct >= 50 ? Colors.orange : Colors.red);
              return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                  onPressed: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ScanClassScreen()));
                    setState(() => _data = _load());
                  },
                  icon: const Icon(Icons.qr_code_scanner, size: 28),
                  label: const Text('Scan class QR', style: TextStyle(fontSize: 18)),
                ),
                const SizedBox(height: 20),
                if (snap.hasData) ...[
                  Center(child: Text('${pct.toStringAsFixed(0)}%', style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: color))),
                  Center(child: Text('${mine.length} of ${sessions.length} classes attended')),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: pct / 100, color: color, minHeight: 8),
                  if (pct < 75 && sessions.length >= 3)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Below 75%: please attend regularly.', style: TextStyle(color: Colors.red)),
                    ),
                  const Divider(height: 32),
                  for (final s in sessions)
                    ListTile(
                      dense: true,
                      leading: Icon(mine.containsKey(s.id) ? Icons.check_circle : Icons.cancel,
                          color: mine.containsKey(s.id) ? Colors.green : Colors.red),
                      title: Text(s.topic.isEmpty ? 'Class' : s.topic),
                      subtitle: Text(dateTimeFmt.format(s.start)),
                      trailing: Text(mine.containsKey(s.id) ? 'Present' : (s.open ? 'Open now' : 'Absent')),
                    ),
                ] else if (snap.hasError)
                  Text('Could not load: ${snap.error}')
                else
                  const Center(child: CircularProgressIndicator()),
              ]);
            },
          ),
        ),
      );
}

class ScanClassScreen extends StatefulWidget {
  const ScanClassScreen({super.key});
  @override
  State<ScanClassScreen> createState() => _ScanClassScreenState();
}

class _ScanClassScreenState extends State<ScanClassScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _busy = false;
  String? _message;
  bool _ok = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture cap) async {
    if (_busy || _ok) return;
    final raw = cap.barcodes.isEmpty ? null : cap.barcodes.first.rawValue;
    if (raw == null) return;
    final parsed = parseClassQr(raw);
    if (parsed == null) {
      setState(() => _message = 'That is not a class attendance QR code.');
      return;
    }
    setState(() => _busy = true);
    final u = Session.instance.current!;
    try {
      await LmsDb.instance.markPresent(parsed.$1, parsed.$2, u.uid, u.name, u.regNo).timeout(const Duration(seconds: 15));
      setState(() {
        _ok = true;
        _message = 'You are marked present. ✔';
      });
      await _controller.stop();
    } on FirebaseException catch (e) {
      setState(() => _message = e.code == 'permission-denied'
          ? 'Not accepted: the code has changed or attendance is closed. Scan the code on the screen again.'
          : 'Could not mark: ${e.message}');
    } on TimeoutException {
      setState(() => _message = 'No internet connection. Connect and scan again.');
    } catch (e) {
      setState(() => _message = 'Could not mark: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Scan class QR')),
        body: Column(children: [
          Expanded(
            child: _ok
                ? const Center(child: Icon(Icons.check_circle, color: Colors.green, size: 120))
                : MobileScanner(controller: _controller, onDetect: _onDetect),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            color: _ok ? Colors.green.withValues(alpha: 0.12) : null,
            child: Column(children: [
              if (_busy) const LinearProgressIndicator(),
              Text(_message ?? 'Point the camera at the QR code on the teacher\'s screen.',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
              if (_ok) ...[
                const SizedBox(height: 12),
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
              ],
            ]),
          ),
        ]),
      );
}
