import 'package:flutter/widgets.dart';
import 'package:keep_vault/state/auth_controller.dart';
import 'package:keep_vault/state/notes_controller.dart';
import 'package:keep_vault/state/theme_controller.dart';
import 'package:keep_vault/state/vault_lock_controller.dart';

class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.auth,
    required this.vault,
    required this.notes,
    required this.theme,
    required super.child,
  });

  final AuthController auth;
  final VaultLockController vault;
  final NotesController notes;
  final ThemeController theme;

  static AppScope of(BuildContext context) {
    final AppScope? scope =
        context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in widget tree');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      auth != oldWidget.auth ||
      vault != oldWidget.vault ||
      notes != oldWidget.notes ||
      theme != oldWidget.theme;
}
