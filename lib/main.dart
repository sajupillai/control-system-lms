import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'db.dart';
import 'reminders.dart';
import 'screens/attendance_tab.dart';
import 'screens/course_tab.dart';
import 'screens/login_screen.dart';
import 'screens/results_tab.dart';
import 'screens/simulators.dart';
import 'screens/tests_tab.dart';
import 'session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? problem;
  final options = await loadFirebaseOptions();
  if (options == null) {
    problem = 'google-services.json was not found inside this app.';
  } else {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: options);
    } catch (e) {
      problem = 'Firebase could not start: $e';
    }
  }
  runApp(LmsApp(problem: problem));
}

class LmsApp extends StatelessWidget {
  final String? problem;
  const LmsApp({super.key, this.problem});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Control Systems',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xFF00897B), useMaterial3: true),
        home: problem == null ? const AuthGate() : FirebaseSetupNeededScreen(problem: problem!),
      );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: Session.instance.authChanges(),
        builder: (context, auth) {
          if (auth.connectionState == ConnectionState.waiting) return const _Loading();
          final user = auth.data;
          if (user == null) {
            Session.instance.current = null;
            return const LoginScreen();
          }
          return StreamBuilder<AppUser?>(
            key: ValueKey(user.uid),
            stream: Session.instance.profileStream(user.uid),
            builder: (context, prof) {
              if (prof.hasError) return _ErrorScreen('Could not load your profile.\n${prof.error}');
              if (!prof.hasData && prof.connectionState == ConnectionState.waiting) return const _Loading();
              final p = prof.data;
              if (p == null) return const ProfileSetupScreen();
              Session.instance.current = p;
              return HomeScreen(key: ValueKey('${p.uid}-${p.role}'), user: p);
            },
          );
        },
      );
}

class HomeScreen extends StatefulWidget {
  final AppUser user;
  const HomeScreen({super.key, required this.user});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  final _resultsKey = GlobalKey<ResultsTabState>();
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    // Deadline reminders on this phone: quizzes and assignments.
    Reminders.instance.askPermission();
    _subs.add(LmsDb.instance.quizzesStream().listen(Reminders.instance.syncQuizzes, onError: (Object _) {}));
    _subs.add(LmsDb.instance.assignmentsStream().listen(Reminders.instance.syncAssignments, onError: (Object _) {}));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final teacher = widget.user.isTeacher;
    final tabs = <(Widget, NavigationDestination)>[
      (const CourseTab(), const NavigationDestination(icon: Icon(Icons.menu_book), label: 'Course')),
      (const TestsTab(), const NavigationDestination(icon: Icon(Icons.quiz_outlined), label: 'Tests')),
      (const SimulatorsTab(), const NavigationDestination(icon: Icon(Icons.show_chart), label: 'Simulate')),
      (const AttendanceTab(), const NavigationDestination(icon: Icon(Icons.qr_code_2), label: 'Attendance')),
      (
        ResultsTab(key: _resultsKey),
        NavigationDestination(icon: const Icon(Icons.leaderboard_outlined), label: teacher ? 'Results' : 'My results'),
      ),
    ];
    final index = _index.clamp(0, tabs.length - 1).toInt();
    return Scaffold(
      body: IndexedStack(index: index, children: [for (final t in tabs) t.$1]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          setState(() => _index = i);
          if (tabs[i].$1 is ResultsTab) _resultsKey.currentState?.reload();
        },
        destinations: [for (final t in tabs) t.$2],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _ErrorScreen extends StatelessWidget {
  final String text;
  const _ErrorScreen(this.text);
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(text, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => Session.instance.signOut(), child: const Text('Log out')),
            ]),
          ),
        ),
      );
}
