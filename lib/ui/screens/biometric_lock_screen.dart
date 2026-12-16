import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/state/app_scope.dart';
import 'package:keep_vault/state/auth_controller.dart';
import 'package:keep_vault/state/vault_lock_controller.dart';
import 'package:keep_vault/ui/widgets/vault_emblem.dart';

class BiometricLockScreen extends StatefulWidget {
  const BiometricLockScreen({super.key, this.autoPrompt = true});

  final bool autoPrompt;

  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen> {
  bool _hasAutoPrompted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.autoPrompt && !_hasAutoPrompted) {
      _hasAutoPrompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppScope.of(context).vault.unlockApp();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final VaultLockController vault = scope.vault;
    final AuthController auth = scope.auth;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: vault,
      builder: (BuildContext context, _) {
        final String methodLabel = vault.capability.primaryMethodLabel;
        final IconData bioIcon = vault.capability.hasFace &&
                !vault.capability.hasFingerprint
            ? Icons.face_rounded
            : Icons.fingerprint_rounded;

        return Scaffold(
          backgroundColor: scheme.surface,
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Center(child: VaultEmblem(size: 72)),
                      const SizedBox(height: 24),
                      Text(
                        'KeepVault bloqueado',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        auth.user?.email ?? 'Cofre protegido',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 28),
                      if (vault.lastError != null) ...<Widget>[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            vault.lastError!,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],
                      FilledButton.icon(
                        onPressed: vault.isAuthenticating
                            ? null
                            : () => vault.unlockApp(),
                        icon: vault.isAuthenticating
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: scheme.onPrimary,
                                ),
                              )
                            : Icon(bioIcon),
                        label: Text(
                          vault.isAuthenticating
                              ? 'Verificando...'
                              : 'Desbloquear com $methodLabel',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: vault.isAuthenticating
                            ? null
                            : () async {
                                await auth.signOut();
                                vault.onUserSignedOut();
                                scope.notes.clearUserData();
                              },
                        child: const Text('Sair desta conta'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Covers sensitive notes when the app moves into the OS app switcher.
class PrivacyCurtainOverlay extends StatelessWidget {
  const PrivacyCurtainOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const VaultEmblem(size: 64),
            const SizedBox(height: 16),
            Text('KeepVault', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Conteúdo protegido',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
