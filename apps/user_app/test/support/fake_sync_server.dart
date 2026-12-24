import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:uuid/uuid.dart';

import 'fake_payload.dart';

/// Follows docs/SYNC_CONTRACT.md in the memory, like the functions in supabase/migrations.
/// `sync_api_contract.dart` compares the two.
///
/// It is written from the contract and never from the code of the app, so a wrong idea in the app does not
/// come back here. Ids of people have to be uuids as soon as they become friends.
class FakeSyncServer {
  var _data = _Data();

  /// It changes when the data comes from a backup.
  int epoch = 1;

  /// The changes of today, by person.
  final writesToday = <String, int>{};

  /// The new friend requests of today, by person.
  final friendRequestsToday = <String, int>{};

  /// How many friends a person has added to groups today.
  final peopleAddedToday = <String, int>{};

  /// Every change that has reached the server, also the refused ones.
  final requests = <SyncRequest>[];

  /// When set, every request waits for it, like for a slow server.
  Future<void>? answer;

  /// When set, every request fails with it.
  SyncProblem? problem;

  /// Whether the server accepts no change, whatever is in it. Everything else works.
  bool refusesChanges = false;

  /// The most expenses and payments in one page that an app gets. The real apps ask for 100. With a small
  /// number, a test needs only a few rows for many pages.
  int pageSize = 100;

  /// The time of the server: one second later with every write.
  var _seconds = 0;
  String get _now => DateTime.utc(2026, 12, 23, 10)
      .add(Duration(seconds: _seconds))
      .toIso8601String()
      .replaceFirst(RegExp(r'\.\d+Z$'), '.000000+00:00');

  // What a test can do from outside. ------------------------------------------------------------------

  /// The app of [userId], who is signed in there.
  FakeSyncApi connect(String userId) => FakeSyncApi._(this, userId);

  /// Puts this server into an app.
  Override get override =>
      syncApiProvider.overrideWith((ref, userId) => connect(userId));

  /// The profile of [userId]. It exists as soon as somebody asks for it.
  Json profileOf(String userId) => _data.profiles[userId] ??= {
    'id': userId,
    'display_name': null,
    'avatar_path': null,
    'default_currency': null,
    'locale': null,
    'status': 'active',
  };

  /// Fills in the profile of [userId], as if they had done it on another device.
  void setUpProfile(String userId, {String name = 'Mara'}) =>
      profileOf(userId)
          .addAll({'display_name': name, 'default_currency': 'EUR'});

  /// The address of [userId], which is confirmed.
  String emailOf(String userId) =>
      _data.emails[userId] ??= '$userId@example.com'.toLowerCase();

  void setEmail(String userId, String email) => _data.emails[userId] = email;

  /// Makes two people friends, as if one had asked and the other had accepted. Returns the id of their
  /// friendship.
  String befriend(String asking, String accepting) {
    _seconds++;
    final request = _addRequest(asking, emailOf(accepting));
    _accept(request, accepting);
    return request.id;
  }

  /// What the database does when somebody deletes the account.
  void deleteAccount(String userId) {
    _seconds++;
    for (final friendship in _data.friendships.values) {
      final isTheirs =
          friendship['user_id'] == userId || friendship['friend_id'] == userId;
      if (isTheirs && !friendship.isDeleted) _end(friendship);
    }
    profileOf(userId).addAll({
      'display_name': null,
      'avatar_path': null,
      'default_currency': null,
      'locale': null,
      'status': 'deleted',
    });
    _data.declined.removeWhere(
      (pair) => pair.asking == userId || pair.declining == userId,
    );
    for (final member in _membershipsOf(userId)) {
      final group = _data.groups[member['group_id']]!;
      member['left_name'] = null;
      member['rev'] = _touch(group);
      if (member['role'] == 'owner') _passOn(group, member);
    }
  }

  /// What the database does with the requests of [userId] after 90 days.
  void forgetRequestsOf(String userId) {
    _data.answers.removeWhere((key, _) => key.user == userId);
    _data.counters.removeWhere((key, _) => key.user == userId);
  }

  /// What the nightly jobs do when everything that is here now is older than 90 days.
  void cleanUp() {
    bool isDeletedAccount(Object? user) =>
        user is String && profileOf(user)['status'] == 'deleted';
    _data.friendships.removeWhere(
      (_, row) =>
          row['status'] == 'pending' ||
          isDeletedAccount(row['user_id']) ||
          isDeletedAccount(row['friend_id']),
    );

    bool isGone(Json group) {
      final isHidden = group['type'] == 'direct';
      if (group.isDeleted && !isHidden) return true;
      final members = _membersOf(group.id);
      if (!members.any((member) => isDeletedAccount(member['user_id']))) {
        return false;
      }
      return group.isDeleted ||
          !members.any(
            (member) =>
                member['user_id'] != null &&
                !member.isDeleted &&
                !isDeletedAccount(member['user_id']),
          );
    }

    final gone = {
      for (final group in _data.groups.values)
        if (isGone(group)) group.id,
    };
    // Nobody can send a hidden group, so the server does not have to remember it.
    _data.removedGroups.addAll(
      gone.where((id) => _data.groups[id]!['type'] != 'direct'),
    );
    _data.groups.removeWhere((id, _) => gone.contains(id));
    for (final table in [_data.members, _data.expenses, _data.settlements]) {
      table.removeWhere((_, row) => gone.contains(row['group_id']));
    }
  }

  /// Saves everything and returns what brings it back, like a restored backup of the real database.
  void Function() backup() {
    final saved = _data.copy();
    return () {
      _data = saved.copy();
      epoch++;
    };
  }

  /// What every member of a group gets back (above 0) or owes, by member id, also of people who left.
  Map<String, int> balancesOf(String groupId) => {
    for (final member in _membersOf(groupId)) member.id: _netOf(member),
  };

  // Reading. ------------------------------------------------------------------------------------------

  Json _overview(String user) {
    final isActive = profileOf(user)['status'] == 'active';
    final friendships = _data.friendships.values.where(
      (friendship) => isActive && !friendship.isDeleted,
    );
    return {
      'epoch': epoch,
      'me': profileOf(user),
      'groups': [
        for (final member in _membershipsOf(user))
          if (isActive && !member.isDeleted)
            if (_data.groups[member['group_id']] case final group?
                when !group.isDeleted)
              {'id': group.id, 'rev': group['rev']},
      ],
      'friends': [
        for (final friendship in friendships)
          if (_friendIn(friendship, user) case final friend?)
            {
              'id': friendship.id,
              'user_id': friend,
              'name': profileOf(friend)['display_name'],
              'avatar_path': _pictureOf(friend),
              'direct_group_id': friendship['direct_group_id'],
            },
      ],
      'outgoing_requests': [
        for (final request in friendships)
          if (request['user_id'] == user && request['status'] == 'pending')
            {
              'id': request.id,
              'email': request['invited_email'],
              'created_at': request['created_at'],
            },
      ],
      'incoming_requests': [
        for (final request in friendships)
          if (_canAnswer(request, user) && !_hasDeclined(request, user))
            {
              'id': request.id,
              'user_id': request['user_id'],
              'name': profileOf(request.text('user_id'))['display_name'],
              'avatar_path': profileOf(request.text('user_id'))['avatar_path'],
              'created_at': request['created_at'],
            },
      ],
    };
  }

  /// The answer of `sync_group`, as [userId] gets it.
  Json? pageOf(String userId, String groupId, {int? after, int? limit}) {
    final group = _groupFor(userId, groupId);
    if (group == null || profileOf(userId)['status'] != 'active') return null;
    final from = after == null || after < 0 ? 0 : after;
    final size = (limit ?? 100).clamp(1, 100);

    List<Json> changed(Map<String, Json> table) => [
      for (final row in table.values)
        if (row['group_id'] == groupId && row.rev > from) row,
    ]..sort((a, b) => a.rev.compareTo(b.rev));
    final expenses = changed(_data.expenses);
    final settlements = changed(_data.settlements);
    final numbers = [
      for (final row in expenses.followedBy(settlements)) row.rev,
    ]..sort();
    // A page never ends in the middle of a number.
    final last = numbers.length > size ? numbers[size - 1] : group.rev;
    List<Json> onPage(List<Json> rows) => [
      for (final row in rows)
        if (row.rev <= last) {...row}..remove('group_id'),
    ];

    return {
      'group': {...group}..remove('deleted_at'),
      'members': [
        for (final member in _membersOf(groupId))
          {
            'id': member.id,
            'user_id': member['user_id'],
            'name': _nameOf(member),
            'avatar_path': member['user_id'] == null || member.isDeleted
                ? null
                : _pictureOf(member.text('user_id')),
            'role': member['role'],
            'rev': member['rev'],
            'deleted_at': member['deleted_at'],
          },
      ],
      'expenses': onPage(expenses),
      'settlements': onPage(settlements),
      'next_after': last,
      'has_more': numbers.any((number) => number > last),
    };
  }

  /// What others see. An account that is not active has no picture.
  Object? _pictureOf(String user) => profileOf(user)['status'] == 'active'
      ? profileOf(user)['avatar_path']
      : null;

  Object? _nameOf(Json member) => switch (member['user_id']) {
    null => member['placeholder_name'],
    _ when member.isDeleted => member['left_name'],
    final String user => profileOf(user)['display_name'],
    _ => throw StateError('Not a member: $member'),
  };

  // The steps of every write. -------------------------------------------------------------------------

  late final _functions = <String, _Write Function(String, FakePayload)>{
    'save_profile': _saveProfile,
    'save_group': _saveGroup,
    'save_group_member': _saveMember,
    'save_expense': _saveExpense,
    'add_settlement': _addSettlement,
    'remove_group_member': _removeMember,
    'delete_group': _deleteGroup,
    'request_friend': _requestFriend,
    'answer_friend_request': _answerRequest,
    'remove_friend': _removeFriend,
  };

  Json _save(String user, SyncRequest request) {
    requests.add(request);
    final function = _functions[request.function];
    if (function == null) {
      throw SyncFailure.ofServer('PGRST202', 'No such function');
    }
    if (![request.opId, request.deviceId].every(FakePayload.isUuid)) {
      throw _notAUuid;
    }

    if (profileOf(user)['status'] != 'active') _refuse('account_disabled');
    if (request.seq < 0 ||
        utf8.encode(jsonEncode(request.payload)).length >= 65536 ||
        refusesChanges) {
      throw FakePayload.invalid;
    }
    final operation = (user: user, op: request.opId);
    if (_data.answers[operation] case final answer?) return answer;
    if ((writesToday[user] ?? 0) >= _writesPerDay) _refuse('daily_limit');

    // An error undoes everything. So every function changes something only after its last check, and what
    // counts the request comes after the function.
    _seconds++;
    final write = function(user, FakePayload(request.payload));
    final counter = (user: user, device: request.deviceId, row: write.counter);
    final isLate =
        write.counter != null && request.seq < (_data.counters[counter] ?? 0);
    final status = isLate ? 'stale' : write.run();
    if (!isLate && write.counter != null) _data.counters[counter] = request.seq;
    writesToday[user] = (writesToday[user] ?? 0) + 1;
    return _data.answers[operation] = {'status': status, 'rev': write.rev()};
  }

  /// The group in [payload] with the key `group_id`, where [user] has to be an active member.
  Json _groupIn(FakePayload payload, String user) =>
      _groupFor(user, payload.uuid('group_id')) ?? _refuse('not_a_member');

  static const _writesPerDay = 2000;

  /// Counts a request of [user] that is as much work as many as [extra] more. It is the last check.
  void _countExtra(String user, int extra) {
    final writes = (writesToday[user] ?? 0) + extra;
    if (writes >= _writesPerDay) _refuse('daily_limit');
    writesToday[user] = writes;
  }

  /// The next number of [group].
  int _touch(Json group) => group['rev'] = group.rev + 1;

  // The profile. --------------------------------------------------------------------------------------

  _Write _saveProfile(String user, FakePayload p) => (
    counter: user,
    rev: () => null,
    run: () {
      p.allowOnly({
        'display_name',
        'default_currency',
        'locale',
        'avatar_path',
      });
      final changes = {
        if (p.has('display_name')) 'display_name': p.line('display_name', 50),
        if (p.has('default_currency'))
          'default_currency': p.code('default_currency'),
        if (p.has('locale'))
          'locale': p['locale'] == null ? null : p.locale('locale'),
        if (p.has('avatar_path'))
          'avatar_path': p['avatar_path'] == null
              ? null
              : p.picture('avatar_path', user),
      };
      final profile = profileOf(user);
      // What the others see of this person.
      final looksNew = [
        'display_name',
        'avatar_path',
      ].any((key) => changes.containsKey(key) && changes[key] != profile[key]);
      if (looksNew) {
        final memberships = [
          for (final member in _membershipsOf(user))
            if (_groupFor(user, member.text('group_id')) != null) member,
        ];
        _countExtra(user, min(memberships.length, 200));
        for (final member in memberships) {
          member['rev'] = _touch(_data.groups[member['group_id']]!);
        }
      }
      profile.addAll(changes);
      return 'ok';
    },
  );

  // Groups and members. -------------------------------------------------------------------------------

  static const _groupValues = {
    'name',
    'type',
    'default_currency',
    'simplify_debts',
  };

  _Write _saveGroup(String user, FakePayload p) {
    final id = p.uuid('id');
    final stored = _groupFor(user, id);
    if (stored == null &&
        (_data.groups.containsKey(id) ||
            _data.removedGroups.contains(id) ||
            !_isRandom(p, 'id'))) {
      _refuse('not_a_member');
    }
    return (
      counter: id,
      rev: () => _data.groups[id]?.rev,
      run: () {
        p.allowOnly({
          'id',
          if (stored?['type'] == 'direct')
            'default_currency'
          else
            ..._groupValues,
        });
        final group = {
          'name': _valueOf(p, 'name', stored, (key) => p.line(key, 80)),
          'type': _valueOf(
            p,
            'type',
            stored,
            (key) => p.oneOf(key, const {'trip', 'home', 'couple', 'other'}),
          ),
          'default_currency': _valueOf(p, 'default_currency', stored, p.code),
          'simplify_debts': p.has('simplify_debts')
              ? p.flag('simplify_debts')
              : stored?['simplify_debts'] ?? false,
        };
        if (stored == null) {
          if (_groupCountOf(user) >= 500) _refuse('too_many_groups');
          _data.groups[id] = _newGroup(id, group, createdBy: user);
          _addMember(id, 1, user: user, role: 'owner');
          return 'ok';
        }
        if (group['default_currency'] != stored['default_currency'] &&
            _hasAmounts(id)) {
          _refuse('currency_locked');
        }
        if (group.entries.any((value) => stored[value.key] != value.value)) {
          stored.addAll({...group, 'updated_at': _now});
        }
        _touch(stored);
        return 'ok';
      },
    );
  }

  Json _newGroup(String id, Json values, {required String createdBy}) => {
    'id': id,
    ...values,
    'created_by': createdBy,
    'created_at': _now,
    'updated_at': _now,
    'rev': 1,
    'deleted_at': null,
  };

  /// Whether amounts in the currency of the group exist, so that it cannot change any more.
  bool _hasAmounts(String groupId) =>
      _data.settlements.values.any((row) => row['group_id'] == groupId) ||
      _data.expenses.values.any(
        (row) => row['group_id'] == groupId && !row.isDeleted,
      );

  _Write _saveMember(String user, FakePayload p) {
    final id = p.uuid('id');
    final group = _groupIn(p, user);
    return (
      counter: id,
      rev: () => _data.members[id]?.rev,
      run: () {
        p.allowOnly({'group_id', 'id', 'user_id', 'placeholder_name'});
        final stored = _data.members[id];
        final isPerson = p.has('user_id');
        if (isPerson == p.has('placeholder_name') ||
            group['type'] == 'direct' ||
            (stored != null &&
                (stored['group_id'] != group.id ||
                    isPerson != (stored['user_id'] != null)))) {
          throw FakePayload.invalid;
        }

        if (!isPerson) {
          p.randomId('id');
          final name = p.line('placeholder_name', 50);
          if (stored == null || stored.isDeleted) {
            _checkRoom(group, isNew: stored == null);
          }
          if (stored == null) {
            _addMember(group.id, _touch(group), id: id, placeholder: name);
          } else {
            stored.addAll({
              'placeholder_name': name,
              'deleted_at': null,
              'rev': _touch(group),
            });
          }
          return 'ok';
        }

        final person = p.uuid('user_id');
        if (id != _memberId(group.id, person)) throw FakePayload.invalid;
        if (stored != null && !stored.isDeleted) return 'ok';
        if (!_areFriends(user, person)) _refuse('not_a_friend');
        _checkRoom(group, isNew: stored == null);
        if (_groupCountOf(person) >= 400) _refuse('too_many_groups');
        final count = (peopleAddedToday[user] ?? 0) + 1;
        if (count > 100) _refuse('daily_limit');
        peopleAddedToday[user] = count;
        if (stored == null) {
          _addMember(group.id, _touch(group), user: person);
        } else {
          stored.addAll({
            'role': 'member',
            'left_name': null,
            'joined_at': _now,
            'deleted_at': null,
            'rev': _touch(group),
          });
        }
        return 'ok';
      },
    );
  }

  /// Whether one more can come in. [isNew]: they were never in the group before.
  void _checkRoom(Json group, {required bool isNew}) {
    final all = _membersOf(group.id);
    final active = all.where((member) => !member.isDeleted);
    if (active.length >= 100 || isNew && all.length >= 500) {
      _refuse('group_full');
    }
  }

  /// In how many groups [user] is active. Hidden ones do not count.
  int _groupCountOf(String user) => _membershipsOf(user)
      .where((member) => _groupFor(user, member.text('group_id')) != null)
      .where((member) => _data.groups[member['group_id']]!['type'] != 'direct')
      .length;

  /// Adds a person with the id [user], or somebody without an account with the name [placeholder].
  void _addMember(
    String groupId,
    int rev, {
    String? id,
    String? user,
    String? placeholder,
    String role = 'member',
  }) {
    final memberId = id ?? _memberId(groupId, user!);
    _data.members[memberId] = {
      'id': memberId,
      'group_id': groupId,
      'user_id': user,
      'placeholder_name': placeholder,
      'left_name': null,
      'role': role,
      'joined_at': _now,
      'rev': rev,
      'deleted_at': null,
    };
  }

  _Write _removeMember(String user, FakePayload p) {
    final id = p.uuid('id');
    final group = _groupIn(p, user);
    return (
      counter: id,
      rev: () => _data.members[id]?.rev,
      run: () {
        p.allowOnly({'group_id', 'id'});
        if (group['type'] == 'direct') throw FakePayload.invalid;
        final member = _data.members[id];
        if (member == null || member['group_id'] != group.id) {
          _refuse('member_not_found');
        }
        if (member.isDeleted) return 'gone';
        if (member['user_id'] != user) _checkOwner(user, group);
        if (_netOf(member) != 0) _refuse('member_has_balance');

        member.addAll({
          'left_name': member['user_id'] == null ? null : _nameOf(member),
          'deleted_at': _now,
          'rev': _touch(group),
        });
        if (member['role'] == 'owner') _passOn(group, member);
        return 'ok';
      },
    );
  }

  void _checkOwner(String user, Json group) {
    if (_data.members[_memberId(group.id, user)]!['role'] != 'owner') {
      _refuse('not_owner');
    }
  }

  /// Finds the next owner of [group] in the place of [owner]. Without anybody left, the group is deleted.
  void _passOn(Json group, Json owner) {
    owner['role'] = 'member';
    final others = [
      for (final member in _membersOf(group.id))
        if (member['user_id'] case final String user
            when member.id != owner.id &&
                !member.isDeleted &&
                profileOf(user)['status'] != 'deleted')
          member,
    ];
    if (others.isEmpty) {
      group['deleted_at'] ??= _now;
      return;
    }
    // They are sorted by id, which decides when two have joined at the same time.
    final next = others.reduce(
      (a, b) => b.text('joined_at').compareTo(a.text('joined_at')) < 0 ? b : a,
    );
    next.addAll({'role': 'owner', 'rev': group['rev']});
  }

  _Write _deleteGroup(String user, FakePayload p) {
    final group = _groupIn(p, user);
    return (
      counter: group.id,
      rev: () => group.rev,
      run: () {
        p.allowOnly({'group_id'});
        if (group['type'] == 'direct') throw FakePayload.invalid;
        _checkOwner(user, group);
        _touch(group);
        group['deleted_at'] = _now;
        return 'ok';
      },
    );
  }

  // Expenses and payments. ----------------------------------------------------------------------------

  _Write _saveExpense(String user, FakePayload p) {
    final id = p.uuid('id');
    final group = _groupIn(p, user);
    return (
      counter: id,
      rev: () => _data.expenses[id]?.rev,
      run: () {
        final stored = _data.expenses[id];
        if (stored != null) {
          if (stored['group_id'] != group.id) throw FakePayload.invalid;
          if (stored.isDeleted) return 'gone';
          if (p['deleted'] == true) {
            if (_hasSomebodyWhoLeft(stored)) _refuse('member_left');
            stored.addAll({
              'updated_by': user,
              'updated_at': _now,
              'deleted_at': _now,
              'rev': _touch(group),
            });
            return 'ok';
          }
        }

        final content = _contentOf(p, stored);
        final isDeleted = p.has('deleted') && p.flag('deleted');
        if (!isDeleted && content['currency'] != group['default_currency']) {
          _refuse('currency_mismatch');
        }
        if (_peopleIn(content)
            .any((member) => _data.members[member]?['group_id'] != group.id)) {
          _refuse('member_not_found');
        }
        if (!isDeleted &&
            (_hasSomebodyWhoLeft(content) ||
                stored != null && _hasSomebodyWhoLeft(stored)) &&
            (stored == null || _amountsOf(content) != _amountsOf(stored))) {
          _refuse('member_left');
        }
        final total = content['total_minor'];
        if (_sumOf(content.rows('payers'), 'paid_minor') != total ||
            _sumOf(content.rows('splits'), 'owed_minor') != total) {
          _refuse('sums_do_not_match');
        }
        _countExtra(user, utf8.encode(jsonEncode(content)).length ~/ 4096);

        _data.expenses[id] = {
          'id': id,
          'group_id': group.id,
          ...content,
          'created_by': stored?['created_by'] ?? user,
          'updated_by': user,
          'created_at': stored?['created_at'] ?? _now,
          'updated_at': _now,
          'deleted_at': isDeleted ? _now : null,
          'rev': _touch(group),
        };
        return 'ok';
      },
    );
  }

  static const _methods = {
    'equal',
    'exact',
    'percent',
    'shares',
    'adjustment',
    'itemized',
  };

  /// The expense as it would be after [p], once its form is right.
  Json _contentOf(FakePayload p, Json? stored) {
    p.allowOnly(const {
      'id',
      'group_id',
      'description',
      'total_minor',
      'currency',
      'split_method',
      'expense_date',
      'payers',
      'splits',
      'items',
      'deleted',
    });
    // The server itself can make expenses with other ids, and everybody can change those.
    if (stored == null) p.randomId('id');
    final method = _valueOf(
      p,
      'split_method',
      stored,
      (key) => p.oneOf(key, _methods),
    );
    final List<Json> items;
    if (p.has('items')) {
      items = [
        for (final (index, item) in p.objects('items', min: 0).indexed)
          _itemOf(item, position: index + 1),
      ];
    } else {
      items = method == 'itemized'
          ? stored?.rows('items') ?? const []
          : const [];
    }
    final content = {
      'description': _valueOf(
        p,
        'description',
        stored,
        (key) => p.line(key, 200),
      ),
      'total_minor': _valueOf(p, 'total_minor', stored, p.amount),
      'currency': _valueOf(p, 'currency', stored, p.code),
      'split_method': method,
      'expense_date': _valueOf(p, 'expense_date', stored, p.day),
      'payers': _valueOf(p, 'payers', stored, (key) => _payersOf(p, key)),
      'splits': _valueOf(p, 'splits', stored, (key) => _splitsOf(p, key)),
      'items': items,
    };
    _checkSplit(content);
    return content;
  }

  static List<Json> _payersOf(FakePayload p, String key) => _byMember([
    for (final payer in p.objects(key))
      {
        'member_id': (payer..allowOnly({'member_id', 'paid_minor'})).uuid(
          'member_id',
        ),
        'paid_minor': payer.amount('paid_minor', min: 0),
      },
  ]);

  static const _maxWeight = 1000000000000;

  static List<Json> _splitsOf(FakePayload p, String key) => _byMember([
    for (final split in p.objects(key))
      {
        'member_id': (split..allowOnly({'member_id', 'owed_minor', 'weight'}))
            .uuid('member_id'),
        'owed_minor': split.amount('owed_minor', min: 0),
        'weight': split.amountOrNull(
          'weight',
          min: -_maxWeight,
          max: _maxWeight,
        ),
      },
  ]);

  static Json _itemOf(FakePayload item, {required int position}) {
    item.allowOnly({'label', 'amount_minor', 'member_ids'});
    return {
      'position': position,
      'label': item.line('label', 100),
      'amount_minor': item.amount('amount_minor'),
      'member_ids': item.uuids('member_ids').toList()..sort(),
    };
  }

  /// Sorts [rows] by member. Nobody may be there twice.
  static List<Json> _byMember(List<Json> rows) {
    if ({for (final row in rows) row['member_id']}.length != rows.length) {
      throw FakePayload.invalid;
    }
    return rows
      ..sort((a, b) => a.text('member_id').compareTo(b.text('member_id')));
  }

  /// The rules for weights and items in section 6 of the contract.
  static void _checkSplit(Json content) {
    final weights = [
      for (final split in content.rows('splits')) split['weight'] as int?,
    ];
    final items = content.rows('items');
    final given = weights.nonNulls;
    final sum = given.fold(0, (sum, weight) => sum + weight);
    final method = content['split_method'];

    final areWeightsRight = switch (method) {
      'percent' =>
        given.length == weights.length &&
            given.every((weight) => weight >= 0 && weight <= 10000) &&
            sum == 10000,
      'shares' =>
        given.length == weights.length &&
            given.every((weight) => weight >= 0 && weight <= 1000000) &&
            sum > 0,
      'adjustment' =>
        given.length == weights.length && sum <= content.number('total_minor'),
      _ => given.isEmpty,
    };
    final sharing = {for (final item in items) ...item.texts('member_ids')};
    final splitting = {
      for (final split in content.rows('splits')) split.text('member_id'),
    };
    final areItemsRight = method == 'itemized'
        ? sharing.length == splitting.length && sharing.containsAll(splitting)
        : items.isEmpty;
    if (!areWeightsRight || !areItemsRight) throw FakePayload.invalid;
  }

  static int _sumOf(List<Json> rows, String key) =>
      rows.fold(0, (sum, row) => sum + row.number(key));

  static Set<String> _peopleIn(Json expense) => {
    for (final list in ['payers', 'splits'])
      for (final row in expense.rows(list)) row.text('member_id'),
  };

  bool _hasSomebodyWhoLeft(Json expense) =>
      _peopleIn(expense).any((member) => _data.members[member]!.isDeleted);

  /// Everything of an expense that must stay when somebody in it has left.
  static String _amountsOf(Json expense) => jsonEncode([
    for (final key in [
      'total_minor',
      'currency',
      'split_method',
      'payers',
      'splits',
      'items',
    ])
      expense[key],
  ]);

  _Write _addSettlement(String user, FakePayload p) {
    final id = p.uuid('id');
    final group = _groupIn(p, user);
    return (
      counter: id,
      rev: () => _data.settlements[id]?.rev,
      run: () {
        if (_data.settlements[id] case final stored?) {
          return stored['group_id'] == group.id
              ? 'ok'
              : throw FakePayload.invalid;
        }
        final values = p.has('reverses_id')
            ? _undoIn(p, group)
            : _paymentIn(p, group);
        _data.settlements[id] = {
          'id': id,
          'group_id': group.id,
          ...values,
          'created_by': user,
          'created_at': _now,
          'rev': _touch(group),
        };
        return 'ok';
      },
    );
  }

  Json _paymentIn(FakePayload p, Json group) {
    p
      ..allowOnly(const {
        'id',
        'group_id',
        'from_member',
        'to_member',
        'amount_minor',
        'currency',
        'method',
        'note',
        'settled_on',
      })
      ..randomId('id');
    final payment = {
      'from_member': p.uuid('from_member'),
      'to_member': p.uuid('to_member'),
      'amount_minor': p.amount('amount_minor'),
      'currency': p.code('currency'),
      'method': p.oneOf('method', const {
        'cash',
        'upi',
        'bank',
        'paypal',
        'other',
      }),
      'note': p['note'] == null ? null : p.line('note', 200),
      'settled_on': p.day('settled_on'),
      'reverses_id': null,
    };
    if (payment['from_member'] == payment['to_member']) {
      throw FakePayload.invalid;
    }
    if (payment['currency'] != group['default_currency']) {
      _refuse('currency_mismatch');
    }
    final people = [
      _data.members[payment['from_member']],
      _data.members[payment['to_member']],
    ];
    if (people.any((member) => member?['group_id'] != group.id)) {
      _refuse('member_not_found');
    }
    if (people.any((member) => member!.isDeleted)) _refuse('member_left');
    return payment;
  }

  /// The payment that undoes another one.
  Json _undoIn(FakePayload p, Json group) {
    p.allowOnly(const {'id', 'group_id', 'reverses_id'});
    final paymentId = p.uuid('reverses_id');
    final payment = _data.settlements[paymentId];
    if (payment == null || payment['group_id'] != group.id) {
      _refuse('payment_not_found');
    }
    if (payment['reverses_id'] != null ||
        p['id'] != const Uuid().v5(paymentId, 'reversal')) {
      throw FakePayload.invalid;
    }
    final from = payment.text('to_member');
    final to = payment.text('from_member');
    if ([from, to].any((member) => _data.members[member]!.isDeleted)) {
      _refuse('member_left');
    }
    return {
      'from_member': from,
      'to_member': to,
      'amount_minor': payment['amount_minor'],
      'currency': payment['currency'],
      'method': payment['method'],
      'note': null,
      'settled_on': payment['settled_on'],
      'reverses_id': paymentId,
    };
  }

  /// What [member] gets back (above 0) or owes.
  int _netOf(Json member) {
    var net = 0;
    for (final expense in _data.expenses.values) {
      if (expense['group_id'] != member['group_id'] || expense.isDeleted) {
        continue;
      }
      for (final payer in expense.rows('payers')) {
        if (payer['member_id'] == member.id) net += payer.number('paid_minor');
      }
      for (final split in expense.rows('splits')) {
        if (split['member_id'] == member.id) net -= split.number('owed_minor');
      }
    }
    for (final payment in _data.settlements.values) {
      if (payment['from_member'] == member.id) {
        net += payment.number('amount_minor');
      }
      if (payment['to_member'] == member.id) {
        net -= payment.number('amount_minor');
      }
    }
    return net;
  }

  // Friends. ------------------------------------------------------------------------------------------

  _Write _requestFriend(String user, FakePayload p) => (
    counter: null,
    rev: () => null,
    run: () {
      p.allowOnly({'email'});
      final email = p.email('email');
      if (email == emailOf(user)) throw FakePayload.invalid;
      final isOpen = _data.friendships.values.any(
        (row) =>
            !row.isDeleted &&
            row['user_id'] == user &&
            row['invited_email'] == email,
      );
      if (isOpen) return 'ok';
      final count = (friendRequestsToday[user] ?? 0) + 1;
      if (count > 20) _refuse('daily_limit');
      friendRequestsToday[user] = count;
      _addRequest(user, email);
      return 'ok';
    },
  );

  Json _addRequest(String user, String email) {
    final id = const Uuid().v4();
    return _data.friendships[id] = {
      'id': id,
      'user_id': user,
      'friend_id': null,
      'invited_email': email,
      'status': 'pending',
      'direct_group_id': null,
      'created_at': _now,
      'deleted_at': null,
    };
  }

  _Write _answerRequest(String user, FakePayload p) {
    final id = p.uuid('id');
    return (
      counter: id,
      rev: () => null,
      run: () {
        p.allowOnly({'id', 'accept'});
        final isAccepted = p.flag('accept');
        final request = _data.friendships[id];
        if (request == null || !_canAnswer(request, user)) return 'gone';
        if (isAccepted) {
          _accept(request, user);
        } else {
          _data.declined.add((
            asking: request.text('user_id'),
            declining: user,
          ));
        }
        return 'ok';
      },
    );
  }

  /// Whether [user] is the one who was asked. A request that they have declined earlier counts too.
  bool _canAnswer(Json request, String user) {
    final asking = request.text('user_id');
    return !request.isDeleted &&
        request['status'] == 'pending' &&
        request['invited_email'] == emailOf(user) &&
        asking != user &&
        profileOf(asking)['status'] == 'active' &&
        !_areFriends(asking, user);
  }

  bool _hasDeclined(Json request, String user) => _data.declined.contains((
    asking: request.text('user_id'),
    declining: user,
  ));

  void _accept(Json request, String user) {
    final asking = request.text('user_id');
    _data.declined
      ..remove((asking: asking, declining: user))
      ..remove((asking: user, declining: asking));

    final [first, second] = [asking, user]..sort();
    final groupId = const Uuid().v5(first, second);
    if (_data.groups[groupId] case final group?) {
      _touch(group);
      group['deleted_at'] = null;
    } else {
      _data.groups[groupId] = _newGroup(groupId, {
        'name': null,
        'type': 'direct',
        'default_currency':
            profileOf(asking)['default_currency'] ??
            profileOf(user)['default_currency'] ??
            'EUR',
        'simplify_debts': false,
      }, createdBy: user);
      _addMember(groupId, 1, user: asking);
      _addMember(groupId, 1, user: user);
    }
    request.addAll({
      'friend_id': user,
      'invited_email': null,
      'status': 'accepted',
      'direct_group_id': groupId,
    });
  }

  _Write _removeFriend(String user, FakePayload p) {
    final id = p.uuid('id');
    return (
      counter: id,
      rev: () => null,
      run: () {
        p.allowOnly({'id'});
        final friendship = _data.friendships[id];
        if (friendship == null || friendship.isDeleted) return 'gone';
        if (_friendIn(friendship, user) == null) {
          if (friendship['user_id'] != user) return 'gone';
          _end(friendship);
          return 'ok';
        }
        final group = _data.groups[friendship['direct_group_id']]!;
        if (_netOf(_data.members[_memberId(group.id, user)]!) != 0) {
          _refuse('member_has_balance');
        }
        _end(friendship);
        _touch(group);
        group['deleted_at'] = _now;
        return 'ok';
      },
    );
  }

  void _end(Json friendship) =>
      friendship.addAll({'deleted_at': _now, 'invited_email': null});

  /// The friend of [user] in an accepted friendship, or null when [user] has nothing to do with it.
  String? _friendIn(Json friendship, String user) {
    if (friendship['status'] != 'accepted') return null;
    if (friendship['user_id'] == user) return friendship.text('friend_id');
    if (friendship['friend_id'] == user) return friendship.text('user_id');
    return null;
  }

  bool _areFriends(String one, String other) => _data.friendships.values.any(
    (row) => !row.isDeleted && _friendIn(row, one) == other,
  );

  // Finding rows. -------------------------------------------------------------------------------------

  /// The group with the id [groupId], if it is open and [user] is an active member.
  Json? _groupFor(String user, String groupId) {
    final group = _data.groups[groupId];
    if (group == null || group.isDeleted) return null;
    final isMember = _membershipsOf(user)
        .any((member) => member['group_id'] == groupId && !member.isDeleted);
    return isMember ? group : null;
  }

  /// The rows of [user] in all groups, sorted by the id of the group.
  List<Json> _membershipsOf(String user) => [
    for (final member in _data.members.values)
      if (member['user_id'] == user) member,
  ]..sort((a, b) => a.text('group_id').compareTo(b.text('group_id')));

  /// All members of a group, also those who left, sorted by id.
  List<Json> _membersOf(String groupId) => [
    for (final member in _data.members.values)
      if (member['group_id'] == groupId) member,
  ]..sort((a, b) => a.id.compareTo(b.id));

  static String _memberId(String groupId, String userId) =>
      const Uuid().v5(groupId, userId);

  static bool _isRandom(FakePayload p, String key) {
    try {
      p.randomId(key);
      return true;
    } on SyncFailure {
      return false;
    }
  }

  /// The new value of [key]: the one in [p], or the one that is [stored]. A new row needs one.
  static Object? _valueOf(
    FakePayload p,
    String key,
    Json? stored,
    Object? Function(String key) read,
  ) => p.has(key) || stored == null ? read(key) : stored[key];

  static final _notAUuid = SyncFailure.ofServer(
    '22P02',
    'invalid input syntax for type uuid',
  );

  /// Ends a write with one of the errors of the contract.
  static Never _refuse(String key) => throw SyncFailure.ofServer(switch (key) {
    'account_disabled' ||
    'not_a_member' ||
    'not_owner' ||
    'not_a_friend' => 'PT403',
    'member_not_found' || 'payment_not_found' => 'PT404',
    'currency_mismatch' ||
    'currency_locked' ||
    'member_left' ||
    'member_has_balance' ||
    'group_full' ||
    'too_many_groups' => 'PT409',
    'sums_do_not_match' => 'PT422',
    'daily_limit' => 'PT429',
    _ => throw ArgumentError.value(key),
  }, key);
}

/// One write, once the thing that it names is found and the person may change it.
typedef _Write = ({
  /// The id under which the requests of a device are counted. Null: the order does not matter.
  String? counter,

  /// Checks the content, saves it and returns the status.
  String Function() run,

  /// The number of the row now.
  int? Function() rev,
});

/// Everything that is in a backup.
class _Data {
  final profiles = <String, Json>{};
  final emails = <String, String>{};
  final groups = <String, Json>{};
  final removedGroups = <String>{};
  final members = <String, Json>{};
  final expenses = <String, Json>{};
  final settlements = <String, Json>{};
  final friendships = <String, Json>{};
  final declined = <({String asking, String declining})>{};
  final answers = <({String user, String op}), Json>{};
  final counters = <({String user, String device, String? row}), int>{};

  _Data copy() {
    // The parts of an expense are replaced as a whole and never changed.
    Map<String, Json> rows(Map<String, Json> table) => {
      for (final MapEntry(:key, :value) in table.entries) key: {...value},
    };
    return _Data()
      ..profiles.addAll(rows(profiles))
      ..emails.addAll(emails)
      ..groups.addAll(rows(groups))
      ..removedGroups.addAll(removedGroups)
      ..members.addAll(rows(members))
      ..expenses.addAll(rows(expenses))
      ..settlements.addAll(rows(settlements))
      ..friendships.addAll(rows(friendships))
      ..declined.addAll(declined)
      ..answers.addAll(answers)
      ..counters.addAll(counters);
  }
}

extension on Json {
  String get id => text('id');
  int get rev => number('rev');
  bool get isDeleted => this['deleted_at'] != null;
  String text(String key) => this[key]! as String;
  int number(String key) => this[key]! as int;
  List<Json> rows(String key) => this[key]! as List<Json>;
  List<String> texts(String key) => this[key]! as List<String>;
}

/// The connection of one app to a [FakeSyncServer].
class FakeSyncApi implements SyncApi {
  FakeSyncApi._(this._server, this._ownerId) : signedIn = _ownerId;

  final FakeSyncServer _server;
  final String _ownerId;

  /// Who is signed in on this device. It can change at any moment, for example in another tab.
  String? signedIn;

  @override
  Future<SyncOverview> overview() async =>
      SyncOverview.fromJson(await _call(() => _server._overview(_ownerId)));

  @override
  Future<SyncPage?> group(String groupId, {required int after}) async {
    final page = await _call(() {
      if (!FakePayload.isUuid(groupId)) throw FakeSyncServer._notAUuid;
      return _server.pageOf(
        _ownerId,
        groupId,
        after: after,
        limit: _server.pageSize,
      );
    });
    return page == null ? null : SyncPage.fromJson(page, after: after);
  }

  @override
  Future<SyncAnswer> save(SyncRequest request) async => SyncAnswer.fromJson(
    await _call(
      () => _server._save(
        _ownerId,
        SyncRequest(
          function: request.function,
          opId: request.opId,
          deviceId: request.deviceId,
          seq: request.seq,
          payload: _read(jsonEncode(request.payload)),
        ),
      ),
    ),
  );

  /// The real server refuses these texts while it reads the request, before any function sees it.
  static Json _read(String body) => jsonDecode(
    body,
    reviver: (_, value) {
      if (value is! String) return value;
      if (value.runes.any((c) => c >= 0xD800 && c <= 0xDFFF)) {
        throw SyncFailure.ofServer('PGRST102', 'Invalid JSON');
      }
      if (value.contains('\u0000')) {
        throw SyncFailure.ofServer('22P05', 'Not a text');
      }
      return value;
    },
  ) as Json;

  Future<Object?> _call(Json? Function() function) async {
    _checkOwner();
    await _server.answer; // The way to the server and back.
    try {
      if (_server.problem case final problem?) {
        throw SyncFailure(problem, 'test');
      }
      return jsonDecode(jsonEncode(function()));
    } finally {
      await null;
      _checkOwner();
    }
  }

  void _checkOwner() {
    if (signedIn != _ownerId) {
      throw const SyncFailure(SyncProblem.signInAgain, 'not_signed_in');
    }
  }
}
