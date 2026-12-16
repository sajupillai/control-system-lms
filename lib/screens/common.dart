import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../session.dart';

final dateTimeFmt = DateFormat('EEE d MMM yyyy, h:mm a');
final dateFmt = DateFormat('d MMM yyyy');

bool get isTeacher => Session.instance.current?.isTeacher ?? false;

List<Widget> appBarActions(BuildContext context) => const [AccountButton(), SizedBox(width: 8)];

Future<void> openUrl(BuildContext context, String url) async {
  final uri = Uri.tryParse(url.startsWith('http') ? url : 'https://$url');
  final ok = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((Object _) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
  }
}

Future<bool> confirm(BuildContext context, String title, String body, {String ok = 'Delete'}) async =>
    (await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
        ],
      ),
    )) ==
    true;

void snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Date + time picker. Returns null if cancelled.
Future<DateTime?> pickDateTime(BuildContext context, DateTime initial) async {
  final d = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime.now().subtract(const Duration(days: 365)),
    lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
  );
  if (d == null || !context.mounted) return null;
  final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  return DateTime(d.year, d.month, d.day, t?.hour ?? initial.hour, t?.minute ?? initial.minute);
}

class EmptyNote extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyNote(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 52, color: Colors.grey),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ]),
        ),
      );
}

/// Profile icon: who is logged in, edit details, people (teacher), log out.
class AccountButton extends StatelessWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context) {
    final u = Session.instance.current;
    return PopupMenuButton<String>(
      tooltip: 'Account',
      icon: CircleAvatar(
        radius: 15,
        child: Text((u?.name.isNotEmpty ?? false) ? u!.name[0].toUpperCase() : '?', style: const TextStyle(fontSize: 14)),
      ),
      onSelected: (v) async {
        switch (v) {
          case 'profile':
            await _editProfile(context);
          case 'people':
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const PeopleScreen()));
          case 'logout':
            if (await confirm(context, 'Log out?', 'You will need your email and password to log in again.',
                ok: 'Log out')) {
              await Session.instance.signOut();
            }
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(u?.name ?? ''),
            subtitle: Text([
              u?.email ?? '',
              u?.isTeacher == true ? 'Teacher' : 'Student${(u?.regNo.isNotEmpty ?? false) ? ' • ${u!.regNo}' : ''}',
            ].join('\n')),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'profile', child: ListTile(leading: Icon(Icons.edit), title: Text('Edit my details'))),
        if (u?.isTeacher ?? false)
          const PopupMenuItem(value: 'people', child: ListTile(leading: Icon(Icons.groups), title: Text('Students & teachers'))),
        const PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout), title: Text('Log out'))),
      ],
    );
  }

  Future<void> _editProfile(BuildContext context) async {
    final u = Session.instance.current;
    if (u == null) return;
    final name = TextEditingController(text: u.name);
    final reg = TextEditingController(text: u.regNo);
    final sec = TextEditingController(text: u.section);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('My details'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          if (!u.isTeacher) ...[
            TextField(
              controller: reg,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Register number'),
            ),
            TextField(
              controller: sec,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Section (optional)'),
            ),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      await Session.instance.updateMyProfile(name: name.text, regNo: reg.text, section: sec.text);
    }
  }
}

/// Teacher: everyone who has an account; make someone a teacher.
class PeopleScreen extends StatelessWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = Session.instance.current;
    return Scaffold(
      appBar: AppBar(title: const Text('Students & teachers')),
      body: StreamBuilder<List<AppUser>>(
        stream: Session.instance.allUsers(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          final students = list.where((u) => !u.isTeacher).length;
          return ListView(children: [
            ListTile(
              title: Text('$students students, ${list.length - students} teachers'),
              subtitle: const Text('Students join by installing the app and creating an account. '
                  'Switch on to make someone a teacher (they can then edit everything).'),
            ),
            for (final u in list)
              SwitchListTile(
                secondary: CircleAvatar(child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase())),
                title: Text(u.name.isEmpty ? u.email : u.name),
                subtitle: Text([if (u.regNo.isNotEmpty) u.regNo, if (u.section.isNotEmpty) 'Sec ${u.section}', u.email]
                    .join('  •  ')),
                value: u.isTeacher,
                onChanged: u.uid == me?.uid ? null : (v) => Session.instance.setRole(u.uid, v ? 'teacher' : 'student'),
              ),
          ]);
        },
      ),
    );
  }
}
