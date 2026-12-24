import 'package:uuid/uuid.dart';

/// The id of the person [userId] as a member of the group [groupId]. Two phones that add the same person
/// offline so make the same row (docs/SYNC_CONTRACT.md, "Ids").
String memberIdOf({required String groupId, required String userId}) =>
    const Uuid().v5(groupId, userId.toLowerCase());

/// The id of the payment that undoes the payment [paymentId]. Two phones that undo the same payment so make
/// the same row.
String undoIdOf(String paymentId) => const Uuid().v5(paymentId, 'reversal');
