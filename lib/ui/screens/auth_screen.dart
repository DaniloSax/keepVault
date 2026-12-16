import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/state/app_scope.dart';
import 'package:keep_vault/state/auth_controller.dart';
import 'package:keep_vault/ui/widgets/vault_emblem.dart';

enum _AuthMode { signIn, signUp, reset }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  _AuthMode _mode = _AuthMode.signIn;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _switchMode(_AuthMode next, AuthController auth) {
    auth.clearMessages();
    setState(() {
      _mode = next;
    });
  }

  Future<void> _submit(AuthController auth) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    final String email = _emailController.text.trim();
    final String password = _passwordController.text;

    switch (_mode) {
      case _AuthMode.signIn:
        await auth.signIn(email: email, password: password);
        break;
      case _AuthMode.signUp:
        await auth.signUp(
          email: email,
          password: password,
          fullName: _nameController.text.trim(),
        );
        break;
      case _AuthMode.reset:
        await auth.sendPasswordReset(email);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final AuthController auth = scope.auth;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: auth,
      builder: (BuildContext context, _) {
        final String heading = switch (_mode) {
          _AuthMode.signIn => 'Entrar no KeepVault',
          _AuthMode.signUp => 'Criar conta protegida',
          _AuthMode.reset => 'Recuperar acesso',
        };

        final String subtitle = switch (_mode) {
          _AuthMode.signIn =>
            'Suas notas sincronizadas no Supabase com proteção biométrica do dispositivo.',
          _AuthMode.signUp =>
            'Crie sua conta para sincronizar notas e trancar registros no cofre.',
          _AuthMode.reset =>
            'Informe seu e-mail para receber o link de redefinição de senha.',
        };

        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 28,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: VaultEmblem(size: 56),
                      ),
                      const SizedBox(height: 20),
                      Text(heading, style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 8),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (!auth.isSupabaseBacked) ...<Widget>[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: scheme.primary.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Supabase não configurado via --dart-define. Você pode testar localmente em modo demonstração ou iniciar com SUPABASE_URL e SUPABASE_PUBLISHABLE_KEY.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      if (auth.errorMessage != null) ...<Widget>[
                        _StatusBanner(
                          message: auth.errorMessage!,
                          isError: true,
                        ),
                        const SizedBox(height: 16),
                      ] else if (auth.infoMessage != null) ...<Widget>[
                        _StatusBanner(
                          message: auth.infoMessage!,
                          isError: false,
                        ),
                        const SizedBox(height: 16),
                      ],
                      Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            if (_mode == _AuthMode.signUp) ...<Widget>[
                              TextFormField(
                                controller: _nameController,
                                textInputAction: TextInputAction.next,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'Nome',
                                  prefixIcon: Icon(Icons.person_outline_rounded),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: _mode == _AuthMode.reset
                                  ? TextInputAction.done
                                  : TextInputAction.next,
                              autofillHints: const <String>[AutofillHints.email],
                              decoration: const InputDecoration(
                                labelText: 'E-mail',
                                prefixIcon: Icon(Icons.mail_outline_rounded),
                              ),
                              validator: (String? value) {
                                final String trimmed = (value ?? '').trim();
                                if (trimmed.isEmpty || !trimmed.contains('@')) {
                                  return 'Informe um e-mail válido.';
                                }
                                return null;
                              },
                            ),
                            if (_mode != _AuthMode.reset) ...<Widget>[
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.done,
                                autofillHints: _mode == _AuthMode.signIn
                                    ? const <String>[AutofillHints.password]
                                    : const <String>[AutofillHints.newPassword],
                                onFieldSubmitted: (_) => _submit(auth),
                                decoration: InputDecoration(
                                  labelText: 'Senha',
                                  prefixIcon: const Icon(
                                    Icons.lock_outline_rounded,
                                  ),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? 'Mostrar senha'
                                        : 'Ocultar senha',
                                    onPressed: () {
                                      setState(() {
                                        _obscurePassword = !_obscurePassword;
                                      });
                                    },
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                validator: (String? value) {
                                  if ((value ?? '').length < 6) {
                                    return 'A senha deve ter pelo menos 6 caracteres.';
                                  }
                                  return null;
                                },
                              ),
                            ],
                            if (_mode == _AuthMode.signIn) ...<Widget>[
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: auth.isLoading
                                      ? null
                                      : () => _switchMode(_AuthMode.reset, auth),
                                  child: const Text('Esqueci minha senha'),
                                ),
                              ),
                            ] else
                              const SizedBox(height: 20),
                            FilledButton(
                              onPressed: auth.isLoading
                                  ? null
                                  : () => _submit(auth),
                              child: auth.isLoading
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: scheme.onPrimary,
                                      ),
                                    )
                                  : Text(
                                      switch (_mode) {
                                        _AuthMode.signIn => 'Entrar',
                                        _AuthMode.signUp => 'Criar conta',
                                        _AuthMode.reset => 'Enviar link',
                                      },
                                    ),
                            ),
                            if (!auth.isSupabaseBacked &&
                                _mode == _AuthMode.signIn) ...<Widget>[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: auth.isLoading
                                    ? null
                                    : () => auth.signIn(
                                        email: 'demo@keepvault.app',
                                        password: 'demo-password',
                                      ),
                                icon: const Icon(Icons.fingerprint_rounded),
                                label: const Text(
                                  'Entrar no modo demonstração',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text(
                            _mode == _AuthMode.signIn
                                ? 'Ainda não tem conta?'
                                : 'Já possui uma conta?',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton(
                            onPressed: auth.isLoading
                                ? null
                                : () => _switchMode(
                                    _mode == _AuthMode.signIn
                                        ? _AuthMode.signUp
                                        : _AuthMode.signIn,
                                    auth,
                                  ),
                            child: Text(
                              _mode == _AuthMode.signIn
                                  ? 'Criar conta'
                                  : 'Fazer login',
                            ),
                          ),
                        ],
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

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.message,
    required this.isError,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError ? scheme.errorContainer : scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            size: 18,
            color: isError ? scheme.onErrorContainer : scheme.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isError
                    ? scheme.onErrorContainer
                    : scheme.onTertiaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
