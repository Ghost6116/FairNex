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
