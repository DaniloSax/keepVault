import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

enum BiometricAvailability {
  available,
  notEnrolled,
  unavailable,
}

@immutable
class BiometricCapability {
  const BiometricCapability({
    required this.availability,
    required this.isDeviceSupported,
    required this.availableTypes,
  });

  final BiometricAvailability availability;
  final bool isDeviceSupported;
  final List<BiometricType> availableTypes;

  bool get canAuthenticate =>
      availability == BiometricAvailability.available || isDeviceSupported;

  bool get hasFingerprint =>
      availableTypes.contains(BiometricType.fingerprint) ||
      availableTypes.contains(BiometricType.strong);

  bool get hasFace => availableTypes.contains(BiometricType.face);

  String get primaryMethodLabel {
    if (hasFace && !hasFingerprint) {
      return 'Face ID';
    }
    if (hasFingerprint) {
      return 'Impressão digital';
    }
    if (availableTypes.isNotEmpty) {
      return 'Biometria do dispositivo';
    }
    if (isDeviceSupported) {
      return 'Credencial do dispositivo';
    }
    return 'Biometria indisponível';
  }
}

enum BiometricAuthOutcome {
  success,
  cancelled,
  notEnrolled,
  lockedOut,
  unavailable,
  failed,
}

@immutable
class BiometricAuthResult {
  const BiometricAuthResult({
    required this.outcome,
    this.message,
  });

  final BiometricAuthOutcome outcome;
  final String? message;

  bool get isSuccess => outcome == BiometricAuthOutcome.success;
}

abstract class BiometricAuthService {
  Future<BiometricCapability> checkCapability();

  Future<BiometricAuthResult> authenticate({
    required String reason,
    bool allowDeviceCredential = true,
  });

  Future<void> stopAuthentication();
}

class DeviceBiometricAuthService implements BiometricAuthService {
  DeviceBiometricAuthService({LocalAuthentication? localAuth})
    : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<BiometricCapability> checkCapability() async {
    try {
      final bool isSupported = await _localAuth.isDeviceSupported();
      final bool canCheck = await _localAuth.canCheckBiometrics;
      final List<BiometricType> types = canCheck
          ? await _localAuth.getAvailableBiometrics()
          : const <BiometricType>[];

      if (types.isNotEmpty) {
        return BiometricCapability(
          availability: BiometricAvailability.available,
          isDeviceSupported: isSupported,
          availableTypes: types,
        );
      }

      if (canCheck || isSupported) {
        return BiometricCapability(
          availability: BiometricAvailability.notEnrolled,
          isDeviceSupported: isSupported,
          availableTypes: types,
        );
      }

      return const BiometricCapability(
        availability: BiometricAvailability.unavailable,
        isDeviceSupported: false,
        availableTypes: <BiometricType>[],
      );
    } on PlatformException {
      return const BiometricCapability(
        availability: BiometricAvailability.unavailable,
        isDeviceSupported: false,
        availableTypes: <BiometricType>[],
      );
    } on MissingPluginException {
      return const BiometricCapability(
        availability: BiometricAvailability.unavailable,
        isDeviceSupported: false,
        availableTypes: <BiometricType>[],
      );
    }
  }

  @override
  Future<BiometricAuthResult> authenticate({
    required String reason,
    bool allowDeviceCredential = true,
  }) async {
    try {
      final bool authenticated = await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: !allowDeviceCredential,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
        authMessages: const <AuthMessages>[
          AndroidAuthMessages(
            signInTitle: 'Desbloquear KeepVault',
            signInHint: 'Toque no sensor de impressão digital',
            cancelButton: 'Cancelar',
          ),
          IOSAuthMessages(
            localizedFallbackTitle: 'Usar senha do aparelho',
          ),
        ],
      );

      if (authenticated) {
        return const BiometricAuthResult(outcome: BiometricAuthOutcome.success);
      }
      return const BiometricAuthResult(
        outcome: BiometricAuthOutcome.cancelled,
        message: 'Verificação biométrica cancelada.',
      );
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout =>
          const BiometricAuthResult(
            outcome: BiometricAuthOutcome.cancelled,
            message: 'Verificação cancelada. Toque novamente para desbloquear.',
          ),
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noCredentialsSet =>
          const BiometricAuthResult(
            outcome: BiometricAuthOutcome.notEnrolled,
            message:
                'Nenhuma digital ou bloqueio de tela cadastrado neste dispositivo.',
          ),
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          const BiometricAuthResult(
            outcome: BiometricAuthOutcome.lockedOut,
            message:
                'Muitas tentativas incorretas. Aguarde alguns instantes ou use o PIN do aparelho.',
          ),
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
        LocalAuthExceptionCode.uiUnavailable =>
          const BiometricAuthResult(
            outcome: BiometricAuthOutcome.unavailable,
            message: 'Sensor biométrico indisponível neste momento.',
          ),
        _ => BiometricAuthResult(
          outcome: BiometricAuthOutcome.failed,
          message: e.description ?? 'Não foi possível validar sua biometria.',
        ),
      };
    } on MissingPluginException {
      return const BiometricAuthResult(
        outcome: BiometricAuthOutcome.unavailable,
        message: 'Biometria nativa indisponível nesta plataforma.',
      );
    } on PlatformException catch (e) {
      return BiometricAuthResult(
        outcome: BiometricAuthOutcome.failed,
        message: e.message ?? 'Erro ao comunicar com o sensor biométrico.',
      );
    }
  }

  @override
  Future<void> stopAuthentication() async {
    try {
      await _localAuth.stopAuthentication();
    } catch (_) {
      // Ignore stop failures when no prompt is active.
    }
  }
}
