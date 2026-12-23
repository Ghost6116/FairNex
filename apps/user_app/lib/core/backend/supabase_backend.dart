import 'package:http/http.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Connects the app to Supabase and restores the saved session.
///
/// Without a [sessionStorage] the session is saved like supabase_flutter does it by default.
Future<SupabaseClient> startSupabase({
  required String url,
  required String publishableKey,
  required Client httpClient,
  LocalStorage? sessionStorage,
}) async {
  final supabase = await Supabase.initialize(
    url: url,
    publishableKey: publishableKey,
    httpClient: httpClient,
    // The library would write the text of errors to the console.
    debug: false,
    // The only schema that the API shows. It holds the functions that the app may call, and no table.
    postgrestOptions: const PostgrestClientOptions(schema: 'api'),
    authOptions: FlutterAuthClientOptions(
      localStorage: sessionStorage,
      // A link could carry a ready-made session and sign somebody in to a stranger's account.
      detectSessionInUri: false,
    ),
  );
  return supabase.client;
}
