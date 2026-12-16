import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

  testWidgets('checklist item description opens in modal textarea and saves', (WidgetTester tester) async {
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

    // Description is NOT rendered inline on the checklist card label.
    expect(find.text('Torra média, pacote de 500g'), findsNothing);

    // Open checklist note.
    await tester.tap(find.text('Compras da semana'));
    await tester.pumpAndSettle();

    // Description is also NOT inline on the editor row until action button is tapped.
    expect(find.text('Torra média, pacote de 500g'), findsNothing);

    // Tap action button on the item that already has a description.
    final Finder viewDescBtn = find.byTooltip('Ver ou editar descrição do item');
    expect(viewDescBtn, findsOneWidget);
    await tester.tap(viewDescBtn);
    await tester.pumpAndSettle();

    expect(find.text('Descrição do item'), findsOneWidget);
    expect(find.text('Torra média, pacote de 500g'), findsOneWidget);

    // Edit description in modal textarea and save.
    await tester.enterText(
      find.byType(TextField).last,
      'Torra clara, 1kg moído na hora',
    );
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    // Reopen modal to confirm persisted value.
    await tester.tap(find.byTooltip('Ver ou editar descrição do item'));
    await tester.pumpAndSettle();
    expect(find.text('Torra clara, 1kg moído na hora'), findsOneWidget);
  });

  testWidgets('long-pressing a note allows moving it to labels from selection bar', (WidgetTester tester) async {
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

    // Long-press a note to enter multi-select mode.
    await tester.longPress(find.text('Compras da semana'));
    await tester.pumpAndSettle();

    // Tap "Mover para marcadores" in the contextual AppBar.
    final Finder moveLabelBtn = find.byTooltip('Mover para marcadores');
    expect(moveLabelBtn, findsOneWidget);
    await tester.tap(moveLabelBtn);
    await tester.pumpAndSettle();

    expect(find.text('Mover para marcadores'), findsOneWidget);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Trabalho'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();

    expect(find.text('Marcadores atualizados na nota.'), findsOneWidget);
  });
}
