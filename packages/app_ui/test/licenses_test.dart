import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The licence page of an app shows what the build collects in this file. Flutter splits it at the lines
/// of 80 hyphens and takes the first paragraph of each part as its title. A part without one is not
/// shown at all.
void main() {
  testWidgets('the licence page shows the licences of both fonts', (
    tester,
  ) async {
    final file = await tester.runAsync(() => rootBundle.load('NOTICES.Z'));
    final notices = utf8.decode(gzip.decode(Uint8List.sublistView(file!)));
    final byTitle = {
      for (final part in notices.split('\n${'-' * 80}\n'))
        if (part.indexOf('\n\n') case final end when end > 0)
          part.substring(0, end): part.substring(end),
    };

    expect(
      byTitle['Lucide icons'],
      allOf(
        contains('ISC License'),
        contains('Lucide Icons and Contributors'),
        // Some icons come from Feather, which asks for its own notice.
        contains('Copyright (c) 2013-present Cole Bemis'),
      ),
    );
    expect(
      byTitle.entries
          .singleWhere((part) => part.key.contains('Plus Jakarta Sans'))
          .value,
      contains('SIL OPEN FONT LICENSE'),
    );
  });
}
