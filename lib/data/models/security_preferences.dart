import 'package:flutter/foundation.dart';

@immutable
class SecurityPreferences {
  const SecurityPreferences({
    this.biometricLockEnabled = true,
    this.lockTimeoutSeconds = 0,
    this.hideInAppSwitcher = true,
    this.allowDeviceCredentialFallback = true,
  });

  final bool biometricLockEnabled;
  final int lockTimeoutSeconds;
  final bool hideInAppSwitcher;
  final bool allowDeviceCredentialFallback;

  static const List<int> supportedTimeouts = <int>[0, 30, 60, 300];

  String get timeoutLabel => switch (lockTimeoutSeconds) {
    0 => 'Sempre ao minimizar',
    30 => 'Após 30 segundos',
    60 => 'Após 1 minuto',
    300 => 'Após 5 minutos',
    _ => 'Após $lockTimeoutSeconds segundos',
  };

  SecurityPreferences copyWith({
    bool? biometricLockEnabled,
    int? lockTimeoutSeconds,
    bool? hideInAppSwitcher,
    bool? allowDeviceCredentialFallback,
  }) {
    return SecurityPreferences(
      biometricLockEnabled: biometricLockEnabled ?? this.biometricLockEnabled,
      lockTimeoutSeconds: lockTimeoutSeconds ?? this.lockTimeoutSeconds,
      hideInAppSwitcher: hideInAppSwitcher ?? this.hideInAppSwitcher,
      allowDeviceCredentialFallback:
          allowDeviceCredentialFallback ?? this.allowDeviceCredentialFallback,
    );
  }

  factory SecurityPreferences.fromJson(Map<String, dynamic> json) {
    return SecurityPreferences(
      biometricLockEnabled: (json['biometric_lock_enabled'] as bool?) ?? true,
      lockTimeoutSeconds: (json['lock_timeout_seconds'] as int?) ?? 0,
      hideInAppSwitcher: (json['hide_in_app_switcher'] as bool?) ?? true,
      allowDeviceCredentialFallback:
          (json['allow_device_credential_fallback'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toJson({String? userId}) {
    return <String, dynamic>{
      'user_id': ?userId,
      'biometric_lock_enabled': biometricLockEnabled,
      'lock_timeout_seconds': lockTimeoutSeconds,
      'hide_in_app_switcher': hideInAppSwitcher,
      'allow_device_credential_fallback': allowDeviceCredentialFallback,
    };
  }
}
