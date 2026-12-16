import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:keep_vault/data/models/security_preferences.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/biometric_service.dart';
import 'package:keep_vault/data/services/privacy_screen_service.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';
import 'package:local_auth/local_auth.dart';

class VaultLockController extends ChangeNotifier {
  VaultLockController({
    required this._biometricService,
    required this._preferencesStore,
    required this._notesRepository,
    this._privacyScreenService = const PrivacyScreenService(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final BiometricAuthService _biometricService;
  final SecurePreferencesStore _preferencesStore;
  final NotesRepository _notesRepository;
  final PrivacyScreenService _privacyScreenService;
  final DateTime Function() _clock;

  SecurityPreferences _preferences = const SecurityPreferences();
  BiometricCapability _capability = const BiometricCapability(
    availability: BiometricAvailability.unavailable,
    isDeviceSupported: false,
    availableTypes: <BiometricType>[],
  );

  bool _initialized = false;
  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _isPrivacyCurtainVisible = false;
  bool _pendingAutoPromptOnResume = false;
  int _promptRevision = 0;
  String? _lastError;
  DateTime? _backgroundedAt;
  String? _activeUserId;

  /// Suppresses auto-lock transitions while the native OS biometric sheet
  /// temporarily moves the Flutter activity to `inactive`.
  bool _suppressLifecycleDuringPrompt = false;

  SecurityPreferences get preferences => _preferences;
  BiometricCapability get capability => _capability;
  bool get isInitialized => _initialized;
  bool get isLocked => _isLocked;
  bool get isAuthenticating => _isAuthenticating;
  bool get isPrivacyCurtainVisible => _isPrivacyCurtainVisible;
  int get promptRevision => _promptRevision;
  String? get lastError => _lastError;

  Future<void> initialize({
    required bool hasExistingSession,
    String? userId,
  }) async {
    _activeUserId = userId;
    _preferences = await _preferencesStore.readSecurityPreferences();
    _capability = await _biometricService.checkCapability();

    if (userId != null) {
      try {
        final SecurityPreferences? remote = await _notesRepository
            .fetchSecurityPreferences(userId);
        if (remote != null) {
          _preferences = remote;
          await _preferencesStore.writeSecurityPreferences(remote);
        }
      } catch (_) {
        // Keep locally cached preferences when offline.
      }
    }

    unawaited(
      _privacyScreenService.setSecureScreen(_preferences.hideInAppSwitcher),
    );

    // If the user is returning with an already persisted Supabase session
    // and biometric lock is active on a capable device, lock immediately on launch.
    if (hasExistingSession &&
        _preferences.biometricLockEnabled &&
        _capability.canAuthenticate) {
      _isLocked = true;
      _promptRevision++;
    }

    _initialized = true;
    notifyListeners();
  }

  /// Called when a user signs in freshly with email/password.
  Future<void> onUserAuthenticated(String userId) async {
    _activeUserId = userId;
    _isLocked = false;
    _lastError = null;
    _backgroundedAt = null;
    try {
      final SecurityPreferences? remote = await _notesRepository
          .fetchSecurityPreferences(userId);
      if (remote != null) {
        _preferences = remote;
        await _preferencesStore.writeSecurityPreferences(remote);
      }
    } catch (_) {}
    unawaited(
      _privacyScreenService.setSecureScreen(_preferences.hideInAppSwitcher),
    );
    notifyListeners();
  }

  /// Called on sign-out so the lock screen clears cleanly.
  void onUserSignedOut() {
    _activeUserId = null;
    _isLocked = false;
    _isPrivacyCurtainVisible = false;
    _backgroundedAt = null;
    _lastError = null;
    notifyListeners();
  }

  Future<void> refreshCapability() async {
    _capability = await _biometricService.checkCapability();
    notifyListeners();
  }

  void lockNow() {
    if (_activeUserId == null) return;
    _isLocked = true;
    _pendingAutoPromptOnResume = false;
    _lastError = null;
    notifyListeners();
  }

  void handleLifecycleChange(
    AppLifecycleState state, {
    required bool isAuthenticated,
  }) {
    if (!isAuthenticated || _suppressLifecycleDuringPrompt) {
      return;
    }

    switch (state) {
      case AppLifecycleState.inactive:
        if (_preferences.hideInAppSwitcher && !_isPrivacyCurtainVisible) {
          _isPrivacyCurtainVisible = true;
          notifyListeners();
        }
        break;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _backgroundedAt ??= _clock();
        bool changed = false;
        if (_preferences.hideInAppSwitcher && !_isPrivacyCurtainVisible) {
          _isPrivacyCurtainVisible = true;
          changed = true;
        }
        // When lock-on-minimize (0s) is active, lock immediately before the app
        // leaves foreground so returning never flashes private notes.
        if (_preferences.biometricLockEnabled &&
            _capability.canAuthenticate &&
            _preferences.lockTimeoutSeconds == 0) {
          if (!_isLocked) {
            _isLocked = true;
            _lastError = null;
            changed = true;
          }
          _pendingAutoPromptOnResume = true;
        }
        if (changed) {
          notifyListeners();
        }
        break;
      case AppLifecycleState.resumed:
        final DateTime? pausedAt = _backgroundedAt;
        _backgroundedAt = null;
        bool shouldNotify = false;

        if (_isPrivacyCurtainVisible) {
          _isPrivacyCurtainVisible = false;
          shouldNotify = true;
        }

        if (_isLocked && _pendingAutoPromptOnResume) {
          _pendingAutoPromptOnResume = false;
          _promptRevision++;
          shouldNotify = true;
        } else if (pausedAt != null &&
            _preferences.biometricLockEnabled &&
            _capability.canAuthenticate) {
          final int elapsedSeconds = _clock().difference(pausedAt).inSeconds;
          if (elapsedSeconds >= _preferences.lockTimeoutSeconds) {
            _isLocked = true;
            _lastError = null;
            _promptRevision++;
            shouldNotify = true;
          }
        }

        if (shouldNotify) {
          notifyListeners();
        }
        break;
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<bool> unlockApp() async {
    if (_isAuthenticating) return false;
    _isAuthenticating = true;
    _lastError = null;
    _suppressLifecycleDuringPrompt = true;
    notifyListeners();

    try {
      final BiometricAuthResult result = await _biometricService.authenticate(
        reason: 'Use sua digital ou biometria para desbloquear o KeepVault',
        allowDeviceCredential: _preferences.allowDeviceCredentialFallback,
      );
      if (result.isSuccess) {
        _isLocked = false;
        _lastError = null;
        return true;
      }
      _lastError = result.message;
      return false;
    } finally {
      _isAuthenticating = false;
      _suppressLifecycleDuringPrompt = false;
      notifyListeners();
    }
  }

  Future<BiometricAuthResult> verifyForLockedNote({
    String reason = 'Confirme sua digital para abrir esta nota protegida',
  }) async {
    if (!_capability.canAuthenticate) {
      return const BiometricAuthResult(
        outcome: BiometricAuthOutcome.unavailable,
        message:
            'Cadastre uma digital ou PIN nas configurações do dispositivo para usar o cofre.',
      );
    }

    _suppressLifecycleDuringPrompt = true;
    try {
      return await _biometricService.authenticate(
        reason: reason,
        allowDeviceCredential: _preferences.allowDeviceCredentialFallback,
      );
    } finally {
      _suppressLifecycleDuringPrompt = false;
    }
  }

  Future<BiometricAuthResult> testBiometrics() {
    return verifyForLockedNote(
      reason: 'Confirme sua digital para validar a biometria no KeepVault',
    );
  }

  Future<void> updatePreferences(SecurityPreferences next) async {
    _preferences = next;
    if (!next.biometricLockEnabled) {
      _isLocked = false;
    }
    notifyListeners();

    await _preferencesStore.writeSecurityPreferences(next);
    await _privacyScreenService.setSecureScreen(next.hideInAppSwitcher);

    final String? userId = _activeUserId;
    if (userId != null) {
      try {
        await _notesRepository.saveSecurityPreferences(userId, next);
      } catch (_) {
        // Local secure storage already updated; cloud sync retries on next save.
      }
    }
  }
}
