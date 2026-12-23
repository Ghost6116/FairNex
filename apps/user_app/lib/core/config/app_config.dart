/// Settings that are fixed when the app is built, from `--dart-define-from-file`.
///
/// Everything here can be read by anyone who has the app, so never add a secret.
abstract final class AppConfig {
  /// The environment this build talks to, for example `dev` or `prod`.
  static const String environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'dev',
  );

  /// Address of the Supabase project.
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// The public Supabase key. The CLI calls it the publishable key.
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );
}

/// Stops the start of the app when [url] is no address that this build may talk to.
///
/// A release build needs https, except for a backend on the same device: neither Android nor iOS
/// checks that for the connections of a Flutter app. Other builds may also use http.
void checkSupabaseUrl(String url, {required bool isRelease}) {
  final uri = Uri.tryParse(url);
  final isAllowed =
      uri != null &&
      // Copied along by mistake, a space at the end would become a part of the host or path.
      !url.contains(RegExp(r'\s')) &&
      uri.host.isNotEmpty &&
      (uri.isScheme('https') ||
          uri.isScheme('http') &&
              (!isRelease ||
                  const ['localhost', '127.0.0.1'].contains(uri.host)));
  if (isAllowed) return;

  // Without the value: it could be the key, put into the wrong setting.
  throw StateError(
    'SUPABASE_URL is missing or not allowed. A release build needs an https address. $_howToSet',
  );
}

/// Stops the start of the app when the [key] is not a publishable one.
///
/// The secret key stands right next to it in Supabase, and it would open the whole database to everybody
/// who has the app.
void checkSupabaseKey(String key) {
  if (key.startsWith('sb_publishable_') && !key.contains(RegExp(r'\s'))) return;

  // Without the value: it could be the secret one.
  throw StateError(
    'SUPABASE_ANON_KEY is missing or not a publishable key (sb_publishable_...). $_howToSet',
  );
}

const _howToSet =
    'Copy config/dev.example.json to config/dev.json, fill it in, and start the app with '
    '--dart-define-from-file=../../config/dev.json. A test version for other people uses '
    'config/prod.json: see docs/HOSTED_TEST_SETUP.md.';
