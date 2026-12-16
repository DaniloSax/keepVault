import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/core/theme/app_theme.dart';
import 'package:keep_vault/data/repositories/auth_repository.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/biometric_service.dart';
import 'package:keep_vault/data/services/local_notes_cache.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';
import 'package:keep_vault/state/app_scope.dart';
import 'package:keep_vault/state/auth_controller.dart';
import 'package:keep_vault/state/notes_controller.dart';
import 'package:keep_vault/state/theme_controller.dart';
import 'package:keep_vault/state/vault_lock_controller.dart';
import 'package:keep_vault/ui/screens/auth_screen.dart';
import 'package:keep_vault/ui/screens/biometric_lock_screen.dart';
import 'package:keep_vault/ui/screens/home_screen.dart';

class KeepVaultApp extends StatefulWidget {
  const KeepVaultApp({
    super.key,
    required this.authRepository,
    required this.notesRepository,
    required this.biometricService,
    required this.preferencesStore,
    this.notesCache,
    this.autoPromptBiometricsOnLock = true,
  });

  final AuthRepository authRepository;
  final NotesRepository notesRepository;
  final BiometricAuthService biometricService;
  final SecurePreferencesStore preferencesStore;
  final LocalNotesCache? notesCache;
  final bool autoPromptBiometricsOnLock;

  @override
  State<KeepVaultApp> createState() => _KeepVaultAppState();
}

class _KeepVaultAppState extends State<KeepVaultApp>
    with WidgetsBindingObserver {
  late final AuthController _authController;
  late final VaultLockController _vaultController;
  late final NotesController _notesController;
  late final ThemeController _themeController;

  String? _loadedUserId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _authController = AuthController(widget.authRepository);
    _vaultController = VaultLockController(
      biometricService: widget.biometricService,
      preferencesStore: widget.preferencesStore,
      notesRepository: widget.notesRepository,
    );
    _notesController = NotesController(
      repository: widget.notesRepository,
      preferencesStore: widget.preferencesStore,
      cache: widget.notesCache,
    );
    _themeController = ThemeController(widget.preferencesStore);

    _authController.addListener(_onAuthChanged);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _themeController.load();
    final AppUser? initialUser = _authController.user;
    await _vaultController.initialize(
      hasExistingSession: initialUser != null,
      userId: initialUser?.id,
    );
    if (initialUser != null) {
      _loadedUserId = initialUser.id;
      await _notesController.loadForUser(initialUser.id);
    }
  }

  void _onAuthChanged() {
    final AppUser? user = _authController.user;
    if (user != null && _loadedUserId != user.id) {
      _loadedUserId = user.id;
      _vaultController.onUserAuthenticated(user.id);
      _notesController.loadForUser(user.id);
    } else if (user == null && _loadedUserId != null) {
      _loadedUserId = null;
      _vaultController.onUserSignedOut();
      _notesController.clearUserData();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _vaultController.handleLifecycleChange(
      state,
      isAuthenticated: _authController.isAuthenticated,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authController.removeListener(_onAuthChanged);
    _authController.dispose();
    _vaultController.dispose();
    _notesController.dispose();
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      auth: _authController,
      vault: _vaultController,
      notes: _notesController,
      theme: _themeController,
      child: ListenableBuilder(
        listenable: _themeController,
        builder: (BuildContext context, _) {
          return MaterialApp(
            title: 'KeepVault',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: _themeController.mode,
            home: _KeepVaultRootGate(
              autoPromptBiometricsOnLock: widget.autoPromptBiometricsOnLock,
            ),
          );
        },
      ),
    );
  }
}

class _KeepVaultRootGate extends StatelessWidget {
  const _KeepVaultRootGate({required this.autoPromptBiometricsOnLock});

  final bool autoPromptBiometricsOnLock;

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[scope.auth, scope.vault]),
      builder: (BuildContext context, _) {
        if (!scope.vault.isInitialized) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator.adaptive()),
          );
        }

        if (!scope.auth.isAuthenticated) {
          return const AuthScreen();
        }

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const HomeScreen(),
            if (scope.vault.isLocked)
              BiometricLockScreen(autoPrompt: autoPromptBiometricsOnLock),
            if (scope.vault.isPrivacyCurtainVisible)
              const PrivacyCurtainOverlay(),
          ],
        );
      },
    );
  }
}
