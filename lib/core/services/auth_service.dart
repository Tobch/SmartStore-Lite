import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../../data/models/user_model.dart';
import '../database/db_helper.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  User? get currentUser => _auth.currentUser;

  Future<void> cacheUser(UserModel user) async {
    final db = await DBHelper.instance.database;
    await db.insert(
      'users',
      user.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// The profile saved on this device at the last online sign-in.
  Future<UserModel?> getCachedUser(String uid) async {
    final db = await DBHelper.instance.database;
    final rows = await db.query('users', where: 'id = ?', whereArgs: [uid]);
    if (rows.isEmpty) return null;
    return UserModel.fromMap(rows.first, uid);
  }

  Future<UserModel?> login(String email, String password) async {
    final credential = await _auth.signInWithEmailAndPassword(
        email: email, password: password);
    return getUserData(credential.user!.uid);
  }

  Future<UserModel?> register(
      String name, String email, String password, String role) async {
    final credential = await _auth.createUserWithEmailAndPassword(
        email: email, password: password);

    final newUser = UserModel(
      id: credential.user!.uid,
      name: name,
      email: email,
      role: UserModel.normalizeRole(role),
    );

    await _firestore.collection('users').doc(newUser.id).set(newUser.toMap());
    await cacheUser(newUser);
    return newUser;
  }

  Future<UserModel?> getUserData(String uid) async {
    final doc = await _firestore.collection('users').doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    final user = UserModel.fromMap(doc.data()!, doc.id);
    await cacheUser(user);
    return user;
  }

  Future<void> updateProfile(UserModel user) async {
    await cacheUser(user);
    await _firestore
        .collection('users')
        .doc(user.id)
        .set(user.toMap(), SetOptions(merge: true));
  }

  Future<void> sendPasswordReset(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  Future<void> logout() async {
    await _auth.signOut();
  }
}
