import 'package:flutter_test/flutter_test.dart';
import 'package:keep_vault/app.dart';
import 'package:keep_vault/data/repositories/auth_repository.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/biometric_service.dart';
import 'package:keep_vault/data/services/local_notes_cache.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';
import 'package:local_auth/local_auth.dart';

class _TestBiometricService implements BiometricAuthService {
  _TestBiometricService({required this.shouldSucceed});

  bool shouldSucceed;
  int calls = 0;

  @override
  Future<BiometricCapability> checkCapability() async {
    return const BiometricCapability(
      availability: BiometricAvailability.available,
      isDeviceSupported: true,
      availableTypes: <BiometricType>[BiometricType.fingerprint],
    );
  }

  @override
  Future<BiometricAuthResult> authenticate({
    required String reason,
    bool allowDeviceCredential = true,
  }) async {
    calls++;
    if (shouldSucceed) {
      return const BiometricAuthResult(outcome: BiometricAuthOutcome.success);
    }
    return const BiometricAuthResult(
      outcome: BiometricAuthOutcome.cancelled,
      message: 'Digital não reconhecida.',
    );
  }

  @override
  Future<void> stopAuthentication() async {}
}

void main() {
  testWidgets('unauthenticated user sees AuthScreen and can sign in to KeepVault', (WidgetTester tester) async {
    final _TestBiometricService bio = _TestBiometricService(shouldSucceed: true);

    await tester.pumpWidget(
      KeepVaultApp(
        authRepository: LocalDemoAuthRepository(),
        notesRepository: InMemoryNotesRepository(seedDemoData: true),
        biometricService: bio,
        preferencesStore: MemoryPreferencesStore(),
        notesCache: MemoryNotesCache(),
        autoPromptBiometricsOnLock: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Entrar no KeepVault'), findsOneWidget);
    expect(find.text('Entrar no modo demonstração'), findsOneWidget);

    await tester.ensureVisible(find.text('Entrar no modo demonstração'));
    await tester.tap(find.text('Entrar no modo demonstração'));
    await tester.pumpAndSettle();

    expect(find.text('Pesquisar suas notas'), findsOneWidget);
    expect(find.text('Bem-vindo ao KeepVault'), findsOneWidget);
    expect(find.text('Códigos de recuperação'), findsOneWidget);
    // Locked note body must be redacted, not exposed on the grid.
    expect(find.textContaining('cofre físico gaveta 2'), findsNothing);
    expect(find.text('Toque para desbloquear'), findsOneWidget);
  });

  testWidgets('manual lock triggers BiometricLockScreen and fingerprint unlocks it', (WidgetTester tester) async {
    final _TestBiometricService bio = _TestBiometricService(shouldSucceed: true);
    const AppUser user = AppUser(
      id: 'user-1',
      email: 'danilo@keepvault.app',
      displayName: 'Danilo',
    );

    await tester.pumpWidget(
      KeepVaultApp(
        authRepository: LocalDemoAuthRepository(initialUser: user),
        notesRepository: InMemoryNotesRepository(seedDemoData: true),
        biometricService: bio,
        preferencesStore: MemoryPreferencesStore(),
        notesCache: MemoryNotesCache(),
        autoPromptBiometricsOnLock: false,
      ),
    );
    await tester.pumpAndSettle();

    // Cold launch with persisted session starts locked behind biometric gate.
    expect(find.text('KeepVault bloqueado'), findsOneWidget);
    expect(find.text('Desbloquear com Impressão digital ou senha'), findsOneWidget);

    await tester.tap(find.text('Desbloquear com Impressão digital ou senha'));
    await tester.pumpAndSettle();

    expect(find.text('KeepVault bloqueado'), findsNothing);
    expect(find.text('Bem-vindo ao KeepVault'), findsOneWidget);

    // Quick-lock via Vault Seal icon in the search pill.
    await tester.tap(find.byTooltip('Trancar KeepVault agora'));
    await tester.pumpAndSettle();

    expect(find.text('KeepVault bloqueado'), findsOneWidget);
  });

  testWidgets('tapping a locked note requires biometrics before opening editor', (WidgetTester tester) async {
    final _TestBiometricService bio = _TestBiometricService(shouldSucceed: false);
    final MemoryPreferencesStore store = MemoryPreferencesStore();

    await tester.pumpWidget(
      KeepVaultApp(
        authRepository: LocalDemoAuthRepository(),
        notesRepository: InMemoryNotesRepository(seedDemoData: true),
        biometricService: bio,
        preferencesStore: store,
        notesCache: MemoryNotesCache(),
        autoPromptBiometricsOnLock: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Entrar no modo demonstração'));
    await tester.tap(find.text('Entrar no modo demonstração'));
    await tester.pumpAndSettle();

    // Tap locked note while biometrics fail -> must stay on home and show snackbar.
    await tester.tap(find.text('Códigos de recuperação'));
    await tester.pumpAndSettle();

    expect(bio.calls, 1);
    expect(find.text('Digital não reconhecida.'), findsOneWidget);
    expect(find.textContaining('cofre físico gaveta 2'), findsNothing);

    // Now allow biometrics to succeed -> editor opens with private content.
    bio.shouldSucceed = true;
    await tester.tap(find.text('Códigos de recuperação'));
    await tester.pumpAndSettle();

    expect(bio.calls, 2);
    expect(find.text('Protegida no cofre biométrico'), findsOneWidget);
    expect(find.textContaining('cofre físico gaveta 2'), findsOneWidget);
  });

  testWidgets('checklist item details render on card and can be edited in editor', (WidgetTester tester) async {
    final _TestBiometricService bio = _TestBiometricService(shouldSucceed: true);

    await tester.pumpWidget(
      KeepVaultApp(
        authRepository: LocalDemoAuthRepository(),
        notesRepository: InMemoryNotesRepository(seedDemoData: true),
        biometricService: bio,
        preferencesStore: MemoryPreferencesStore(),
        notesCache: MemoryNotesCache(),
        autoPromptBiometricsOnLock: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Entrar no modo demonstração'));
    await tester.tap(find.text('Entrar no modo demonstração'));
    await tester.pumpAndSettle();

    // Seeded checklist detail is previewed on the Keep card.
    expect(find.text('Torra média, pacote de 500g'), findsOneWidget);

    // Open checklist note and inspect the editable details field.
    await tester.tap(find.text('Compras da semana'));
    await tester.pumpAndSettle();

    expect(find.text('Torra média, pacote de 500g'), findsOneWidget);

    // Toggle details on an item without details yet ("Azeite extra virgem").
    final Finder addDetailButtons = find.byTooltip('Adicionar detalhes do item');
    expect(addDetailButtons, findsWidgets);
    await tester.tap(addDetailButtons.first);
    await tester.pumpAndSettle();

    expect(find.text('Mais detalhes sobre este item...'), findsWidgets);
  });
}
