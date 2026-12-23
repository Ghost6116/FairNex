import 'support/fake_sync_server.dart';
import 'support/sync_api_contract.dart';

/// The fake server keeps the contract. The real one does the same in test_backend/.
void main() => syncApiContract(() async => _Server());

class _Server implements ContractServer {
  final _server = FakeSyncServer();
  var _people = 0;

  @override
  Future<ContractPerson> newPerson() async =>
      _Person(_server, 'person-${++_people}');

  @override
  Future<void> setStatus(String userId, String status) async =>
      _server.profileOf(userId)['status'] = status;

  @override
  Future<void> setWritesToday(String userId, int writes) async =>
      _server.writesToday[userId] = writes;

  @override
  Future<void> setEpoch(int epoch) async => _server.epoch = epoch;
}

class _Person implements ContractPerson {
  _Person(FakeSyncServer server, this.userId) : api = server.connect(userId);

  @override
  final String userId;

  @override
  final FakeSyncApi api;

  @override
  Future<void> signOut() async => api.signedIn = null;
}
