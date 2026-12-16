import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

@immutable
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    this.displayName,
    this.isDemo = false,
  });

  final String id;
  final String email;
  final String? displayName;
  final bool isDemo;

  String get initials {
    final String source = (displayName?.trim().isNotEmpty == true)
        ? displayName!.trim()
        : email;
    if (source.isEmpty) return 'KV';
    final List<String> parts = source.split(RegExp(r'[\s@._-]+'));
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return source.substring(0, source.length >= 2 ? 2 : 1).toUpperCase();
  }
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class AuthRepository {
  AppUser? get currentUser;
  bool get isSupabaseBacked;
  Stream<AppUser?> get authStateChanges;

  Future<AppUser> signIn({required String email, required String password});

  Future<AppUser?> signUp({
    required String email,
    required String password,
    String? fullName,
  });

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  bool get isSupabaseBacked => true;

  @override
  AppUser? get currentUser => _mapUser(_client.auth.currentUser);

  @override
  Stream<AppUser?> get authStateChanges =>
      _client.auth.onAuthStateChange.map((AuthState state) {
        return _mapUser(state.session?.user);
      });

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final AuthResponse response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final AppUser? user = _mapUser(response.user);
      if (user == null) {
        throw const AuthFailure('Não foi possível iniciar sua sessão.');
      }
      return user;
    } on AuthException catch (e) {
      throw AuthFailure(_localizeAuthError(e.message));
    } catch (e) {
      if (e is AuthFailure) rethrow;
      throw const AuthFailure(
        'Erro de conexão ao autenticar. Verifique sua internet.',
      );
    }
  }

  @override
  Future<AppUser?> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    try {
      final AuthResponse response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: fullName != null && fullName.trim().isNotEmpty
            ? <String, dynamic>{'full_name': fullName.trim()}
            : null,
      );
      // When email confirmation is enabled in Supabase, session may be null.
      if (response.session == null) {
        return null;
      }
      return _mapUser(response.user);
    } on AuthException catch (e) {
      throw AuthFailure(_localizeAuthError(e.message));
    } catch (e) {
      if (e is AuthFailure) rethrow;
      throw const AuthFailure(
        'Erro de conexão ao criar conta. Tente novamente.',
      );
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: 'io.keepvault.app://reset-callback',
      );
    } on AuthException catch (e) {
      throw AuthFailure(_localizeAuthError(e.message));
    } catch (_) {
      throw const AuthFailure(
        'Não foi possível enviar o e-mail de recuperação.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  AppUser? _mapUser(User? user) {
    if (user == null) return null;
    final dynamic rawName = user.userMetadata?['full_name'];
    return AppUser(
      id: user.id,
      email: user.email ?? '',
      displayName: rawName is String ? rawName : null,
    );
  }

  String _localizeAuthError(String raw) {
    final String lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'E-mail ou senha incorretos.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Confirme seu e-mail antes de entrar.';
    }
    if (lower.contains('already registered') ||
        lower.contains('already exists')) {
      return 'Já existe uma conta cadastrada com este e-mail.';
    }
    if (lower.contains('password should be at least')) {
      return 'A senha deve ter pelo menos 6 caracteres.';
    }
    if (lower.contains('rate limit')) {
      return 'Muitas tentativas seguidas. Aguarde um minuto e tente novamente.';
    }
    return raw;
  }
}

/// Used only when SUPABASE_URL / SUPABASE_ANON_KEY are not supplied via
/// `--dart-define`, or inside automated tests.
class LocalDemoAuthRepository implements AuthRepository {
  LocalDemoAuthRepository({AppUser? initialUser}) : _currentUser = initialUser;

  final StreamController<AppUser?> _controller =
      StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;

  @override
  bool get isSupabaseBacked => false;

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Stream<AppUser?> get authStateChanges => _controller.stream;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    if (password.length < 6) {
      throw const AuthFailure('A senha deve ter pelo menos 6 caracteres.');
    }
    final AppUser user = AppUser(
      id: 'local-demo-user',
      email: email.trim().isEmpty ? 'demo@keepvault.app' : email.trim(),
      displayName: 'Modo Demonstração',
      isDemo: true,
    );
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<AppUser?> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    if (password.length < 6) {
      throw const AuthFailure('A senha deve ter pelo menos 6 caracteres.');
    }
    final AppUser user = AppUser(
      id: 'local-demo-user',
      email: email.trim(),
      displayName: fullName?.trim().isNotEmpty == true
          ? fullName!.trim()
          : 'Modo Demonstração',
      isDemo: true,
    );
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    // No-op in local demo mode.
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }
}
