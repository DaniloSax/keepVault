import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/app.dart';
import 'package:keep_vault/core/config/app_config.dart';
import 'package:keep_vault/data/repositories/auth_repository.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/biometric_service.dart';
import 'package:keep_vault/data/services/local_notes_cache.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final AuthRepository authRepository;
  final NotesRepository notesRepository;

  if (AppConfig.isSupabaseConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
    final SupabaseClient client = Supabase.instance.client;
    authRepository = SupabaseAuthRepository(client);
    notesRepository = SupabaseNotesRepository(client);
  } else {
    authRepository = LocalDemoAuthRepository();
    notesRepository = InMemoryNotesRepository(seedDemoData: true);
  }

  runApp(
    KeepVaultApp(
      authRepository: authRepository,
      notesRepository: notesRepository,
      biometricService: DeviceBiometricAuthService(),
      preferencesStore: FlutterSecurePreferencesStore(),
      notesCache: SharedPrefsNotesCache(),
    ),
  );
}
