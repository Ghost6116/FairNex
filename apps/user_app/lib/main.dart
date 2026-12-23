import 'package:app_ui/app_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:http/http.dart' show Client;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:user_app/core/backend/backend_http_client.dart';
import 'package:user_app/core/backend/session_storage.dart';
import 'package:user_app/core/backend/supabase_backend.dart';
import 'package:user_app/core/config/app_config.dart';
import 'package:user_app/core/l10n/app_language.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/core/router/app_router.dart';
import 'package:user_app/core/start/start_problem_app.dart';
import 'package:user_app/features/auth/data/account_note_store.dart';
import 'package:user_app/features/auth/data/supabase_auth_repository.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';

void main() {
  checkSupabaseUrl(AppConfig.supabaseUrl, isRelease: kReleaseMode);
  checkSupabaseKey(AppConfig.supabaseAnonKey);
  // While developing, Flutter's own output with the whole message is more useful.
  if (kDebugMode) {
    startApp(openAuth);
  } else {
    runWithErrorLog(() => startApp(openAuth));
  }
}

/// Opens the sign-in and then shows the app, or a page that says why it cannot start.
///
/// Tests pass a sign-in without a backend and other [preferences].
Future<void> startApp(
  Future<AuthRepository> Function() openAuth, {
  SharedPreferencesAsync? preferences,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  Widget appOrProblem;
  Locale? chosenLanguage;
  try {
    final language = await LanguageStore.open(
      preferences ?? SharedPreferencesAsync(),
    );
    chosenLanguage = language.saved;
    final auth = await openAuth();
    appOrProblem = buildApp(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        languageStoreProvider.overrideWithValue(language),
      ],
    );
  } catch (error, stackTrace) {
    logProblem(
      'The app cannot start',
      code: '${error.runtimeType}',
      stackTrace: stackTrace,
    );
    appOrProblem = StartProblemApp(locale: chosenLanguage);
  }
  runApp(appOrProblem);
  // Otherwise screen readers get nothing on the web until someone finds a hidden button.
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();
}

/// The real sign-in: starts Supabase and finds out who uses this device.
///
/// Tests pass another [httpClient] and other [preferences].
Future<AuthRepository> openAuth({
  String url = AppConfig.supabaseUrl,
  String publishableKey = AppConfig.supabaseAnonKey,
  Client? httpClient,
  SharedPreferencesAsync? preferences,
}) async {
  final http = BackendHttpClient(httpClient ?? Client());
  final supabase = await startSupabase(
    url: url,
    publishableKey: publishableKey,
    httpClient: http,
    sessionStorage: sessionStorageFor(defaultTargetPlatform, isWeb: kIsWeb),
  );
  return SupabaseAuthRepository.open(
    auth: supabase.auth,
    endedSessions: http.endedSessions,
    notes: AccountNoteStore(preferences ?? SharedPreferencesAsync()),
    // There is no local data yet. The local database brings the real one.
    emptyLocalData: (userId) async {},
  );
}

/// The whole app. Tests replace parts of it with [overrides].
Widget buildApp({List<Override> overrides = const []}) =>
    ProviderScope(overrides: overrides, child: const FairNexApp());

/// The FairNex user app.
class FairNexApp extends ConsumerWidget {
  /// Creates the app.
  const FairNexApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    locale: ref.watch(appLanguageProvider),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: ref.watch(appRouterProvider),
  );
}
