import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/services/auth_service.dart';
import '../data/models/user_model.dart';

class AuthViewModel extends ChangeNotifier {
  final AuthService _authService = AuthService();

  UserModel? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;

  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isManager => _currentUser?.isManager ?? false;

  /// Restores the session at app start. Works offline: the role comes from
  /// the profile cached in SQLite at the last online sign-in.
  Future<void> checkAuthStatus() async {
    final firebaseUser = _authService.currentUser;
    if (firebaseUser == null) {
      _currentUser = null;
      notifyListeners();
      return;
    }

    UserModel? user = await _authService.getCachedUser(firebaseUser.uid);
    if (user == null) {
      try {
        user = await _authService
            .getUserData(firebaseUser.uid)
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        user = null;
      }
    }

    if (user == null) {
      // No cached profile and no connection: least-privilege fallback.
      user = UserModel(
        id: firebaseUser.uid,
        name: firebaseUser.displayName ?? firebaseUser.email ?? 'User',
        email: firebaseUser.email ?? '',
        role: UserModel.staff,
      );
      await _authService.cacheUser(user);
    }

    _currentUser = user;
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _errorMessage = null;
    _setLoading(true);
    try {
      _currentUser = await _authService.login(email, password);
      if (_currentUser == null) {
        _errorMessage = 'No profile found for this account.';
        await _authService.logout();
        return false;
      }
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Could not reach the server. Check your connection and try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> register(
      String name, String email, String password, String role) async {
    _errorMessage = null;
    _setLoading(true);
    try {
      _currentUser = await _authService.register(name, email, password, role);
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Could not reach the server. Check your connection and try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    _errorMessage = null;
    _setLoading(true);
    try {
      await _authService.sendPasswordReset(email);
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Could not reach the server. Check your connection and try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> updateProfile({String? name, String? defaultLocationId}) async {
    final user = _currentUser;
    if (user == null) return false;

    final updated =
        user.copyWith(name: name, defaultLocationId: defaultLocationId);
    _currentUser = updated;
    notifyListeners();

    try {
      await _authService.updateProfile(updated);
      return true;
    } catch (e) {
      _errorMessage = 'Saved on this device. It will upload when you are online.';
      notifyListeners();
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
