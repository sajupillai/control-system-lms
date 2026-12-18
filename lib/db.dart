import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'files.dart';
import 'session.dart';

// Firestore collections:
//   users/{uid}            name, email, regNo, section, role
//   config/app             firstTeacher
//   announcements/{id}     title, body, createdMs, byName
//   units/{id}             order, title, co
//   materials/{id}         unitId, order, title, kind, url, body, createdMs
//   quizzes/{id}           title, unitId, opensMs, closesMs, durationMin, published, released,
//                          questions[{q, type, options, marks, co}]
//   quizKeys/{quizId}      answers[{answer, numAnswer, tolerancePct}]   (teacher only until released)
//   attempts/{quizId_uid}  quizId, uid, name, regNo, answers[], startedMs, submittedMs, score, maxScore, coScore
//   assignments/{id}       title, description, link, dueMs, maxMarks, co, createdMs
//   submissions/{aId_uid}  assignmentId, uid, name, regNo, link, text, submittedMs, marks, feedback
//   sessions/{id}          topic, startMs, open, token, tokenMs
//   presence/{sId_uid}     sessionId, uid, name, regNo, ms, token, method

int _int(Object? v, [int d = 0]) => (v as num?)?.toInt() ?? d;
double? _dbl(Object? v) => (v as num?)?.toDouble();
String _str(Object? v) => (v as String?) ?? '';

const kCOs = ['CO1', 'CO2', 'CO3', 'CO4', 'CO5'];

// ---------------- Course content ----------------

class Unit {
  final String? id;
  final int order;
  final String title;
  final String co;
  const Unit({this.id, required this.order, required this.title, this.co = ''});

  Map<String, Object?> toMap() => {'order': order, 'title': title, 'co': co};
  factory Unit.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Unit(id: d.id, order: _int(m['order']), title: _str(m['title']), co: _str(m['co']));
  }
}

enum MaterialKind { note, pdf, video, link, file }

class CourseMaterial {
  final String? id;
  final String unitId;
  final int order;
  final String title;
  final MaterialKind kind;
  final String url;
  final String body;
  final FileRef? file;
  final int createdMs;
  const CourseMaterial({
    this.id,
    required this.unitId,
    this.order = 0,
    required this.title,
    this.kind = MaterialKind.note,
    this.url = '',
    this.body = '',
    this.file,
    this.createdMs = 0,
  });

  Map<String, Object?> toMap() => {
        'unitId': unitId,
        'order': order,
        'title': title,
        'kind': kind.name,
        'url': url,
        'body': body,
        'file': file?.toMap(),
      };
  factory CourseMaterial.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return CourseMaterial(
      id: d.id,
      unitId: _str(m['unitId']),
      order: _int(m['order']),
      title: _str(m['title']),
      kind: MaterialKind.values.firstWhere((k) => k.name == m['kind'], orElse: () => MaterialKind.note),
      url: _str(m['url']),
      body: _str(m['body']),
      file: FileRef.fromMap(m['file']),
      createdMs: _int(m['createdMs']),
    );
  }
}

class Announcement {
  final String? id;
  final String title;
  final String body;
  final DateTime created;
  final String byName;
  final FileRef? file;
  const Announcement({this.id, required this.title, this.body = '', required this.created, this.byName = '', this.file});

  factory Announcement.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Announcement(
      id: d.id,
      title: _str(m['title']),
      body: _str(m['body']),
      created: DateTime.fromMillisecondsSinceEpoch(_int(m['createdMs'])),
      byName: _str(m['byName']),
      file: FileRef.fromMap(m['file']),
    );
  }
}

// ---------------- Quizzes ----------------

class Question {
  final String q;
  final String type; // mcq | num
  final List<String> options;
  final int marks;
  final String co;
  const Question({required this.q, this.type = 'mcq', this.options = const [], this.marks = 1, this.co = ''});

  Map<String, Object?> toMap() => {'q': q, 'type': type, 'options': options, 'marks': marks, 'co': co};
  factory Question.fromMap(Map<String, dynamic> m) => Question(
        q: _str(m['q']),
        type: _str(m['type']).isEmpty ? 'mcq' : _str(m['type']),
        options: ((m['options'] as List?) ?? const []).map((e) => e.toString()).toList(),
        marks: _int(m['marks'], 1),
        co: _str(m['co']),
      );
}

/// The right answer to one question (kept separate so students cannot read it).
class AnswerKey {
  final int answer; // MCQ: index of the correct option
  final double? numAnswer; // numerical answer
  final double tolerancePct;
  const AnswerKey({this.answer = 0, this.numAnswer, this.tolerancePct = 2});

  Map<String, Object?> toMap() => {'answer': answer, 'numAnswer': numAnswer, 'tolerancePct': tolerancePct};
  factory AnswerKey.fromMap(Map<String, dynamic> m) =>
      AnswerKey(answer: _int(m['answer']), numAnswer: _dbl(m['numAnswer']), tolerancePct: _dbl(m['tolerancePct']) ?? 2);

  /// Is a student's answer correct? (MCQ: option index as text; numerical: number)
  bool accepts(Question q, String given) {
    if (given.trim().isEmpty) return false;
    if (q.type == 'num') {
      final g = double.tryParse(given.trim());
      if (g == null || numAnswer == null) return false;
      final tol = max(numAnswer!.abs() * tolerancePct / 100, 1e-9);
      return (g - numAnswer!).abs() <= tol;
    }
    return int.tryParse(given) == answer;
  }
}

class Quiz {
  final String? id;
  final String title;
  final String unitId;
  final DateTime opens;
  final DateTime closes;
  final int durationMin;
  final bool published; // visible to students
  final bool released; // scores and answers shown to students
  final List<Question> questions;
  final List<AnswerKey>? revealedKey; // copied here when released

  const Quiz({
    this.id,
    required this.title,
    this.unitId = '',
    required this.opens,
    required this.closes,
    this.durationMin = 20,
    this.published = false,
    this.released = false,
    this.questions = const [],
    this.revealedKey,
  });

  int get maxScore => questions.fold(0, (s, q) => s + q.marks);
  bool get isOpenNow {
    final n = DateTime.now();
    return published && !n.isBefore(opens) && n.isBefore(closes);
  }

  Map<String, Object?> toMap() => {
        'title': title,
        'unitId': unitId,
        'opensMs': opens.millisecondsSinceEpoch,
        'closesMs': closes.millisecondsSinceEpoch,
        'durationMin': durationMin,
        'published': published,
        'questions': [for (final q in questions) q.toMap()],
      };

  factory Quiz.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    final key = m['key'] as List?;
    return Quiz(
      id: d.id,
      title: _str(m['title']),
      unitId: _str(m['unitId']),
      opens: DateTime.fromMillisecondsSinceEpoch(_int(m['opensMs'])),
      closes: DateTime.fromMillisecondsSinceEpoch(_int(m['closesMs'])),
      durationMin: _int(m['durationMin'], 20),
      published: m['published'] == true,
      released: m['released'] == true,
      questions: [for (final q in (m['questions'] as List? ?? const [])) Question.fromMap(Map<String, dynamic>.from(q as Map))],
      revealedKey: key == null ? null : [for (final k in key) AnswerKey.fromMap(Map<String, dynamic>.from(k as Map))],
    );
  }
}

class Attempt {
  final String quizId;
  final String uid;
  final String name;
  final String regNo;
  final List<String> answers;
  final DateTime started;
  final DateTime? submitted;
  final int? score;
  final int maxScore;
  final Map<String, List<int>> coScore; // CO -> [got, max]

  const Attempt({
    required this.quizId,
    required this.uid,
    this.name = '',
    this.regNo = '',
    this.answers = const [],
    required this.started,
    this.submitted,
    this.score,
    this.maxScore = 0,
    this.coScore = const {},
  });

  factory Attempt.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    final co = <String, List<int>>{};
    (m['coScore'] as Map? ?? const {}).forEach((k, v) {
      final l = (v as List).map((e) => (e as num).toInt()).toList();
      if (l.length == 2) co[k.toString()] = l;
    });
    return Attempt(
      quizId: _str(m['quizId']),
      uid: _str(m['uid']),
      name: _str(m['name']),
      regNo: _str(m['regNo']),
      answers: ((m['answers'] as List?) ?? const []).map((e) => e.toString()).toList(),
      started: DateTime.fromMillisecondsSinceEpoch(_int(m['startedMs'])),
      submitted: m['submittedMs'] == null ? null : DateTime.fromMillisecondsSinceEpoch(_int(m['submittedMs'])),
      score: (m['score'] as num?)?.toInt(),
      maxScore: _int(m['maxScore']),
      coScore: co,
    );
  }
}

// ---------------- Assignments ----------------

class Assignment {
  final String? id;
  final String title;
  final String description;
  final String link;
  final DateTime due;
  final int maxMarks;
  final String co;
  final FileRef? file;
  const Assignment({
    this.id,
    required this.title,
    this.description = '',
    this.link = '',
    required this.due,
    this.maxMarks = 10,
    this.co = '',
    this.file,
  });

  Map<String, Object?> toMap() => {
        'title': title,
        'description': description,
        'link': link,
        'dueMs': due.millisecondsSinceEpoch,
        'maxMarks': maxMarks,
        'co': co,
        'file': file?.toMap(),
      };
  factory Assignment.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Assignment(
      id: d.id,
      title: _str(m['title']),
      description: _str(m['description']),
      link: _str(m['link']),
      due: DateTime.fromMillisecondsSinceEpoch(_int(m['dueMs'])),
      maxMarks: _int(m['maxMarks'], 10),
      co: _str(m['co']),
      file: FileRef.fromMap(m['file']),
    );
  }
}

class Submission {
  final String assignmentId;
  final String uid;
  final String name;
  final String regNo;
  final String link;
  final String text;
  final DateTime submitted;
  final int? marks;
  final String feedback;
  final FileRef? file;
  const Submission({
    required this.assignmentId,
    required this.uid,
    this.name = '',
    this.regNo = '',
    this.link = '',
    this.text = '',
    required this.submitted,
    this.marks,
    this.feedback = '',
    this.file,
  });

  factory Submission.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Submission(
      assignmentId: _str(m['assignmentId']),
      uid: _str(m['uid']),
      name: _str(m['name']),
      regNo: _str(m['regNo']),
      link: _str(m['link']),
      text: _str(m['text']),
      submitted: DateTime.fromMillisecondsSinceEpoch(_int(m['submittedMs'])),
      marks: (m['marks'] as num?)?.toInt(),
      feedback: _str(m['feedback']),
      file: FileRef.fromMap(m['file']),
    );
  }
}

// ---------------- Attendance ----------------

class ClassSession {
  final String? id;
  final String topic;
  final DateTime start;
  final bool open;
  final String token;
  const ClassSession({this.id, required this.topic, required this.start, this.open = false, this.token = ''});

  factory ClassSession.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return ClassSession(
      id: d.id,
      topic: _str(m['topic']),
      start: DateTime.fromMillisecondsSinceEpoch(_int(m['startMs'])),
      open: m['open'] == true,
      token: _str(m['token']),
    );
  }
}

class Presence {
  final String sessionId;
  final String uid;
  final String name;
  final String regNo;
  final DateTime time;
  final String method; // QR | Manual
  const Presence(
      {required this.sessionId, required this.uid, this.name = '', this.regNo = '', required this.time, this.method = 'QR'});

  factory Presence.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Presence(
      sessionId: _str(m['sessionId']),
      uid: _str(m['uid']),
      name: _str(m['name']),
      regNo: _str(m['regNo']),
      time: DateTime.fromMillisecondsSinceEpoch(_int(m['ms'])),
      method: _str(m['method']).isEmpty ? 'QR' : _str(m['method']),
    );
  }
}

/// The class QR code holds "CSLMS|<sessionId>|<token>".
String classQrText(String sessionId, String token) => 'CSLMS|$sessionId|$token';

(String, String)? parseClassQr(String raw) {
  final p = raw.trim().split('|');
  if (p.length != 3 || p[0] != 'CSLMS' || p[1].isEmpty || p[2].isEmpty) return null;
  return (p[1], p[2]);
}

String newToken() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
}

// ---------------- Database ----------------

class LmsDb {
  LmsDb._();
  static final LmsDb instance = LmsDb._();

  FirebaseFirestore get _fs => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> _c(String name) => _fs.collection(name);
  int get _now => DateTime.now().millisecondsSinceEpoch;

  /// Waits for the server, but not forever: offline writes are kept and uploaded later.
  Future<void> _commit(Future<void> write) async {
    try {
      await write.timeout(const Duration(seconds: 6));
    } on TimeoutException {
      // queued offline
    }
  }

  // Units & materials
  Stream<List<Unit>> unitsStream() =>
      _c('units').snapshots().map((s) => s.docs.map(Unit.fromDoc).toList()..sort((a, b) => a.order.compareTo(b.order)));

  Future<void> saveUnit(Unit u) =>
      _commit(u.id == null ? _c('units').doc().set(u.toMap()) : _c('units').doc(u.id).update(u.toMap()));

  Future<void> deleteUnit(String id) async {
    final mats = await _c('materials').where('unitId', isEqualTo: id).get();
    final batch = _fs.batch();
    for (final d in mats.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_c('units').doc(id));
    await _commit(batch.commit());
    for (final d in mats.docs) {
      unawaited(FileStore.instance.deleteRef(FileRef.fromMap(d.data()['file'])));
    }
  }

  /// Adds the standard five units the first time.
  Future<void> addDefaultUnits() async {
    const units = [
      ('Systems Components and their Representation', 'CO1'),
      ('Time Response Analysis', 'CO2'),
      ('Frequency Response and System Analysis', 'CO3'),
      ('Concepts of Stability Analysis', 'CO4'),
      ('Control System Analysis using State Variable Methods', 'CO5'),
    ];
    final batch = _fs.batch();
    for (var i = 0; i < units.length; i++) {
      batch.set(_c('units').doc(), {'order': i + 1, 'title': units[i].$1, 'co': units[i].$2});
    }
    await _commit(batch.commit());
  }

  Stream<List<CourseMaterial>> materialsStream() => _c('materials').snapshots().map((s) => s.docs
      .map(CourseMaterial.fromDoc)
      .toList()
    ..sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : a.createdMs.compareTo(b.createdMs)));

  Future<void> saveMaterial(CourseMaterial m) => _commit(m.id == null
      ? _c('materials').doc().set({...m.toMap(), 'createdMs': _now})
      : _c('materials').doc(m.id).update(m.toMap()));

  Future<void> deleteMaterial(CourseMaterial m) async {
    await _commit(_c('materials').doc(m.id).delete());
    unawaited(FileStore.instance.deleteRef(m.file));
  }

  // Announcements
  Stream<List<Announcement>> announcementsStream() => _c('announcements')
      .orderBy('createdMs', descending: true)
      .limit(30)
      .snapshots()
      .map((s) => s.docs.map(Announcement.fromDoc).toList());

  Future<void> addAnnouncement(String title, String body, String byName, {FileRef? file}) => _commit(_c('announcements')
      .doc()
      .set({'title': title, 'body': body, 'byName': byName, 'file': file?.toMap(), 'createdMs': _now}));

  Future<void> deleteAnnouncement(Announcement a) async {
    await _commit(_c('announcements').doc(a.id).delete());
    unawaited(FileStore.instance.deleteRef(a.file));
  }

  // Quizzes
  /// Teachers see every quiz; students only published ones (the security
  /// rules refuse a query that could include drafts).
  Stream<List<Quiz>> quizzesStream() {
    final teacher = Session.instance.current?.isTeacher ?? false;
    final Query<Map<String, dynamic>> q =
        teacher ? _c('quizzes') : _c('quizzes').where('published', isEqualTo: true);
    return q.snapshots().map((s) => s.docs.map(Quiz.fromDoc).toList()..sort((a, b) => b.opens.compareTo(a.opens)));
  }

  Stream<Quiz?> quizStream(String id) =>
      _c('quizzes').doc(id).snapshots().map((d) => d.exists ? Quiz.fromDoc(d) : null);

  Future<List<AnswerKey>> quizKey(String quizId) async {
    final d = await _c('quizKeys').doc(quizId).get();
    final list = (d.data()?['answers'] as List?) ?? const [];
    return [for (final k in list) AnswerKey.fromMap(Map<String, dynamic>.from(k as Map))];
  }

  Future<String> saveQuiz(Quiz q, List<AnswerKey> key) async {
    final ref = q.id == null ? _c('quizzes').doc() : _c('quizzes').doc(q.id);
    final batch = _fs.batch()
      ..set(ref, {...q.toMap(), if (q.id == null) 'released': false}, SetOptions(merge: true))
      ..set(_c('quizKeys').doc(ref.id), {'answers': [for (final k in key) k.toMap()]});
    await _commit(batch.commit());
    return ref.id;
  }

  Future<void> setQuizPublished(String id, bool on) => _commit(_c('quizzes').doc(id).update({'published': on}));

  Future<void> deleteQuiz(String id) async {
    final atts = await _c('attempts').where('quizId', isEqualTo: id).get();
    final batch = _fs.batch();
    for (final d in atts.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_c('quizzes').doc(id));
    batch.delete(_c('quizKeys').doc(id));
    await _commit(batch.commit());
  }

  Stream<List<Attempt>> attemptsStream(String quizId) => _c('attempts')
      .where('quizId', isEqualTo: quizId)
      .snapshots()
      .map((s) => s.docs.map(Attempt.fromDoc).toList()..sort((a, b) => a.regNo.compareTo(b.regNo)));

  Stream<Attempt?> myAttemptStream(String quizId, String uid) =>
      _c('attempts').doc('${quizId}_$uid').snapshots().map((d) => d.exists ? Attempt.fromDoc(d) : null);

  Future<List<Attempt>> allAttempts() async => (await _c('attempts').get()).docs.map(Attempt.fromDoc).toList();

  Future<List<Attempt>> myAttempts(String uid) async =>
      (await _c('attempts').where('uid', isEqualTo: uid).get()).docs.map(Attempt.fromDoc).toList();

  Future<void> startAttempt(Quiz q, String uid, String name, String regNo) =>
      _c('attempts').doc('${q.id}_$uid').set({
        'quizId': q.id,
        'uid': uid,
        'name': name,
        'regNo': regNo,
        'answers': List.filled(q.questions.length, ''),
        'startedMs': _now,
        'maxScore': q.maxScore,
      });

  Future<void> saveAnswers(String quizId, String uid, List<String> answers, {bool submit = false}) =>
      _commit(_c('attempts').doc('${quizId}_$uid').update({
        'answers': answers,
        if (submit) 'submittedMs': _now,
      }));

  /// Teacher: marks every attempt with the answer key, then shows scores and
  /// answers to the students.
  Future<int> releaseResults(Quiz q) async {
    final key = await quizKey(q.id!);
    final atts = await _c('attempts').where('quizId', isEqualTo: q.id).get();
    final batch = _fs.batch();
    for (final d in atts.docs) {
      final a = Attempt.fromDoc(d);
      final r = scoreAttempt(q, key, a.answers);
      batch.update(d.reference, {'score': r.$1, 'maxScore': q.maxScore, 'coScore': r.$2});
    }
    batch.update(_c('quizzes').doc(q.id), {'released': true, 'key': [for (final k in key) k.toMap()]});
    await _commit(batch.commit());
    return atts.docs.length;
  }

  // Assignments
  Stream<List<Assignment>> assignmentsStream() => _c('assignments')
      .snapshots()
      .map((s) => s.docs.map(Assignment.fromDoc).toList()..sort((a, b) => b.due.compareTo(a.due)));

  Future<void> saveAssignment(Assignment a) => _commit(a.id == null
      ? _c('assignments').doc().set({...a.toMap(), 'createdMs': _now})
      : _c('assignments').doc(a.id).update(a.toMap()));

  Future<void> deleteAssignment(Assignment a) async {
    final subs = await _c('submissions').where('assignmentId', isEqualTo: a.id).get();
    final batch = _fs.batch();
    for (final d in subs.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_c('assignments').doc(a.id));
    await _commit(batch.commit());
    unawaited(FileStore.instance.deleteRef(a.file));
    for (final d in subs.docs) {
      unawaited(FileStore.instance.deleteRef(FileRef.fromMap(d.data()['file'])));
    }
  }

  Stream<List<Submission>> submissionsStream(String assignmentId) => _c('submissions')
      .where('assignmentId', isEqualTo: assignmentId)
      .snapshots()
      .map((s) => s.docs.map(Submission.fromDoc).toList()..sort((a, b) => a.regNo.compareTo(b.regNo)));

  Stream<Submission?> mySubmissionStream(String assignmentId, String uid) => _c('submissions')
      .doc('${assignmentId}_$uid')
      .snapshots()
      .map((d) => d.exists ? Submission.fromDoc(d) : null);

  Future<List<Submission>> allSubmissions() async =>
      (await _c('submissions').get()).docs.map(Submission.fromDoc).toList();

  Future<List<Submission>> mySubmissions(String uid) async =>
      (await _c('submissions').where('uid', isEqualTo: uid).get()).docs.map(Submission.fromDoc).toList();

  Future<void> submitAssignment(String assignmentId, String uid, String name, String regNo, String link, String text,
          {FileRef? file}) =>
      _commit(_c('submissions').doc('${assignmentId}_$uid').set({
        'assignmentId': assignmentId,
        'uid': uid,
        'name': name,
        'regNo': regNo,
        'link': link,
        'text': text,
        'file': file?.toMap(),
        'submittedMs': _now,
      }));

  Future<void> markSubmission(String assignmentId, String uid, int marks, String feedback) =>
      _commit(_c('submissions').doc('${assignmentId}_$uid').update({'marks': marks, 'feedback': feedback}));

  // Attendance
  Stream<List<ClassSession>> sessionsStream() => _c('sessions')
      .snapshots()
      .map((s) => s.docs.map(ClassSession.fromDoc).toList()..sort((a, b) => b.start.compareTo(a.start)));

  Stream<ClassSession?> sessionStream(String id) =>
      _c('sessions').doc(id).snapshots().map((d) => d.exists ? ClassSession.fromDoc(d) : null);

  Future<String> startSession(String topic) async {
    final ref = _c('sessions').doc();
    await _commit(ref.set({'topic': topic, 'startMs': _now, 'open': true, 'token': newToken(), 'tokenMs': _now}));
    return ref.id;
  }

  /// New QR token every few seconds; the previous one stays valid briefly
  /// so a scan made just as the code changes still works.
  Future<void> rotateToken(String sessionId, String oldToken) =>
      _c('sessions').doc(sessionId).update({'token': newToken(), 'prevToken': oldToken, 'tokenMs': _now});

  Future<void> setSessionOpen(String sessionId, bool open) =>
      _commit(_c('sessions').doc(sessionId).update({'open': open, if (!open) 'token': '', if (!open) 'prevToken': ''}));

  Future<void> deleteSession(String id) async {
    final ps = await _c('presence').where('sessionId', isEqualTo: id).get();
    final batch = _fs.batch();
    for (final d in ps.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_c('sessions').doc(id));
    await _commit(batch.commit());
  }

  Stream<List<Presence>> presenceStream(String sessionId) => _c('presence')
      .where('sessionId', isEqualTo: sessionId)
      .snapshots()
      .map((s) => s.docs.map(Presence.fromDoc).toList()..sort((a, b) => a.regNo.compareTo(b.regNo)));

  Future<List<Presence>> allPresence() async => (await _c('presence').get()).docs.map(Presence.fromDoc).toList();

  Future<List<Presence>> myPresence(String uid) async =>
      (await _c('presence').where('uid', isEqualTo: uid).get()).docs.map(Presence.fromDoc).toList();

  Future<List<ClassSession>> allSessions() async =>
      (await _c('sessions').get()).docs.map(ClassSession.fromDoc).toList();

  /// Student scanned the class QR. The security rules check the token is the
  /// one on the teacher's screen right now.
  Future<void> markPresent(String sessionId, String token, String uid, String name, String regNo) =>
      _c('presence').doc('${sessionId}_$uid').set({
        'sessionId': sessionId,
        'uid': uid,
        'name': name,
        'regNo': regNo,
        'ms': _now,
        'token': token,
        'method': 'QR',
      });

  Future<void> markManual(String sessionId, String uid, String name, String regNo, bool present) => _commit(present
      ? _c('presence').doc('${sessionId}_$uid').set({
          'sessionId': sessionId,
          'uid': uid,
          'name': name,
          'regNo': regNo,
          'ms': _now,
          'token': '',
          'method': 'Manual',
        })
      : _c('presence').doc('${sessionId}_$uid').delete());
}

/// Score of one attempt: (total, {CO: [got, max]}).
(int, Map<String, List<int>>) scoreAttempt(Quiz q, List<AnswerKey> key, List<String> answers) {
  var total = 0;
  final co = <String, List<int>>{};
  for (var i = 0; i < q.questions.length; i++) {
    final qu = q.questions[i];
    final ok = i < key.length && i < answers.length && key[i].accepts(qu, answers[i]);
    if (ok) total += qu.marks;
    if (qu.co.isNotEmpty) {
      final c = co.putIfAbsent(qu.co, () => [0, 0]);
      if (ok) c[0] += qu.marks;
      c[1] += qu.marks;
    }
  }
  return (total, co);
}
