import 'dart:async';

import 'package:flutter/material.dart';

import '../db.dart';
import '../files.dart';
import '../sample_questions.dart';
import '../session.dart';
import 'common.dart';
import 'export.dart';

/// Quizzes and assignments.
class TestsTab extends StatelessWidget {
  const TestsTab({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Tests'),
            actions: appBarActions(context),
            bottom: const TabBar(tabs: [Tab(text: 'Quizzes'), Tab(text: 'Assignments')]),
          ),
          body: const TabBarView(children: [_QuizList(), _AssignmentList()]),
        ),
      );
}

// ============================================================ quizzes

String quizStatus(Quiz q) {
  final n = DateTime.now();
  if (!q.published) return 'Draft';
  if (q.released) return 'Results released';
  if (n.isBefore(q.opens)) return 'Opens ${dateTimeFmt.format(q.opens)}';
  if (n.isBefore(q.closes)) return 'Open until ${dateTimeFmt.format(q.closes)}';
  return 'Closed';
}

class _QuizList extends StatelessWidget {
  const _QuizList();

  @override
  Widget build(BuildContext context) {
    final teacher = isTeacher;
    final uid = Session.instance.current?.uid ?? '';
    return Scaffold(
      floatingActionButton: teacher
          ? FloatingActionButton.extended(
              heroTag: 'quiz',
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QuizEditor())),
              icon: const Icon(Icons.add),
              label: const Text('New quiz'),
            )
          : null,
      body: StreamBuilder<List<Quiz>>(
        stream: LmsDb.instance.quizzesStream(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Could not load quizzes.\n${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return EmptyNote(Icons.quiz_outlined,
                teacher ? 'No quizzes yet.\nTap "New quiz". You can start from the sample question bank.' : 'No quizzes yet.');
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final q = list[i];
              final open = q.isOpenNow;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: open ? Colors.green.withValues(alpha: 0.2) : null,
                    child: Icon(open ? Icons.timer : Icons.quiz_outlined, color: open ? Colors.green : null),
                  ),
                  title: Text(q.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${q.questions.length} questions • ${q.maxScore} marks • ${q.durationMin} min\n${quizStatus(q)}'),
                  isThreeLine: true,
                  trailing: teacher
                      ? null
                      : StreamBuilder<Attempt?>(
                          stream: LmsDb.instance.myAttemptStream(q.id!, uid),
                          builder: (_, a) {
                            final at = a.data;
                            if (at == null) return open ? const Chip(label: Text('Start')) : const SizedBox.shrink();
                            if (at.score != null) return Chip(label: Text('${at.score}/${at.maxScore}'));
                            return Chip(label: Text(at.submitted != null ? 'Submitted' : 'In progress'));
                          },
                        ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => teacher ? QuizAdminScreen(quizId: q.id!) : QuizStudentScreen(quizId: q.id!)),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Teacher: create or edit a quiz.
class QuizEditor extends StatefulWidget {
  final Quiz? existing;
  final List<AnswerKey>? existingKey;
  const QuizEditor({super.key, this.existing, this.existingKey});
  @override
  State<QuizEditor> createState() => _QuizEditorState();
}

class _QuizEditorState extends State<QuizEditor> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _duration = TextEditingController(text: '${widget.existing?.durationMin ?? 20}');
  late DateTime _opens = widget.existing?.opens ?? DateTime.now().add(const Duration(hours: 1));
  late DateTime _closes = widget.existing?.closes ?? DateTime.now().add(const Duration(days: 1));
  late final List<Question> _qs = [...?widget.existing?.questions];
  late final List<AnswerKey> _keys = [...?widget.existingKey];
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _duration.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _qs.isEmpty) {
      snack(context, 'Add a title and at least one question.');
      return;
    }
    if (!_closes.isAfter(_opens)) {
      snack(context, 'Closing time must be after opening time.');
      return;
    }
    setState(() => _busy = true);
    while (_keys.length < _qs.length) {
      _keys.add(const AnswerKey());
    }
    await LmsDb.instance.saveQuiz(
      Quiz(
        id: widget.existing?.id,
        title: _title.text.trim(),
        opens: _opens,
        closes: _closes,
        durationMin: int.tryParse(_duration.text) ?? 20,
        published: widget.existing?.published ?? false,
        questions: _qs,
      ),
      _keys.sublist(0, _qs.length),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addSamples() async {
    final picked = <int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Sample question bank'),
          content: SizedBox(
            width: 500,
            height: 460,
            child: ListView(children: [
              for (final co in kCOs) ...[
                CheckboxListTile(
                  dense: true,
                  title: Text('All $co questions', style: const TextStyle(fontWeight: FontWeight.bold)),
                  value: [for (var i = 0; i < sampleQuestions.length; i++) if (sampleQuestions[i].$1.co == co) i]
                      .every(picked.contains),
                  onChanged: (v) => set(() {
                    for (var i = 0; i < sampleQuestions.length; i++) {
                      if (sampleQuestions[i].$1.co == co) v == true ? picked.add(i) : picked.remove(i);
                    }
                  }),
                ),
                for (var i = 0; i < sampleQuestions.length; i++)
                  if (sampleQuestions[i].$1.co == co)
                    CheckboxListTile(
                      dense: true,
                      title: Text(sampleQuestions[i].$1.q),
                      subtitle: Text(sampleQuestions[i].$1.type == 'num' ? 'Numerical' : 'MCQ'),
                      value: picked.contains(i),
                      onChanged: (v) => set(() => v == true ? picked.add(i) : picked.remove(i)),
                    ),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add selected')),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() {
        while (_keys.length < _qs.length) {
          _keys.add(const AnswerKey());
        }
        for (final i in picked.toList()..sort()) {
          _qs.add(sampleQuestions[i].$1);
          _keys.add(sampleQuestions[i].$2);
        }
      });
    }
  }

  Future<void> _editQuestion(int? index) async {
    final q = index == null ? null : _qs[index];
    final k = index == null || index >= _keys.length ? const AnswerKey() : _keys[index];
    final text = TextEditingController(text: q?.q ?? '');
    final opts = List.generate(4, (i) => TextEditingController(text: (q != null && i < q.options.length) ? q.options[i] : ''));
    final numAns = TextEditingController(text: k.numAnswer?.toString() ?? '');
    final tol = TextEditingController(text: k.tolerancePct.toString());
    final marks = TextEditingController(text: '${q?.marks ?? 1}');
    var type = q?.type ?? 'mcq';
    var correct = k.answer;
    var co = q?.co ?? '';
    final res = await showDialog<(Question, AnswerKey)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(index == null ? 'New question' : 'Edit question'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'mcq', label: Text('MCQ')), ButtonSegment(value: 'num', label: Text('Numerical'))],
                selected: {type},
                onSelectionChanged: (v) => set(() => type = v.first),
              ),
              TextField(controller: text, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Question')),
              if (type == 'mcq')
                for (var i = 0; i < 4; i++)
                  Row(children: [
                    Radio<int>(value: i, groupValue: correct, onChanged: (v) => set(() => correct = v ?? 0)),
                    Expanded(child: TextField(controller: opts[i], decoration: InputDecoration(labelText: 'Option ${String.fromCharCode(65 + i)}'))),
                  ])
              else ...[
                TextField(
                  controller: numAns,
                  keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                  decoration: const InputDecoration(labelText: 'Correct answer (number)'),
                ),
                TextField(
                  controller: tol,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Allowed error (%)'),
                ),
              ],
              if (type == 'mcq') const Text('Select the circle next to the correct option.', style: TextStyle(fontSize: 12, color: Colors.grey)),
              Row(children: [
                Expanded(child: TextField(controller: marks, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Marks'))),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: co,
                    decoration: const InputDecoration(labelText: 'CO'),
                    items: [const DropdownMenuItem(value: '', child: Text('—')), for (final c in kCOs) DropdownMenuItem(value: c, child: Text(c))],
                    onChanged: (v) => set(() => co = v ?? ''),
                  ),
                ),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (text.text.trim().isEmpty) return;
                if (type == 'num' && double.tryParse(numAns.text.trim()) == null) return;
                final options = [for (final o in opts) o.text.trim()].where((o) => o.isNotEmpty).toList();
                if (type == 'mcq' && (options.length < 2 || correct >= options.length)) return;
                Navigator.pop(
                  ctx,
                  (
                    Question(q: text.text.trim(), type: type, options: type == 'mcq' ? options : const [], marks: int.tryParse(marks.text) ?? 1, co: co),
                    AnswerKey(answer: correct, numAnswer: double.tryParse(numAns.text.trim()), tolerancePct: double.tryParse(tol.text) ?? 2),
                  ),
                );
              },
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
    if (res == null) return;
    setState(() {
      while (_keys.length < _qs.length) {
        _keys.add(const AnswerKey());
      }
      if (index == null) {
        _qs.add(res.$1);
        _keys.add(res.$2);
      } else {
        _qs[index] = res.$1;
        _keys[index] = res.$2;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = _qs.fold<int>(0, (s, q) => s + q.marks);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New quiz' : 'Edit quiz'),
        actions: [TextButton(onPressed: _busy ? null : _save, child: const Text('Save'))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _title, decoration: const InputDecoration(labelText: 'Quiz title')),
        TextField(controller: _duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Time allowed (minutes)')),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.lock_open),
          title: const Text('Opens'),
          subtitle: Text(dateTimeFmt.format(_opens)),
          onTap: () async {
            final d = await pickDateTime(context, _opens);
            if (d != null) setState(() => _opens = d);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.lock),
          title: const Text('Closes'),
          subtitle: Text(dateTimeFmt.format(_closes)),
          onTap: () async {
            final d = await pickDateTime(context, _closes);
            if (d != null) setState(() => _closes = d);
          },
        ),
        const Divider(),
        Row(children: [
          Expanded(child: Text('Questions (${_qs.length}) • $total marks', style: Theme.of(context).textTheme.titleMedium)),
        ]),
        Wrap(spacing: 8, children: [
          FilledButton.tonalIcon(onPressed: () => _editQuestion(null), icon: const Icon(Icons.add), label: const Text('Question')),
          OutlinedButton.icon(onPressed: _addSamples, icon: const Icon(Icons.library_books), label: const Text('From sample bank')),
        ]),
        const SizedBox(height: 8),
        for (var i = 0; i < _qs.length; i++)
          Card(
            child: ListTile(
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text(_qs[i].q),
              subtitle: Text([
                _qs[i].type == 'num'
                    ? 'Numerical • answer ${i < _keys.length ? _keys[i].numAnswer : '?'}'
                    : 'MCQ • answer ${i < _keys.length && _keys[i].answer < _qs[i].options.length ? _qs[i].options[_keys[i].answer] : '?'}',
                '${_qs[i].marks} mark${_qs[i].marks == 1 ? '' : 's'}',
                if (_qs[i].co.isNotEmpty) _qs[i].co,
              ].join('  •  ')),
              onTap: () => _editQuestion(i),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() {
                  _qs.removeAt(i);
                  if (i < _keys.length) _keys.removeAt(i);
                }),
              ),
            ),
          ),
        const SizedBox(height: 60),
      ]),
    );
  }
}

/// Teacher view of one quiz: publish, edit, live results, release.
class QuizAdminScreen extends StatelessWidget {
  final String quizId;
  const QuizAdminScreen({super.key, required this.quizId});

  @override
  Widget build(BuildContext context) => StreamBuilder<Quiz?>(
        stream: LmsDb.instance.quizStream(quizId),
        builder: (context, snap) {
          final q = snap.data;
          if (q == null) {
            return Scaffold(
              appBar: AppBar(),
              body: Center(child: snap.connectionState == ConnectionState.waiting ? const CircularProgressIndicator() : const Text('Quiz deleted.')),
            );
          }
          return FutureBuilder<List<AnswerKey>>(
            future: LmsDb.instance.quizKey(quizId),
            builder: (context, ks) {
              final key = ks.data ?? const <AnswerKey>[];
              return Scaffold(
                appBar: AppBar(title: Text(q.title), actions: [
                  IconButton(
                    icon: const Icon(Icons.edit),
                    tooltip: 'Edit',
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QuizEditor(existing: q, existingKey: key))),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete',
                    onPressed: () async {
                      if (await confirm(context, 'Delete quiz?', 'The quiz and all attempts will be removed.')) {
                        if (context.mounted) Navigator.pop(context);
                        await LmsDb.instance.deleteQuiz(quizId);
                      }
                    },
                  ),
                ]),
                body: StreamBuilder<List<Attempt>>(
                  stream: LmsDb.instance.attemptsStream(quizId),
                  builder: (context, as) {
                    final atts = as.data ?? const <Attempt>[];
                    final scored = [for (final a in atts) (a, scoreAttempt(q, key, a.answers).$1)];
                    final submitted = atts.where((a) => a.submitted != null).length;
                    final avg = scored.isEmpty ? 0.0 : scored.map((e) => e.$2).reduce((x, y) => x + y) / scored.length;
                    return ListView(padding: const EdgeInsets.all(12), children: [
                      Text(quizStatus(q), style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                      Text('${q.questions.length} questions • ${q.maxScore} marks • ${q.durationMin} min'),
                      Text('Opens ${dateTimeFmt.format(q.opens)}\nCloses ${dateTimeFmt.format(q.closes)}'),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Published (students can see it)'),
                        value: q.published,
                        onChanged: (v) => LmsDb.instance.setQuizPublished(quizId, v),
                      ),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        FilledButton.icon(
                          onPressed: atts.isEmpty
                              ? null
                              : () async {
                                  if (await confirm(context, 'Release results?',
                                      'Scores and correct answers will be shown to students. Do this after the quiz closes.',
                                      ok: 'Release')) {
                                    final n = await LmsDb.instance.releaseResults(q);
                                    if (context.mounted) snack(context, 'Results released for $n students.');
                                  }
                                },
                          icon: const Icon(Icons.campaign),
                          label: Text(q.released ? 'Re-release results' : 'Release results'),
                        ),
                        OutlinedButton.icon(
                          onPressed: scored.isEmpty
                              ? null
                              : () => shareCsv('Quiz_${q.title}.csv', [
                                    ['Register No', 'Name', 'Score', 'Out of', 'Submitted'],
                                    for (final e in scored)
                                      [e.$1.regNo, e.$1.name, e.$2, q.maxScore, e.$1.submitted == null ? 'No' : dateTimeFmt.format(e.$1.submitted!)],
                                  ]),
                          icon: const Icon(Icons.share),
                          label: const Text('Export CSV'),
                        ),
                      ]),
                      const Divider(),
                      Text('Attempts: ${atts.length}  •  Submitted: $submitted  •  Average: ${avg.toStringAsFixed(1)}/${q.maxScore}',
                          style: Theme.of(context).textTheme.titleSmall),
                      for (final e in scored)
                        ListTile(
                          dense: true,
                          leading: CircleAvatar(child: Text(e.$1.name.isEmpty ? '?' : e.$1.name[0])),
                          title: Text(e.$1.name),
                          subtitle: Text('${e.$1.regNo}  •  ${e.$1.submitted == null ? 'not submitted yet' : 'submitted ${dateTimeFmt.format(e.$1.submitted!)}'}'),
                          trailing: Text('${e.$2}/${q.maxScore}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                      const Divider(),
                      Text('Questions and answers', style: Theme.of(context).textTheme.titleSmall),
                      for (var i = 0; i < q.questions.length; i++)
                        ListTile(
                          dense: true,
                          title: Text('${i + 1}. ${q.questions[i].q}'),
                          subtitle: Text(_answerText(q.questions[i], i < key.length ? key[i] : null)),
                        ),
                    ]);
                  },
                ),
              );
            },
          );
        },
      );
}

String _answerText(Question q, AnswerKey? k) {
  if (k == null) return 'Answer: ?';
  if (q.type == 'num') return 'Answer: ${k.numAnswer} (±${k.tolerancePct}%)';
  return 'Answer: ${k.answer < q.options.length ? q.options[k.answer] : '?'}';
}

/// Student view of one quiz: start, answer with a timer, submit, see results.
class QuizStudentScreen extends StatefulWidget {
  final String quizId;
  const QuizStudentScreen({super.key, required this.quizId});
  @override
  State<QuizStudentScreen> createState() => _QuizStudentScreenState();
}

class _QuizStudentScreenState extends State<QuizStudentScreen> {
  List<String>? _answers;
  Timer? _tick;
  bool _submitting = false;
  final Map<int, TextEditingController> _numCtrls = {};

  @override
  void dispose() {
    _tick?.cancel();
    for (final c in _numCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  DateTime _deadline(Quiz q, Attempt a) {
    final byTimer = a.started.add(Duration(minutes: q.durationMin));
    return byTimer.isBefore(q.closes) ? byTimer : q.closes;
  }

  Future<void> _submit(Quiz q, String uid, {bool auto = false}) async {
    if (_submitting) return;
    if (!auto && !await confirm(context, 'Submit quiz?', 'You cannot change your answers after submitting.', ok: 'Submit')) return;
    setState(() => _submitting = true);
    try {
      await LmsDb.instance.saveAnswers(q.id!, uid, _answers ?? [], submit: true);
      if (mounted) snack(context, auto ? 'Time is up. Your answers were submitted.' : 'Submitted.');
    } catch (e) {
      if (mounted) snack(context, 'Could not submit: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = Session.instance.current!;
    return StreamBuilder<Quiz?>(
      stream: LmsDb.instance.quizStream(widget.quizId),
      builder: (context, qs) {
        final q = qs.data;
        if (q == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        }
        return StreamBuilder<Attempt?>(
          stream: LmsDb.instance.myAttemptStream(q.id!, u.uid),
          builder: (context, as) {
            if (as.connectionState == ConnectionState.waiting && !as.hasData) {
              return Scaffold(appBar: AppBar(title: Text(q.title)), body: const Center(child: CircularProgressIndicator()));
            }
            final a = as.data;
            // Not started
            if (a == null) {
              return Scaffold(
                appBar: AppBar(title: Text(q.title)),
                body: ListView(padding: const EdgeInsets.all(20), children: [
                  Text('${q.questions.length} questions • ${q.maxScore} marks', style: Theme.of(context).textTheme.titleMedium),
                  Text('Time allowed: ${q.durationMin} minutes'),
                  Text(quizStatus(q)),
                  const SizedBox(height: 20),
                  if (q.isOpenNow)
                    FilledButton.icon(
                      onPressed: () async {
                        if (await confirm(context, 'Start the quiz?',
                            'The timer starts now (${q.durationMin} min). You can attempt only once.',
                            ok: 'Start')) {
                          try {
                            await LmsDb.instance.startAttempt(q, u.uid, u.name, u.regNo);
                          } catch (e) {
                            if (context.mounted) snack(context, 'Could not start: $e');
                          }
                        }
                      },
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start quiz'),
                    )
                  else
                    const Text('This quiz is not open now.'),
                ]),
              );
            }
            // Submitted or time over
            final deadline = _deadline(q, a);
            final over = DateTime.now().isAfter(deadline);
            if (a.submitted != null || over) {
              if (a.submitted == null && over && !_submitting) {
                WidgetsBinding.instance.addPostFrameCallback((_) => _submit(q, u.uid, auto: true));
              }
              return _ResultView(q: q, a: a);
            }
            // Answering
            _answers ??= [...a.answers, for (var i = a.answers.length; i < q.questions.length; i++) ''];
            _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
              if (!mounted) return;
              if (DateTime.now().isAfter(_deadline(q, a))) {
                _tick?.cancel();
                _submit(q, u.uid, auto: true);
              }
              setState(() {});
            });
            final left = deadline.difference(DateTime.now());
            final mm = left.inMinutes.toString().padLeft(2, '0');
            final ss = (left.inSeconds % 60).toString().padLeft(2, '0');
            return Scaffold(
              appBar: AppBar(
                title: Text(q.title),
                actions: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Text('⏱ $mm:$ss',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: left.inMinutes < 2 ? Colors.red : null)),
                    ),
                  ),
                ],
              ),
              body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 100), children: [
                for (var i = 0; i < q.questions.length; i++)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${i + 1}. ${q.questions[i].q}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text('${q.questions[i].marks} mark${q.questions[i].marks == 1 ? '' : 's'}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                        if (q.questions[i].type == 'num')
                          TextField(
                            controller: _numCtrls.putIfAbsent(i, () => TextEditingController(text: _answers![i])),
                            keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                            decoration: const InputDecoration(labelText: 'Your answer (number)'),
                            onChanged: (v) {
                              _answers![i] = v.trim();
                              LmsDb.instance.saveAnswers(q.id!, u.uid, _answers!);
                            },
                          )
                        else
                          for (var o = 0; o < q.questions[i].options.length; o++)
                            RadioListTile<String>(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              value: '$o',
                              groupValue: _answers![i],
                              title: Text(q.questions[i].options[o]),
                              onChanged: (v) {
                                setState(() => _answers![i] = v ?? '');
                                LmsDb.instance.saveAnswers(q.id!, u.uid, _answers!);
                              },
                            ),
                      ]),
                    ),
                  ),
              ]),
              bottomNavigationBar: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: _submitting ? null : () => _submit(q, u.uid),
                    icon: const Icon(Icons.send),
                    label: Text('Submit (${_answers!.where((x) => x.isNotEmpty).length}/${q.questions.length} answered)'),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ResultView extends StatelessWidget {
  final Quiz q;
  final Attempt a;
  const _ResultView({required this.q, required this.a});

  @override
  Widget build(BuildContext context) {
    final key = q.revealedKey;
    return Scaffold(
      appBar: AppBar(title: Text(q.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!q.released || a.score == null) ...[
          const Icon(Icons.check_circle, color: Colors.green, size: 56),
          const SizedBox(height: 8),
          const Text('Submitted', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const Text('Your score will appear here when the teacher releases the results.', textAlign: TextAlign.center),
        ] else ...[
          Text('${a.score} / ${a.maxScore}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold)),
          const Text('Your score', textAlign: TextAlign.center),
          const Divider(),
          for (var i = 0; i < q.questions.length; i++)
            () {
              final qu = q.questions[i];
              final given = i < a.answers.length ? a.answers[i] : '';
              final k = key != null && i < key.length ? key[i] : null;
              final ok = k != null && k.accepts(qu, given);
              String show(String g) => qu.type == 'num' ? (g.isEmpty ? '—' : g) : (int.tryParse(g) != null && int.parse(g) < qu.options.length ? qu.options[int.parse(g)] : '—');
              return ListTile(
                leading: Icon(ok ? Icons.check_circle : Icons.cancel, color: ok ? Colors.green : Colors.red),
                title: Text('${i + 1}. ${qu.q}'),
                subtitle: Text('Your answer: ${show(given)}\n${_answerText(qu, k)}'),
                isThreeLine: true,
              );
            }(),
        ],
      ]),
    );
  }
}

// ============================================================ assignments

class _AssignmentList extends StatelessWidget {
  const _AssignmentList();

  @override
  Widget build(BuildContext context) {
    final teacher = isTeacher;
    final uid = Session.instance.current?.uid ?? '';
    return Scaffold(
      floatingActionButton: teacher
          ? FloatingActionButton.extended(
              heroTag: 'assign',
              onPressed: () => editAssignment(context, null),
              icon: const Icon(Icons.add),
              label: const Text('New assignment'),
            )
          : null,
      body: StreamBuilder<List<Assignment>>(
        stream: LmsDb.instance.assignmentsStream(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Could not load assignments.\n${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) return const EmptyNote(Icons.assignment_outlined, 'No assignments yet.');
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final a = list[i];
              final overdue = DateTime.now().isAfter(a.due);
              return Card(
                child: ListTile(
                  leading: CircleAvatar(child: Icon(overdue ? Icons.assignment_turned_in_outlined : Icons.assignment_outlined)),
                  title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Due ${dateTimeFmt.format(a.due)} • ${a.maxMarks} marks${a.co.isEmpty ? '' : ' • ${a.co}'}'),
                  trailing: teacher
                      ? null
                      : StreamBuilder<Submission?>(
                          stream: LmsDb.instance.mySubmissionStream(a.id!, uid),
                          builder: (_, s) {
                            final sub = s.data;
                            if (sub == null) return overdue ? const Chip(label: Text('Missing')) : const Chip(label: Text('To do'));
                            if (sub.marks != null) return Chip(label: Text('${sub.marks}/${a.maxMarks}'));
                            return const Chip(label: Text('Submitted'));
                          },
                        ),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AssignmentScreen(assignment: a))),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

Future<void> editAssignment(BuildContext context, Assignment? a) async {
  final res = await Navigator.push<Assignment>(
    context,
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => _AssignmentForm(existing: a)),
  );
  if (res != null) await LmsDb.instance.saveAssignment(res);
}

class _AssignmentForm extends StatefulWidget {
  final Assignment? existing;
  const _AssignmentForm({this.existing});
  @override
  State<_AssignmentForm> createState() => _AssignmentFormState();
}

class _AssignmentFormState extends State<_AssignmentForm> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _desc = TextEditingController(text: widget.existing?.description ?? '');
  late final _link = TextEditingController(text: widget.existing?.link ?? '');
  late final _marks = TextEditingController(text: '${widget.existing?.maxMarks ?? 10}');
  late DateTime _due = widget.existing?.due ?? DateTime.now().add(const Duration(days: 7));
  late String _co = widget.existing?.co ?? '';
  late final _file = FileEdit(widget.existing?.file);
  bool _saved = false;

  @override
  void dispose() {
    if (!_saved) _file.cancelled();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.existing == null ? 'New assignment' : 'Edit assignment'),
          actions: [
            TextButton(
              onPressed: () {
                if (_title.text.trim().isEmpty) return;
                _saved = true;
                _file.saved();
                Navigator.pop(
                  context,
                  Assignment(
                    id: widget.existing?.id,
                    title: _title.text.trim(),
                    description: _desc.text.trim(),
                    link: _link.text.trim(),
                    due: _due,
                    maxMarks: int.tryParse(_marks.text) ?? 10,
                    co: _co,
                    file: _file.current,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
          TextField(controller: _desc, minLines: 3, maxLines: 10, decoration: const InputDecoration(labelText: 'Instructions / questions')),
          const SizedBox(height: 12),
          AttachField(
            file: _file.current,
            scope: 'course',
            label: 'Attach question paper (PDF / Word / photo)',
            onChanged: (f) => setState(() => _file.set(f)),
          ),
          TextField(controller: _link, decoration: const InputDecoration(labelText: 'Or question paper link (optional)')),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: const Text('Due'),
            subtitle: Text(dateTimeFmt.format(_due)),
            onTap: () async {
              final d = await pickDateTime(context, _due);
              if (d != null) setState(() => _due = d);
            },
          ),
          Row(children: [
            Expanded(child: TextField(controller: _marks, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Maximum marks'))),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _co,
                decoration: const InputDecoration(labelText: 'CO'),
                items: [const DropdownMenuItem(value: '', child: Text('—')), for (final c in kCOs) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: (v) => setState(() => _co = v ?? ''),
              ),
            ),
          ]),
        ]),
      );
}

class AssignmentScreen extends StatelessWidget {
  final Assignment assignment;
  const AssignmentScreen({super.key, required this.assignment});

  @override
  Widget build(BuildContext context) {
    final a = assignment;
    final teacher = isTeacher;
    return Scaffold(
      appBar: AppBar(title: Text(a.title), actions: [
        if (teacher) ...[
          IconButton(icon: const Icon(Icons.edit), onPressed: () => editAssignment(context, a)),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirm(context, 'Delete assignment?', 'All submissions will be removed too.')) {
                if (context.mounted) Navigator.pop(context);
                await LmsDb.instance.deleteAssignment(a);
              }
            },
          ),
        ],
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Due ${dateTimeFmt.format(a.due)} • ${a.maxMarks} marks${a.co.isEmpty ? '' : ' • ${a.co}'}',
            style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        const SizedBox(height: 8),
        if (a.description.isNotEmpty) SelectableText(a.description),
        if (a.file != null) ...[
          const SizedBox(height: 8),
          Text('Question paper', style: Theme.of(context).textTheme.titleSmall),
          FileTile(a.file!),
        ],
        if (a.link.isNotEmpty)
          TextButton.icon(onPressed: () => openUrl(context, a.link), icon: const Icon(Icons.open_in_new), label: const Text('Open question paper')),
        const Divider(),
        if (teacher) _Submissions(a) else _MySubmission(a),
      ]),
    );
  }
}

class _MySubmission extends StatefulWidget {
  final Assignment a;
  const _MySubmission(this.a);
  @override
  State<_MySubmission> createState() => _MySubmissionState();
}

class _MySubmissionState extends State<_MySubmission> {
  final _link = TextEditingController();
  final _text = TextEditingController();
  bool _loaded = false;
  FileEdit _file = FileEdit(null);
  bool _busy = false;

  @override
  void dispose() {
    _file.cancelled();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final u = Session.instance.current!;
    return StreamBuilder<Submission?>(
      stream: LmsDb.instance.mySubmissionStream(widget.a.id!, u.uid),
      builder: (context, snap) {
        final s = snap.data;
        if (!_loaded && snap.connectionState != ConnectionState.waiting) {
          _loaded = true;
          _link.text = s?.link ?? '';
          _text.text = s?.text ?? '';
          _file = FileEdit(s?.file);
        }
        if (s?.marks != null) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Marks: ${s!.marks} / ${widget.a.maxMarks}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            if (s.feedback.isNotEmpty) Text('Feedback: ${s.feedback}'),
            const SizedBox(height: 8),
            Text('Submitted ${dateTimeFmt.format(s.submitted)}'),
            if (s.file != null) FileTile(s.file!),
            if (s.link.isNotEmpty) TextButton(onPressed: () => openUrl(context, s.link), child: const Text('My link')),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s == null ? 'Your submission' : 'Submitted ${dateTimeFmt.format(s.submitted)} (you can update it until it is marked)',
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          AttachField(
            file: _file.current,
            scope: 'submission',
            assignmentId: widget.a.id!,
            label: 'Upload your work (PDF / photo / Word)',
            onChanged: (f) => setState(() => _file.set(f)),
          ),
          TextField(
            controller: _link,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Or link to your work (Google Drive, optional)',
              helperText: 'Share as "Anyone with the link", paste here',
              helperMaxLines: 2,
            ),
          ),
          TextField(controller: _text, minLines: 2, maxLines: 8, decoration: const InputDecoration(labelText: 'Answer / comments (optional)')),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    if (_link.text.trim().isEmpty && _text.text.trim().isEmpty && _file.current == null) {
                      snack(context, 'Upload a file, paste a link or type your answer first.');
                      return;
                    }
                    setState(() => _busy = true);
                    try {
                      await LmsDb.instance.submitAssignment(
                          widget.a.id!, u.uid, u.name, u.regNo, _link.text.trim(), _text.text.trim(),
                          file: _file.current);
                      _file.saved();
                      _file = FileEdit(_file.current);
                      if (context.mounted) {
                        snack(context, DateTime.now().isAfter(widget.a.due) ? 'Submitted (late).' : 'Submitted.');
                      }
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            icon: const Icon(Icons.upload),
            label: Text(s == null ? 'Submit' : 'Update submission'),
          ),
        ]);
      },
    );
  }
}

class _Submissions extends StatelessWidget {
  final Assignment a;
  const _Submissions(this.a);

  Future<void> _mark(BuildContext context, Submission s) async {
    final marks = TextEditingController(text: s.marks?.toString() ?? '');
    final fb = TextEditingController(text: s.feedback);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.name} (${s.regNo})'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (s.file != null) FileTile(s.file!),
          if (s.link.isNotEmpty) TextButton.icon(onPressed: () => openUrl(ctx, s.link), icon: const Icon(Icons.open_in_new), label: const Text('Open work')),
          if (s.text.isNotEmpty) Text(s.text),
          TextField(controller: marks, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Marks (out of ${a.maxMarks})')),
          TextField(controller: fb, decoration: const InputDecoration(labelText: 'Feedback (optional)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    final m = int.tryParse(marks.text);
    if (ok == true && m != null) await LmsDb.instance.markSubmission(a.id!, s.uid, m.clamp(0, a.maxMarks).toInt(), fb.text.trim());
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Submission>>(
        stream: LmsDb.instance.submissionsStream(a.id!),
        builder: (context, snap) {
          final subs = snap.data ?? const <Submission>[];
          final marked = subs.where((s) => s.marks != null).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Submissions: ${subs.length} • Marked: $marked', style: Theme.of(context).textTheme.titleSmall)),
              IconButton(
                tooltip: 'Export CSV',
                icon: const Icon(Icons.share),
                onPressed: subs.isEmpty
                    ? null
                    : () => shareCsv('Assignment_${a.title}.csv', [
                          ['Register No', 'Name', 'Submitted', 'Late', 'Marks', 'Out of', 'File', 'Link', 'Feedback'],
                          for (final s in subs)
                            [s.regNo, s.name, dateTimeFmt.format(s.submitted), s.submitted.isAfter(a.due) ? 'Yes' : '', s.marks ?? '', a.maxMarks, s.file?.name ?? '', s.link, s.feedback],
                        ]),
              ),
            ]),
            for (final s in subs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text(s.name.isEmpty ? '?' : s.name[0])),
                title: Text(s.name),
                subtitle: Text(
                    '${s.regNo} • ${dateTimeFmt.format(s.submitted)}${s.submitted.isAfter(a.due) ? ' • LATE' : ''}${s.file != null ? ' • 📎 file' : ''}'),
                trailing: Text(s.marks == null ? 'Mark' : '${s.marks}/${a.maxMarks}', style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () => _mark(context, s),
              ),
          ]);
        },
      );
}
