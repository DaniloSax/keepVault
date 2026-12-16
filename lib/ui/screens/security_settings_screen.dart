import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/data/models/security_preferences.dart';
import 'package:keep_vault/data/services/biometric_service.dart';
import 'package:keep_vault/state/app_scope.dart';
import 'package:keep_vault/state/auth_controller.dart';
import 'package:keep_vault/state/notes_controller.dart';
import 'package:keep_vault/state/theme_controller.dart';
import 'package:keep_vault/state/vault_lock_controller.dart';

class SecuritySettingsScreen extends StatelessWidget {
  const SecuritySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final VaultLockController vault = scope.vault;
    final AuthController auth = scope.auth;
    final NotesController notes = scope.notes;
    final ThemeController themeCtrl = scope.theme;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[vault, auth, notes, themeCtrl]),
      builder: (BuildContext context, _) {
        final SecurityPreferences prefs = vault.preferences;
        final BiometricCapability cap = vault.capability;
        final String syncLabel = notes.lastSyncedAt != null
            ? 'Cache local atualizado às ${DateFormat('HH:mm').format(notes.lastSyncedAt!)}'
            : 'Cache local ativo';

        final double bottomInset = MediaQuery.paddingOf(context).bottom;

        return Scaffold(
          appBar: AppBar(title: const Text('Segurança e biometria')),
          body: ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, bottomInset + 40),
            children: <Widget>[
              _SectionTitle(title: 'Proteção biométrica'),
              Card(
                child: Column(
                  children: <Widget>[
                    ListTile(
                      leading: Icon(
                        cap.hasFace && !cap.hasFingerprint
                            ? Icons.face_rounded
                            : Icons.fingerprint_rounded,
                        color: cap.canAuthenticate
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      title: Text(cap.primaryMethodLabel),
                      subtitle: Text(
                        cap.availability == BiometricAvailability.available
                            ? 'Sensor biométrico pronto para proteger o KeepVault.'
                            : cap.isDeviceSupported
                            ? 'Credenciais do dispositivo disponíveis como proteção.'
                            : 'Cadastre uma digital nas configurações do aparelho.',
                      ),
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      value: prefs.biometricLockEnabled,
                      title: const Text('Exigir biometria ao abrir o app'),
                      subtitle: const Text(
                        'Solicita sua digital ao iniciar ou retomar o KeepVault.',
                      ),
                      onChanged: (bool value) {
                        vault.updatePreferences(
                          prefs.copyWith(biometricLockEnabled: value),
                        );
                      },
                    ),
                    const Divider(),
                    ListTile(
                      title: const Text('Tempo de bloqueio automático'),
                      subtitle: Text(prefs.timeoutLabel),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      enabled: prefs.biometricLockEnabled,
                      onTap: () => _pickTimeout(context, vault, prefs),
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      value: prefs.hideInAppSwitcher,
                      title: const Text('Ocultar no alternador de apps'),
                      subtitle: const Text(
                        'Bloqueia pré-visualizações e capturas de tela sensíveis.',
                      ),
                      onChanged: (bool value) {
                        vault.updatePreferences(
                          prefs.copyWith(hideInAppSwitcher: value),
                        );
                      },
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      value: prefs.allowDeviceCredentialFallback,
                      title: const Text('Permitir PIN ou senha do aparelho'),
                      subtitle: const Text(
                        'Alternativa caso o sensor de digital não reconheça.',
                      ),
                      onChanged: (bool value) {
                        vault.updatePreferences(
                          prefs.copyWith(allowDeviceCredentialFallback: value),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final BiometricAuthResult result =
                            await vault.testBiometrics();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              result.isSuccess
                                  ? 'Biometria validada com sucesso.'
                                  : (result.message ??
                                      'Validação biométrica não concluída.'),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: const Text('Testar digital'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        vault.lockNow();
                      },
                      icon: const Icon(Icons.lock_rounded),
                      label: const Text('Trancar agora'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _SectionTitle(title: 'Aparência'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: SegmentedButton<ThemeMode>(
                    segments: const <ButtonSegment<ThemeMode>>[
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.system,
                        label: Text('Sistema'),
                        icon: Icon(Icons.brightness_auto_outlined),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.light,
                        label: Text('Claro'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.dark,
                        label: Text('Escuro'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                    ],
                    selected: <ThemeMode>{themeCtrl.mode},
                    onSelectionChanged: (Set<ThemeMode> selection) {
                      if (selection.isNotEmpty) {
                        themeCtrl.setMode(selection.first);
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(title: 'Conta e sincronização'),
              Card(
                child: Column(
                  children: <Widget>[
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.onPrimaryContainer,
                        child: Text(auth.user?.initials ?? 'KV'),
                      ),
                      title: Text(auth.user?.email ?? ''),
                      subtitle: Text(
                        auth.isSupabaseBacked
                            ? 'Supabase (RLS ativo) • $syncLabel'
                            : 'Modo demonstração local • $syncLabel',
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: Icon(
                        Icons.logout_rounded,
                        color: scheme.error,
                      ),
                      title: Text(
                        'Sair da conta',
                        style: TextStyle(
                          color: scheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () async {
                        Navigator.of(context).pop();
                        await auth.signOut();
                        vault.onUserSignedOut();
                        scope.notes.clearUserData();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickTimeout(
    BuildContext context,
    VaultLockController vault,
    SecurityPreferences prefs,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Text(
                    'Tempo para bloqueio automático',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                for (final int seconds in SecurityPreferences.supportedTimeouts)
                  ListTile(
                    title: Text(
                      SecurityPreferences(lockTimeoutSeconds: seconds)
                          .timeoutLabel,
                    ),
                    trailing: prefs.lockTimeoutSeconds == seconds
                        ? Icon(
                            Icons.check_rounded,
                            color: Theme.of(sheetContext).colorScheme.primary,
                          )
                        : null,
                    onTap: () {
                      vault.updatePreferences(
                        prefs.copyWith(lockTimeoutSeconds: seconds),
                      );
                      Navigator.of(sheetContext).pop();
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
