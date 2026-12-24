import 'package:user_app/core/sync/sync_api.dart';
import 'package:uuid/uuid.dart';

/// The worked example in section 8 of docs/SYNC_CONTRACT.md: Ana makes a group, adds Ben, pays for a dinner,
/// gets half of it back and undoes that.
///
/// Without arguments, everything is exactly as it is there. A real server chooses the ids of its people, and
/// it knows the other ids after the first run: then they are different, but nothing else is.
class WorkedExample {
  const WorkedExample({
    this.ana = 'a11a0000-0000-4000-8000-000000000001',
    this.ben = 'b0b00000-0000-4000-8000-000000000002',
    this.group = '60000000-0000-4000-8000-000000000003',
    this.expense = 'e0e00000-0000-4000-8000-000000000004',
    this.payment = 'd0000000-0000-4000-8000-000000000005',
  });

  /// The same story with new ids, between two people who have an account.
  WorkedExample.between(this.ana, this.ben)
    : group = const Uuid().v4(),
      expense = const Uuid().v4(),
      payment = const Uuid().v4();

  final String ana;
  final String ben;
  final String group;
  final String expense;
  final String payment;

  String get anaAsMember => const Uuid().v5(group, ana);
  String get benAsMember => const Uuid().v5(group, ben);
  String get undo => const Uuid().v5(payment, 'reversal');

  /// The id of their hidden group.
  String get hiddenGroup {
    final [first, second] = [ana, ben]..sort();
    return const Uuid().v5(first, second);
  }

  /// `save_group` by Ana.
  Json get makeGroup => {
    'id': group,
    'name': 'Lisbon Trip',
    'type': 'trip',
    'default_currency': 'EUR',
    'simplify_debts': false,
  };

  /// `save_group_member` by Ana.
  Json get addBen => {'group_id': group, 'id': benAsMember, 'user_id': ben};

  /// `save_expense` by Ana.
  Json get dinner => {
    'id': expense,
    'group_id': group,
    'description': 'Dinner',
    'total_minor': 3000,
    'currency': 'EUR',
    'split_method': 'equal',
    'expense_date': '2026-12-20',
    'payers': _payers,
    'splits': _splits,
    'items': const <Json>[],
  };

  /// `add_settlement` by Ben.
  Json get payBack => {
    'id': payment,
    'group_id': group,
    'from_member': benAsMember,
    'to_member': anaAsMember,
    'amount_minor': 1500,
    'currency': 'EUR',
    'method': 'cash',
    'note': 'Dinner',
    'settled_on': '2026-12-21',
  };

  /// `add_settlement` by Ana, and in the same way by Ben.
  Json get undoPayment => {
    'id': undo,
    'group_id': group,
    'reverses_id': payment,
  };

  /// The answer of `sync_group` at the end.
  Json get page => {
    'group': {
      ...makeGroup,
      'created_by': ana,
      'created_at': '2026-12-20T18:00:00.000000+00:00',
      'updated_at': '2026-12-20T18:00:00.000000+00:00',
      'rev': 5,
    },
    'members': _sorted('id', [
      _member(benAsMember, ben, 'Ben Roth', role: 'member', rev: 2),
      _member(anaAsMember, ana, 'Ana Silva', role: 'owner', rev: 1),
    ]),
    'expenses': [
      {
        ...dinner..remove('group_id'),
        'created_by': ana,
        'updated_by': ana,
        'created_at': '2026-12-20T21:00:00.000000+00:00',
        'updated_at': '2026-12-20T21:00:00.000000+00:00',
        'deleted_at': null,
        'rev': 3,
      },
    ],
    'settlements': [
      {
        ...payBack..remove('group_id'),
        'reverses_id': null,
        'created_by': ben,
        'created_at': '2026-12-21T09:00:00.000000+00:00',
        'rev': 4,
      },
      {
        ...payBack..remove('group_id'),
        'id': undo,
        'from_member': anaAsMember,
        'to_member': benAsMember,
        'note': null,
        'reverses_id': payment,
        'created_by': ana,
        'created_at': '2026-12-21T09:05:00.000000+00:00',
        'rev': 5,
      },
    ],
    'next_after': 5,
    'has_more': false,
  };

  List<Json> get _payers => [
    {'member_id': anaAsMember, 'paid_minor': 3000},
  ];

  List<Json> get _splits => _sorted('member_id', [
    {'member_id': benAsMember, 'owed_minor': 1500, 'weight': null},
    {'member_id': anaAsMember, 'owed_minor': 1500, 'weight': null},
  ]);

  static Json _member(
    String id,
    String user,
    String name, {
    required String role,
    required int rev,
  }) => {
    'id': id,
    'user_id': user,
    'name': name,
    'avatar_path': null,
    'role': role,
    'rev': rev,
    'deleted_at': null,
  };

  static List<Json> _sorted(String key, List<Json> rows) =>
      rows..sort((a, b) => (a[key]! as String).compareTo(b[key]! as String));
}
