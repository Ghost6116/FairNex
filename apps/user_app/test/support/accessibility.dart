import 'package:flutter_test/flutter_test.dart';

/// Whether the open page has enough contrast, and buttons that are large enough and have a name. Call
/// `tester.ensureSemantics` before.
Future<void> expectAccessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

/// The title of a page, as screen readers find it.
FinderBase<Object> pageTitle(String title) => find.semantics.byPredicate(
  (node) =>
      node.label == title &&
      node.flagsCollection.isHeader &&
      node.flagsCollection.namesRoute,
);
