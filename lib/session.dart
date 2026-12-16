import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

const kAndroidPackage = 'edu.college.lms.control_systems';
const kFirebaseConfigAsset = 'assets/firebase/google-services.json';

/// Reads google-services.json (copied into the app by the build) and turns it
/// into FirebaseOptions. Returns null when it is missing.
Future<FirebaseOptions?> loadFirebaseOptions() async {
  try {
    final json = jsonDecode(await rootBundle.loadString(kFirebaseConfigAsset)) as Map<String, dynamic>;
    final project = json['project_info'] as Map<String, dynamic>;
    final clients = (json['client'] as List).cast<Map<String, dynamic>>();
    final client = clients.firstWhere(
      (c) => (c['client_info']?['android_client_info']?['package_name']) == kAndroidPackage,
      orElse: () => clients.first,
    );
    return FirebaseOptions(
      apiKey: (client['api_key'] as List).first['current_key'] as String,
      appId: client['client_info']['mobilesdk_app_id'] as String,
      messagingSenderId: project['project_number'] as String,
      projectId: project['project_id'] as String,
      storageBucket: project['storage_bucket'] as String?,
      authDomain: kIsWeb ? '${project['project_id']}.firebaseapp.com' : null,
    );
  } catch (_) {
    return null;
  }
}

class AppUser {
  final String uid;
  final String email;
  final String name;
  final String regNo; // students: register number
  final String section;
  final String role; // teacher | student

  const AppUser({
    required this.uid,
    required this.email,
    required this.name,
    this.regNo = '',
    this.section = '',
    required this.role,
  });

  bool get isTeacher => role == 'teacher';

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return AppUser(
      uid: d.id,
      email: (m['email'] as String?) ?? '',
      name: (m['name'] as String?) ?? '',
      regNo: (m['regNo'] as String?) ?? '',
      section: (m['section'] as String?) ?? '',
      role: (m['role'] as String?) ?? 'student',
    );
  }
}

/// Login, logout and roles. The very first account becomes the teacher;
/// everyone after that is a student (the teacher can make others teachers).
class Session {
  Session._();
  static final Session instance = Session._();

  AppUser? current;

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _fs => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get users => _fs.collection('users');

  Stream<User?> authChanges() => _auth.authStateChanges();

  Stream<AppUser?> profileStream(String uid) =>
      users.doc(uid).snapshots().map((d) => d.exists ? AppUser.fromDoc(d) : null);

  /// Everyone, students sorted by register number.
  Stream<List<AppUser>> allUsers() => users.snapshots().map((s) {
        final list = s.docs.map(AppUser.fromDoc).toList();
        list.sort((a, b) {
          if (a.isTeacher != b.isTeacher) return a.isTeacher ? -1 : 1;
          final r = a.regNo.compareTo(b.regNo);
          return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
        return list;
      });

  Future<List<AppUser>> students() async {
    final s = await users.where('role', isEqualTo: 'student').get();
    final list = s.docs.map(AppUser.fromDoc).toList();
    list.sort((a, b) {
      final r = a.regNo.compareTo(b.regNo);
      return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> signUp(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> resetPassword(String email) => _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> signOut() async {
    current = null;
    await _auth.signOut();
  }

  Future<void> createProfile({required String name, String regNo = '', String section = ''}) async {
    final u = _auth.currentUser!;
    final cfg = _fs.collection('config').doc('app');
    await _fs.runTransaction((tx) async {
      final c = await tx.get(cfg);
      final first = !c.exists;
      tx.set(users.doc(u.uid), {
        'email': u.email ?? '',
        'name': name.trim(),
        'regNo': regNo.trim().toUpperCase(),
        'section': section.trim().toUpperCase(),
        'role': first ? 'teacher' : 'student',
        'createdMs': DateTime.now().millisecondsSinceEpoch,
      });
      if (first) tx.set(cfg, {'firstTeacher': u.uid});
    });
  }

  Future<void> updateMyProfile({required String name, required String regNo, required String section}) =>
      users.doc(current!.uid).update({
        'name': name.trim(),
        'regNo': regNo.trim().toUpperCase(),
        'section': section.trim().toUpperCase(),
      });

  Future<void> setRole(String uid, String role) => users.doc(uid).update({'role': role});
}

String authErrorText(Object e) {
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'invalid-email' => 'That email address is not valid.',
      'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Wrong email or password.',
      'email-already-in-use' => 'An account with this email already exists. Log in instead.',
      'weak-password' => 'Password must be at least 6 characters.',
      'network-request-failed' => 'No internet connection.',
      'too-many-requests' => 'Too many attempts. Wait a minute and try again.',
      'operation-not-allowed' => 'Email/password login is not turned on in the Firebase console.',
      'unauthorized-domain' => 'This website is not allowed yet: add it under Authentication → Settings → Authorized domains.',
      _ => e.message ?? e.code,
    };
  }
  if (e is FirebaseException) return e.message ?? e.code;
  return e.toString();
}
