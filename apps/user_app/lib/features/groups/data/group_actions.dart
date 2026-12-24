import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/sync/online_calls.dart';
import 'package:user_app/features/groups/data/group_repository.dart';
import 'package:user_app/features/groups/domain/group.dart';

part 'group_actions.g.dart';

/// What the server has to decide about a group. It needs a connection, and the group changes with the sync that
/// follows.
class GroupActions {
  const GroupActions(this._calls, this._groups);

  static const _notAMember = OnlineRefused('not_a_member');

  final OnlineCalls _calls;
  final GroupRepository _groups;

  /// Lets the person leave the group. It works only when [GroupDetails.leaveProblemOf] finds nothing.
  Future<OnlineResult> leave(String groupId) async {
    final group = await _groups.watch(groupId).first;
    if (group == null) return const OnlineDone();
    final me = group.members.singleWhere((member) => member.isMe);
    // Without the group, the person is out. It can also be the first answer that got lost.
    return _remove(groupId, me.id, alreadyDone: {_notAMember.key});
  }

  /// Removes somebody else from the group. Only the owner can do that, under the same conditions as [leave].
  Future<OnlineResult> removeMember(String groupId, String memberId) =>
      _remove(groupId, memberId);

  Future<OnlineResult> _remove(
    String groupId,
    String memberId, {
    Set<String> alreadyDone = const {},
  }) => _calls.call(
    'remove_group_member',
    {'group_id': groupId, 'id': memberId},
    alreadyDone: {OnlineRefused.gone, ...alreadyDone},
    check: () async {
      final group = await _groups.watch(groupId).first;
      if (group == null) return _notAMember;
      return switch (group.leaveProblemOf(memberId)) {
        null => null,
        LeaveProblem.loading => const OnlineNotReady(),
        LeaveProblem.unsavedChanges => const OnlineRefused(
          OnlineRefused.unsavedChanges,
        ),
        LeaveProblem.openBalance ||
        LeaveProblem.noBalance => const OnlineRefused('member_has_balance'),
      };
    },
  );

  /// Deletes the group for everybody, also with open balances. Only the owner can do that. The screen asks
  /// first.
  Future<OnlineResult> delete(String groupId) => _calls.call(
    'delete_group',
    {'group_id': groupId},
    alreadyDone: {_notAMember.key},
    check: () async => switch (await _groups.watch(groupId).first) {
      null => _notAMember,
      // The server does not have it. The way out is "Discard".
      GroupDetails(group: Group(isNew: true)) => const OnlineRefused(
        OnlineRefused.unsavedChanges,
      ),
      _ => null,
    },
  );

  /// Changes the currency of a group without expenses and payments, also of a hidden one. As long as the server
  /// does not have the group, that needs no connection.
  Future<OnlineResult> changeCurrency(String groupId, String currency) async {
    try {
      if (await _groups.changeCurrencyOfNew(groupId, currency)) {
        return const OnlineDone();
      }
    } on GroupException catch (error) {
      return switch (error.problem) {
        GroupProblem.hasAmounts => const OnlineRefused('currency_locked'),
        _ => _notAMember,
      };
    }
    return _calls.call('save_group', {
      'id': groupId,
      'default_currency': currency,
    });
  }
}

/// For the person who uses this device. Null when nobody does, or while the database opens.
@Riverpod(keepAlive: true)
GroupActions? groupActions(Ref ref) {
  final calls = ref.watch(onlineCallsProvider);
  final groups = ref.watch(groupRepositoryProvider);
  return calls == null || groups == null ? null : GroupActions(calls, groups);
}
