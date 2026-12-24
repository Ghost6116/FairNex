import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';

/// Says that the sync stands as a test wants it, whatever the sync is really doing.
class FakeSyncStatus extends CurrentSyncStatus {
  FakeSyncStatus(this._first);

  final SyncStatus _first;

  @override
  SyncStatus build() => _first;

  /// The status from now on.
  void show(SyncStatus status) => state = status;
}
