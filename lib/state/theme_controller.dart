import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';

class ThemeController extends ChangeNotifier {
  ThemeController(this._store);

  final SecurePreferencesStore _store;
  ThemeMode _mode = ThemeMode.system;

  ThemeMode get mode => _mode;

  Future<void> load() async {
    _mode = await _store.readThemeMode();
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    await _store.writeThemeMode(mode);
  }
}
