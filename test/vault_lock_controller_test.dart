import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keep_vault/data/models/security_preferences.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/biometric_service.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';
import 'package:keep_vault/state/vault_lock_controller.dart';
import 'package:local_auth/local_auth.dart';

class FakeBiometricAuthService implements BiometricAuthService {
  FakeBiometricAuthService({
    this.capability = const BiometricCapability(
      availability: BiometricAvailability.available,
      isDeviceSupported: true,
      availableTypes: <BiometricType>[BiometricType.fingerprint],
    ),
    this.nextResult = const BiometricAuthResult(
      outcome: BiometricAuthOutcome.success,
    ),
  });

  BiometricCapability capability;
  BiometricAuthResult nextResult;
  int authenticateCalls = 0;

  @override
  Future<BiometricCapability> checkCapability() async => capability;

  @override
  Future<BiometricAuthResult> authenticate({
    required String reason,
    bool allowDeviceCredential = true,
  }) async {
    authenticateCalls++;
    return nextResult;
  }

  @override
  Future<void> stopAuthentication() async {}
}

void main() {
  group('VaultLockController', () {
    test('locks automatically on cold launch when session exists and biometrics are enabled', () async {
      final FakeBiometricAuthService bio = FakeBiometricAuthService();
      final VaultLockController controller = VaultLockController(
        biometricService: bio,
        preferencesStore: MemoryPreferencesStore(),
        notesRepository: InMemoryNotesRepository(seedDemoData: false),
      );

      await controller.initialize(
        hasExistingSession: true,
        userId: 'user-1',
      );

      expect(controller.isInitialized, isTrue);
      expect(controller.isLocked, isTrue);
      expect(controller.capability.primaryMethodLabel, 'Impressão digital');

      final bool unlocked = await controller.unlockApp();
      expect(unlocked, isTrue);
      expect(controller.isLocked, isFalse);
      expect(bio.authenticateCalls, 1);
    });

    test('keeps vault locked and exposes error when biometric check fails', () async {
      final FakeBiometricAuthService bio = FakeBiometricAuthService(
        nextResult: const BiometricAuthResult(
          outcome: BiometricAuthOutcome.cancelled,
          message: 'Verificação cancelada.',
        ),
      );
      final VaultLockController controller = VaultLockController(
        biometricService: bio,
        preferencesStore: MemoryPreferencesStore(),
        notesRepository: InMemoryNotesRepository(seedDemoData: false),
      );

      await controller.initialize(
        hasExistingSession: true,
        userId: 'user-1',
      );

      final bool unlocked = await controller.unlockApp();
      expect(unlocked, isFalse);
      expect(controller.isLocked, isTrue);
      expect(controller.lastError, 'Verificação cancelada.');
    });

    test('shows privacy curtain on background and enforces auto-lock timeout on resume', () async {
      DateTime now = DateTime(2026, 12, 16, 10, 0, 0);
      final FakeBiometricAuthService bio = FakeBiometricAuthService();
      final MemoryPreferencesStore store = MemoryPreferencesStore();
      final InMemoryNotesRepository repo = InMemoryNotesRepository(
        seedDemoData: false,
      );
      const SecurityPreferences thirtySecPrefs = SecurityPreferences(
        biometricLockEnabled: true,
        lockTimeoutSeconds: 30,
        hideInAppSwitcher: true,
      );
      await store.writeSecurityPreferences(thirtySecPrefs);
      await repo.saveSecurityPreferences('user-1', thirtySecPrefs);

      final VaultLockController controller = VaultLockController(
        biometricService: bio,
        preferencesStore: store,
        notesRepository: repo,
        clock: () => now,
      );

      await controller.initialize(hasExistingSession: false);
      await controller.onUserAuthenticated('user-1');
      expect(controller.isLocked, isFalse);

      // Pause and resume within 10s (< 30s timeout): should NOT lock.
      controller.handleLifecycleChange(
        AppLifecycleState.paused,
        isAuthenticated: true,
      );
      expect(controller.isPrivacyCurtainVisible, isTrue);

      now = now.add(const Duration(seconds: 10));
      controller.handleLifecycleChange(
        AppLifecycleState.resumed,
        isAuthenticated: true,
      );
      expect(controller.isPrivacyCurtainVisible, isFalse);
      expect(controller.isLocked, isFalse);

      // Pause and resume after 45s (>= 30s timeout): MUST lock.
      controller.handleLifecycleChange(
        AppLifecycleState.paused,
        isAuthenticated: true,
      );
      now = now.add(const Duration(seconds: 45));
      controller.handleLifecycleChange(
        AppLifecycleState.resumed,
        isAuthenticated: true,
      );
      expect(controller.isLocked, isTrue);
    });

    test('locks immediately every time the app is minimized by default (0s timeout)', () async {
      final FakeBiometricAuthService bio = FakeBiometricAuthService();
      final VaultLockController controller = VaultLockController(
        biometricService: bio,
        preferencesStore: MemoryPreferencesStore(),
        notesRepository: InMemoryNotesRepository(seedDemoData: false),
      );

      await controller.initialize(hasExistingSession: false);
      await controller.onUserAuthenticated('user-1');
      expect(controller.preferences.lockTimeoutSeconds, 0);
      expect(controller.isLocked, isFalse);

      // Minimizing (paused) locks immediately before leaving foreground.
      controller.handleLifecycleChange(
        AppLifecycleState.paused,
        isAuthenticated: true,
      );
      expect(controller.isLocked, isTrue);

      final int revBeforeResume = controller.promptRevision;
      controller.handleLifecycleChange(
        AppLifecycleState.resumed,
        isAuthenticated: true,
      );
      expect(controller.isLocked, isTrue);
      expect(controller.promptRevision, greaterThan(revBeforeResume));

      // Unlocking works and minimizing a second time locks again immediately.
      expect(await controller.unlockApp(), isTrue);
      expect(controller.isLocked, isFalse);

      controller.handleLifecycleChange(
        AppLifecycleState.hidden,
        isAuthenticated: true,
      );
      expect(controller.isLocked, isTrue);
    });
  });
}
