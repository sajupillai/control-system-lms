import 'package:flutter/material.dart';

import '../db.dart';
import '../session.dart';
import 'common.dart';
import 'export.dart';

/// Everything needed for results, loaded once.
class ResultsData {
  final List<AppUser> students;
  final List<Quiz> quizzes;
  final Map<String, List<AnswerKey>> keys; // teacher only
  final List<Attempt> attempts;
  final List<Assignment> assignments;
  final List<Submission> submissions;
  final List<ClassSession> sessions;
  final List<Presence> presence;
  ResultsData(this.students, this.quizzes, this.keys, this.attempts, this.assignments, this.submissions, this.sessions,
      this.presence);
}

/// One student's numbers.
class StudentResult {
  final AppUser student;
  final int attended, classes;
  final int quizGot, quizMax;
  final int assignGot, assignMax;
  final Map<String, List<int>> co; // CO -> [got, max]
  final Map<String, int?> quizScores; // quizId -> score (null = not attempted)
  final Map<String, int?> assignMarks; // assignmentId -> marks
  StudentResult(this.student, this.attended, this.classes, this.quizGot, this.quizMax, this.assignGot, this.assignMax,
      this.co, this.quizScores, this.assignMarks);

  double get attendancePct => classes == 0 ? 0 : attended * 100 / classes;
  double get quizPct => quizMax == 0 ? 0 : quizGot * 100 / quizMax;
  double get assignPct => assignMax == 0 ? 0 : assignGot * 100 / assignMax;
  double get internalPct {
    final max = quizMax + assignMax;
    return max == 0 ? 0 : (quizGot + assignGot) * 100 / max;
  }
}

List<StudentResult> computeResults(ResultsData d, {required bool teacher}) {
  // Teachers count every quiz (scored with the answer key); students only released ones.
  final quizzes = teacher ? d.quizzes.where((q) => q.published).toList() : d.quizzes.where((q) => q.released).toList();
  final pastAssign = d.assignments;
  final out = <StudentResult>[];
  for (final s in d.students) {
    final attended = d.presence.where((p) => p.uid == s.uid).map((p) => p.sessionId).toSet().length;
    var qg = 0, qm = 0, ag = 0, am = 0;
    final co = <String, List<int>>{};
    final qs = <String, int?>{};
    final as = <String, int?>{};
    for (final q in quizzes) {
      Attempt? at;
      for (final a in d.attempts) {
        if (a.quizId == q.id && a.uid == s.uid) at = a;
      }
      qm += q.maxScore;
      int? score;
      Map<String, List<int>> coS = const {};
      if (at != null) {
        if (teacher && d.keys[q.id] != null) {
          final r = scoreAttempt(q, d.keys[q.id]!, at.answers);
          score = r.$1;
          coS = r.$2;
        } else {
          score = at.score;
          coS = at.coScore;
        }
      }
      qs[q.id!] = score;
      qg += score ?? 0;
      // CO max counts even if not attempted
      for (final qu in q.questions) {
        if (qu.co.isEmpty) continue;
        co.putIfAbsent(qu.co, () => [0, 0])[1] += qu.marks;
      }
      coS.forEach((k, v) => co.putIfAbsent(k, () => [0, 0])[0] += v[0]);
    }
    for (final a in pastAssign) {
      Submission? sub;
      for (final x in d.submissions) {
        if (x.assignmentId == a.id && x.uid == s.uid) sub = x;
      }
      final marked = sub?.marks;
      // count an assignment once it is due or marked
      if (DateTime.now().isAfter(a.due) || marked != null) {
        am += a.maxMarks;
        ag += marked ?? 0;
        if (a.co.isNotEmpty) {
          final c = co.putIfAbsent(a.co, () => [0, 0]);
          c[0] += marked ?? 0;
          c[1] += a.maxMarks;
        }
      }
      as[a.id!] = marked;
    }
    out.add(StudentResult(s, attended, d.sessions.length, qg, qm, ag, am, co, qs, as));
  }
  return out;
}

/// CO attainment: share of students scoring ≥ target % in each CO, and the level.
class CoAttainment {
  final String co;
  final int achieved, assessed;
  const CoAttainment(this.co, this.achieved, this.assessed);
  double get pct => assessed == 0 ? 0 : achieved * 100 / assessed;
  int get level => pct >= 70 ? 3 : (pct >= 60 ? 2 : (pct >= 50 ? 1 : 0));
}

List<CoAttainment> coAttainment(List<StudentResult> rs, {double targetPct = 60}) => [
      for (final co in kCOs)
        () {
          var achieved = 0, assessed = 0;
          for (final r in rs) {
            final v = r.co[co];
            if (v == null || v[1] == 0) continue;
            assessed++;
            if (v[0] * 100 / v[1] >= targetPct) achieved++;
          }
          return CoAttainment(co, achieved, assessed);
        }(),
    ];

class ResultsTab extends StatefulWidget {
  const ResultsTab({super.key});
  @override
  State<ResultsTab> createState() => ResultsTabState();
}

class ResultsTabState extends State<ResultsTab> {
  Future<ResultsData>? _future;

  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() => setState(() => _future = _load());

  Future<ResultsData> _load() async {
    final db = LmsDb.instance;
    final me = Session.instance.current!;
    final teacher = me.isTeacher;
    final quizzes = await db.quizzesStream().first;
    final keys = <String, List<AnswerKey>>{};
    if (teacher) {
      for (final q in quizzes) {
        keys[q.id!] = await db.quizKey(q.id!);
      }
    }
    return ResultsData(
      teacher ? await Session.instance.students() : [me],
      quizzes,
      keys,
      teacher ? await db.allAttempts() : await db.myAttempts(me.uid),
      await db.assignmentsStream().first,
      teacher ? await db.allSubmissions() : await db.mySubmissions(me.uid),
      await db.allSessions(),
      teacher ? await db.allPresence() : await db.myPresence(me.uid),
    );
  }

  @override
  Widget build(BuildContext context) {
    final teacher = isTeacher;
    return Scaffold(
      appBar: AppBar(
        title: Text(teacher ? 'Results' : 'My results'),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh)), ...appBarActions(context)],
      ),
      body: FutureBuilder<ResultsData>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: TextButton(onPressed: reload, child: Text('Could not load. Tap to retry.\n${snap.error}')));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data!;
          final rs = computeResults(d, teacher: teacher);
          return teacher ? _teacherView(context, d, rs) : _studentView(context, d, rs.isEmpty ? null : rs.first);
        },
      ),
    );
  }

  Color _c(double p) => p >= 75 ? Colors.green : (p >= 50 ? Colors.orange : Colors.red);

  Widget _teacherView(BuildContext context, ResultsData d, List<StudentResult> rs) {
    if (rs.isEmpty) return const EmptyNote(Icons.groups, 'No students yet.\nStudents appear here after they create an account in the app.');
    final co = coAttainment(rs);
    final avgAtt = rs.map((r) => r.attendancePct).reduce((a, b) => a + b) / rs.length;
    final avgInt = rs.map((r) => r.internalPct).reduce((a, b) => a + b) / rs.length;
    final low = rs.where((r) => r.attendancePct < 75 && r.classes >= 3).length;
    return RefreshIndicator(
      onRefresh: () async => reload(),
      child: ListView(padding: const EdgeInsets.all(12), children: [
        Row(children: [
          _Stat('Students', '${rs.length}', Colors.indigo),
          _Stat('Avg attendance', '${avgAtt.toStringAsFixed(0)}%', _c(avgAtt)),
          _Stat('Avg internal', '${avgInt.toStringAsFixed(0)}%', _c(avgInt)),
          _Stat('Below 75% att.', '$low', Colors.red),
        ]),
        Card(
          margin: const EdgeInsets.only(top: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('CO attainment', style: Theme.of(context).textTheme.titleMedium),
              const Text('Students scoring ≥ 60% in that CO. Level 3: ≥ 70% of students, 2: ≥ 60%, 1: ≥ 50%.',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 8),
              Table(
                columnWidths: const {0: FlexColumnWidth(1), 1: FlexColumnWidth(2), 2: FlexColumnWidth(1.4), 3: FlexColumnWidth(1)},
                children: [
                  const TableRow(children: [
                    Text('CO', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('Achieved / assessed', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('Attainment', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('Level', style: TextStyle(fontWeight: FontWeight.bold)),
                  ]),
                  for (final c in co)
                    TableRow(children: [
                      Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(c.co)),
                      Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(c.assessed == 0 ? 'not assessed' : '${c.achieved} / ${c.assessed}')),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(c.assessed == 0 ? '—' : '${c.pct.toStringAsFixed(0)}%', style: TextStyle(color: _c(c.pct))),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(c.assessed == 0 ? '—' : '${c.level}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ]),
                ],
              ),
            ]),
          ),
        ),
        Row(children: [
          Expanded(child: Text('Students', style: Theme.of(context).textTheme.titleMedium)),
          TextButton.icon(onPressed: () => _export(d, rs, co), icon: const Icon(Icons.share), label: const Text('Export CSV')),
        ]),
        for (final r in rs)
          Card(
            child: ListTile(
              leading: CircleAvatar(child: Text(r.student.name.isEmpty ? '?' : r.student.name[0].toUpperCase())),
              title: Text(r.student.name),
              subtitle: Text('${r.student.regNo}\nAtt ${r.attended}/${r.classes} • Quiz ${r.quizGot}/${r.quizMax} • Assign ${r.assignGot}/${r.assignMax}'),
              isThreeLine: true,
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${r.internalPct.toStringAsFixed(0)}%', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _c(r.internalPct))),
                Text('att ${r.attendancePct.toStringAsFixed(0)}%', style: TextStyle(fontSize: 12, color: _c(r.attendancePct))),
              ]),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(r.student.name)), body: _studentView(context, d, r))),
              ),
            ),
          ),
      ]),
    );
  }

  Future<void> _export(ResultsData d, List<StudentResult> rs, List<CoAttainment> co) {
    final quizzes = d.quizzes.where((q) => q.published).toList();
    return shareCsv('Control_Systems_Results.csv', [
      [
        'Register No',
        'Name',
        'Classes attended',
        'Classes held',
        'Attendance %',
        for (final q in quizzes) '${q.title} (/${q.maxScore})',
        for (final a in d.assignments) '${a.title} (/${a.maxMarks})',
        'Internal %',
        for (final c in kCOs) '$c %',
      ],
      for (final r in rs)
        [
          r.student.regNo,
          r.student.name,
          r.attended,
          r.classes,
          r.attendancePct.toStringAsFixed(1),
          for (final q in quizzes) r.quizScores[q.id] ?? 'AB',
          for (final a in d.assignments) r.assignMarks[a.id] ?? '',
          r.internalPct.toStringAsFixed(1),
          for (final c in kCOs) r.co[c] == null || r.co[c]![1] == 0 ? '' : (r.co[c]![0] * 100 / r.co[c]![1]).toStringAsFixed(1),
        ],
      [],
      ['CO attainment (target 60%)'],
      ['CO', 'Achieved', 'Assessed', 'Attainment %', 'Level'],
      for (final c in co) [c.co, c.achieved, c.assessed, c.pct.toStringAsFixed(1), c.level],
    ]);
  }

  Widget _studentView(BuildContext context, ResultsData d, StudentResult? r) {
    if (r == null) return const EmptyNote(Icons.leaderboard_outlined, 'No results yet.');
    final teacher = isTeacher;
    final quizzes = teacher ? d.quizzes.where((q) => q.published).toList() : d.quizzes.where((q) => q.released).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      Row(children: [
        _Stat('Attendance', '${r.attendancePct.toStringAsFixed(0)}%', _c(r.attendancePct)),
        _Stat('Quizzes', '${r.quizGot}/${r.quizMax}', _c(r.quizPct)),
        _Stat('Assignments', '${r.assignGot}/${r.assignMax}', _c(r.assignPct)),
      ]),
      const SizedBox(height: 8),
      Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ListTile(title: Text('By course outcome')),
          for (final c in kCOs)
            if (r.co[c] != null && r.co[c]![1] > 0)
              ListTile(
                dense: true,
                title: Text(c),
                subtitle: LinearProgressIndicator(value: r.co[c]![0] / r.co[c]![1], color: _c(r.co[c]![0] * 100 / r.co[c]![1])),
                trailing: Text('${(r.co[c]![0] * 100 / r.co[c]![1]).toStringAsFixed(0)}%'),
              ),
        ]),
      ),
      Card(
        child: Column(children: [
          const ListTile(title: Text('Quizzes')),
          if (quizzes.isEmpty) const ListTile(dense: true, title: Text('No results released yet.')),
          for (final q in quizzes)
            ListTile(dense: true, title: Text(q.title), trailing: Text(r.quizScores[q.id] == null ? 'Absent' : '${r.quizScores[q.id]}/${q.maxScore}')),
        ]),
      ),
      Card(
        child: Column(children: [
          const ListTile(title: Text('Assignments')),
          for (final a in d.assignments)
            ListTile(
              dense: true,
              title: Text(a.title),
              subtitle: Text('Due ${dateFmt.format(a.due)}'),
              trailing: Text(r.assignMarks[a.id] == null ? (DateTime.now().isAfter(a.due) ? 'Not marked / missing' : '—') : '${r.assignMarks[a.id]}/${a.maxMarks}'),
            ),
        ]),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Stat(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          color: color.withValues(alpha: 0.1),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(children: [
              Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
            ]),
          ),
        ),
      );
}
