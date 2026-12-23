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
/// checks that for the connections of a Flutter app. Other builds may also use http, or no backend.
void checkSupabaseUrl(String url, {required bool isRelease}) {
  if (url.isEmpty && !isRelease) return;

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
    'SUPABASE_URL is missing or not allowed. A release build needs an https address. '
    'Pass it with --dart-define or --dart-define-from-file.',
  );
}
