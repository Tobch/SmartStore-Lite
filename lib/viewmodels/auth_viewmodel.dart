import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/services/auth_service.dart';
import '../data/models/user_model.dart';

class AuthViewModel extends ChangeNotifier {
  final AuthService _authService = AuthService();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  
  UserModel? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;

  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Returns true only when the authenticated user's role is Manager.
  bool get isManager =>
      _currentUser?.role.trim().toLowerCase() == 'manager';

  /// Checks cached Firebase session and restores the user's real role
  /// from local SQLite first (offline-safe), refreshing from Firestore if online.
  Future<void> checkAuthStatus() async {
    // Wait for Firebase to finish restoring its persisted native session.
    // Reading currentUser immediately at startup can happen before restoration.
    final user = await _auth.authStateChanges().first;
    if (user == null) {
      _currentUser = null;
      notifyListeners();
      return;
    }

    // 1. Load cached profile & role from local SQLite (works offline)
    UserModel? localUser = await _authService.getLocalUser(user.uid);
    if (localUser != null) {
      _currentUser = localUser;
    }

    // 2. Try refreshing from Firestore with a short timeout in case role changed
    try {
      final remoteUser = await _authService
          .getUserData(user.uid)
          .timeout(const Duration(seconds: 4));
      if (remoteUser != null) {
        _currentUser = remoteUser;
      }
    } catch (_) {
      // Offline or timeout: keep localUser if present
    }

    // 3. Fallback to Staff (least privilege) only if neither local nor remote existed
    _currentUser ??= UserModel(
      id: user.uid,
      name: user.displayName ?? 'Active User',
      email: user.email ?? 'user@smartstore.com',
      role: 'Staff',
    );

    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _errorMessage = null;
    _setLoading(true);
    try {
      _currentUser = await _authService.login(email, password);
      _setLoading(false);
      return _currentUser != null;
    } on FirebaseAuthException catch (e) {
      _errorMessage = e.message;
      _setLoading(false);
      return false;
    }
  }

  Future<bool> register(String name, String email, String password, String role) async {
    _errorMessage = null;
    _setLoading(true);
    try {
      _currentUser = await _authService.register(name, email, password, role);
      _setLoading(false);
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = e.message;
      _setLoading(false);
      return false;
    }
  }

  Future<void> logout() async {
    await _authService.logout();
    _currentUser = null;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
