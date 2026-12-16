# KeepVault

Fork mobile do Google Keep desenvolvido em **Flutter** (Android e iOS adaptativo), integrado ao **Supabase** (Auth, PostgreSQL com Row Level Security e Realtime) e protegido por **biometria do dispositivo** (impressão digital / Face ID / credencial do aparelho).

## Recursos Implementados

- **Autenticação Supabase:** cadastro, login, recuperação de senha, persistência de sessão e logout seguro.
- **Proteção Biométrica (`local_auth` + `flutter_secure_storage`):**
  - Bloqueio biométrico automático ao iniciar o app com sessão ativa ou ao retornar do segundo plano (tempo configurável: imediatamente, 30s, 1 min ou 5 min).
  - Suporte nativo a **impressão digital**, **Face ID / Touch ID** e fallback opcional para PIN/padrão/senha do aparelho.
  - Botão de bloqueio instantâneo (**Vault Seal**) diretamente na barra de busca superior.
  - Cortina de privacidade no alternador de apps + `FLAG_SECURE` no Android para bloquear capturas de tela sensíveis.
- **Notas Trancadas no Cofre:** qualquer nota pode ser marcada como trancada (`is_locked`), ocultando seu conteúdo na grade/busca atrás de uma máscara visual e exigindo biometria para abrir ou editar.
- **Experiência completa estilo Google Keep:**
  - Notas de texto e listas de seleção (checklists interativos com itens concluídos recolhíveis e conversão texto ↔ checklist).
  - Grade masonry responsiva (2/3/4 colunas) com alternância para visualização em lista.
  - 10 cores calibradas para tema Claro e Escuro.
  - Fixar notas (`Fixadas` / `Outras`), marcadores personalizados (criar, renomear, excluir e filtrar), seleção múltipla, busca instantânea com filtros, arquivo e lixeira com restauração e esvaziamento seguro.

## Configuração do Supabase

1. Crie um projeto no [Supabase](https://supabase.com).
2. Aplique a migration em `supabase/migrations/20261216000001_initial_keepvault_schema.sql` no **SQL Editor** do Supabase (ou via Supabase CLI: `supabase db push`).
   - Cria as tabelas `notes`, `note_checklist_items`, `labels`, `note_labels` e `user_security_preferences`.
   - Ativa **Row Level Security (RLS)** em todas as tabelas garantindo isolamento estrito por `auth.uid() = user_id`.
   - Cria a função RPC `empty_trash()` e habilita **Supabase Realtime**.
3. Copie `.env.example` como referência e rode o app passando `SUPABASE_URL` e `SUPABASE_PUBLISHABLE_KEY`:

```bash
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

> **Modo Demonstração Local:** caso o app seja iniciado sem `--dart-define`, ele exibe um aviso na tela de login e permite testar localmente toda a experiência e o bloqueio biométrico com dados de exemplo em memória.

## Configuração Nativa de Biometria

- **Android:** `AndroidManifest.xml` inclui `USE_BIOMETRIC` e `USE_FINGERPRINT`, e `MainActivity.kt` estende `FlutterFragmentActivity` (exigido pelo `local_auth`) além de expor o canal `io.keepvault/privacy` para `FLAG_SECURE`.
- **iOS:** `ios/Runner/Info.plist` inclui `NSFaceIDUsageDescription`.

## Qualidade e Testes

```bash
flutter analyze
flutter test
```
