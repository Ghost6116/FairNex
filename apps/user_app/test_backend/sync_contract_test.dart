// The contract of the sync against the real server on this computer: the functions in supabase/migrations.
// Run it with: bash scripts/test_backend.sh
import '../test/support/sync_api_contract.dart';
import 'support/local_backend.dart';
import 'support/real_server.dart';

void main() {
  allowLocalBackendOnly();
  syncApiContract(() async => RealServer());
}
