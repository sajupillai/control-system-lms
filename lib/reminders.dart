import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'db.dart';

/// Phone reminders for quizzes and assignments (scheduled on the phone, no
/// server needed). Not used in the browser version.
class Reminders {
  Reminders._();
  static final Reminders instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  List<Quiz> _quizzes = const [];
  List<Assignment> _assignments = const [];
  String _lastKey = '';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'deadlines',
      'Quiz and assignment reminders',
      channelDescription: 'Reminders for quizzes and assignment deadlines',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_rc')),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Reminders init failed: $e');
    }
  }

  Future<void> askPermission() async {
    if (kIsWeb) return;
    await init();
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  void syncQuizzes(List<Quiz> q) {
    _quizzes = q;
    _resync();
  }

  void syncAssignments(List<Assignment> a) {
    _assignments = a;
    _resync();
  }

  Future<void> _resync() async {
    await init();
    if (!_ready) return;
    final now = DateTime.now();
    final quizzes = _quizzes.where((q) => q.published && q.closes.isAfter(now)).take(20).toList();
    final tasks = _assignments.where((a) => a.due.isAfter(now)).take(20).toList();
    final key = [
      ...quizzes.map((q) => 'q${q.id}${q.opens.millisecondsSinceEpoch}${q.closes.millisecondsSinceEpoch}${q.title}'),
      ...tasks.map((a) => 'a${a.id}${a.due.millisecondsSinceEpoch}${a.title}'),
    ].join(';');
    if (key == _lastKey) return;
    _lastKey = key;
    final fmt = DateFormat('EEE d MMM, h:mm a');
    try {
      await _plugin.cancelAll();
      var id = 1;
      for (final q in quizzes) {
        if (q.opens.isAfter(now)) await _at(id, q.opens, 'Quiz open now: ${q.title}', 'Closes ${fmt.format(q.closes)}');
        id++;
        final h = q.closes.subtract(const Duration(hours: 1));
        if (h.isAfter(now)) await _at(id, h, 'Quiz closes in 1 hour', q.title);
        id++;
      }
      id = 500;
      for (final a in tasks) {
        final d1 = a.due.subtract(const Duration(days: 1));
        final h2 = a.due.subtract(const Duration(hours: 2));
        if (d1.isAfter(now)) await _at(id, d1, 'Assignment due tomorrow', '${a.title} • ${fmt.format(a.due)}');
        id++;
        if (h2.isAfter(now)) await _at(id, h2, 'Assignment due in 2 hours', a.title);
        id++;
      }
    } catch (e) {
      debugPrint('Scheduling reminders failed: $e');
    }
  }

  Future<void> _at(int id, DateTime when, String title, String body) => _plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime.from(when, tz.local),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
}
