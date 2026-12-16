import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:keep_vault/data/repositories/auth_repository.dart';

class AuthController extends ChangeNotifier {
  AuthController(this._repository) : _user = _repository.currentUser {
    _authSub = _repository.authStateChanges.listen((AppUser? nextUser) {
      if (_user?.id != nextUser?.id || _user?.email != nextUser?.email) {
        _user = nextUser;
        notifyListeners();
      }
    });
  }

  final AuthRepository _repository;
  StreamSubscription<AppUser?>? _authSub;

  AppUser? _user;
  bool _isLoading = false;
  String? _errorMessage;
  String? _infoMessage;

  AppUser? get user => _user;
  bool get isAuthenticated => _user != null;
  bool get isSupabaseBacked => _repository.isSupabaseBacked;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;

  void clearMessages() {
    if (_errorMessage != null || _infoMessage != null) {
      _errorMessage = null;
      _infoMessage = null;
      notifyListeners();
    }
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _setBusy(true);
    try {
      final AppUser signedIn = await _repository.signIn(
        email: email,
        password: password,
      );
      _user = signedIn;
      _errorMessage = null;
      _infoMessage = null;
      return true;
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Não foi possível concluir o login. Tente novamente.';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    _setBusy(true);
    try {
      final AppUser? created = await _repository.signUp(
        email: email,
        password: password,
        fullName: fullName,
      );
      if (created != null) {
        _user = created;
        _errorMessage = null;
        _infoMessage = null;
        return true;
      }
      _errorMessage = null;
      _infoMessage =
          'Conta criada! Verifique seu e-mail para confirmar o cadastro e depois faça login.';
      return false;
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Não foi possível criar a conta. Tente novamente.';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    _setBusy(true);
    try {
      await _repository.sendPasswordResetEmail(email);
      _errorMessage = null;
      _infoMessage =
          'Enviamos um link de redefinição de senha para ${email.trim()}.';
      return true;
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Falha ao solicitar redefinição de senha.';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> signOut() async {
    _setBusy(true);
    try {
      await _repository.signOut();
      _user = null;
      _errorMessage = null;
      _infoMessage = null;
    } finally {
      _setBusy(false);
    }
  }

  void _setBusy(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
