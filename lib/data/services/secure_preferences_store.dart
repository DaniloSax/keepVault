import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:keep_vault/data/models/security_preferences.dart';

abstract class SecurePreferencesStore {
  Future<SecurityPreferences> readSecurityPreferences();
  Future<void> writeSecurityPreferences(SecurityPreferences prefs);
  Future<ThemeMode> readThemeMode();
  Future<void> writeThemeMode(ThemeMode mode);
  Future<bool> readIsGridLayout();
  Future<void> writeIsGridLayout(bool isGrid);
}

class FlutterSecurePreferencesStore implements SecurePreferencesStore {
  FlutterSecurePreferencesStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  static const String _securityPrefsKey = 'keepvault_security_prefs_v1';
  static const String _themeModeKey = 'keepvault_theme_mode_v1';
  static const String _gridLayoutKey = 'keepvault_grid_layout_v1';

  @override
  Future<SecurityPreferences> readSecurityPreferences() async {
    try {
      final String? raw = await _storage.read(key: _securityPrefsKey);
      if (raw == null || raw.isEmpty) {
        return const SecurityPreferences();
      }
      final Map<String, dynamic> decoded =
          jsonDecode(raw) as Map<String, dynamic>;
      return SecurityPreferences.fromJson(decoded);
    } catch (_) {
      return const SecurityPreferences();
    }
  }

  @override
  Future<void> writeSecurityPreferences(SecurityPreferences prefs) async {
    try {
      await _storage.write(
        key: _securityPrefsKey,
        value: jsonEncode(prefs.toJson()),
      );
    } catch (_) {
      // Ignore storage write failure on restricted test hosts.
    }
  }

  @override
  Future<ThemeMode> readThemeMode() async {
    try {
      final String? value = await _storage.read(key: _themeModeKey);
      return switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {
      return ThemeMode.system;
    }
  }

  @override
  Future<void> writeThemeMode(ThemeMode mode) async {
    try {
      final String value = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
      await _storage.write(key: _themeModeKey, value: value);
    } catch (_) {}
  }

  @override
  Future<bool> readIsGridLayout() async {
    try {
      final String? value = await _storage.read(key: _gridLayoutKey);
      return value != 'list';
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> writeIsGridLayout(bool isGrid) async {
    try {
      await _storage.write(
        key: _gridLayoutKey,
        value: isGrid ? 'grid' : 'list',
      );
    } catch (_) {}
  }
}

class MemoryPreferencesStore implements SecurePreferencesStore {
  SecurityPreferences _prefs = const SecurityPreferences();
  ThemeMode _themeMode = ThemeMode.system;
  bool _isGrid = true;

  @override
  Future<SecurityPreferences> readSecurityPreferences() async => _prefs;

  @override
  Future<void> writeSecurityPreferences(SecurityPreferences prefs) async {
    _prefs = prefs;
  }

  @override
  Future<ThemeMode> readThemeMode() async => _themeMode;

  @override
  Future<void> writeThemeMode(ThemeMode mode) async {
    _themeMode = mode;
  }

  @override
  Future<bool> readIsGridLayout() async => _isGrid;

  @override
  Future<void> writeIsGridLayout(bool isGrid) async {
    _isGrid = isGrid;
  }
}
