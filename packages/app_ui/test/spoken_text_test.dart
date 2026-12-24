import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';
import 'support/show.dart';

const _word = 'Standard\u00ADwährung';

/// Long German words need soft hyphens on narrow phones with large text. Nobody should hear them.
void main() {
  setUpAll(loadBundledFont);

  void expectWithoutHyphens() {
    final names = [
      for (final node in find.semantics.byPredicate((_) => true).evaluate())
        '${node.label}${node.value}${node.hint}',
    ].join('\n');
    expect(names, contains('Standardwährung'));
    expect(names, isNot(contains('\u00AD')));
  }

  testWidgets('screen readers get the word without soft hyphens', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final widget in [
      SettingsTile(
        icon: AppIcons.wallet,
        label: _word,
        value: _word,
        onTap: () {},
      ),
      SelectField(label: _word, value: 'EUR', onPressed: () {}),
      const StatusCard(
        icon: AppIcons.sync,
        title: _word,
        text: _word,
        tone: StatusTone.info,
      ),
      const StatusLine(icon: AppIcons.sync, text: _word, tone: StatusTone.info),
    ]) {
      await show(tester, widget);
      expect(find.text(_word), findsWidgets);
      expectWithoutHyphens();
    }

    for (final size in [const Size(390, 800), const Size(1000, 800)]) {
      await show(tester, const Text('Below'), size: size);
      unawaited(
        showPicker(
          tester.element(find.text('Below')),
          title: _word,
          options: const [PickerOption(value: 0, label: 'EUR')],
          selected: 0,
        ),
      );
      await tester.pumpAndSettle();
      expectWithoutHyphens();
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
    }
    handle.dispose();
  });

  testWidgets('a soft hyphen divides the word only where it has to', (
    tester,
  ) async {
    Future<List<TextBox>> linesAt(double width, String word) async {
      await show(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: Text(word)),
        ),
      );
      final text = tester.renderObject<RenderParagraph>(find.text(word));
      return text.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: word.length),
      );
    }

    // With room it takes none of it.
    final whole = await linesAt(300, _word);
    final without = await linesAt(300, 'Standardwährung');
    expect(whole.last.right, without.last.right);
    expect({for (final box in whole) box.top}, hasLength(1));

    final divided = await linesAt(100, _word);
    expect({for (final box in divided) box.top}, hasLength(2));
    final firstLine = await linesAt(300, 'Standard');
    final top = divided.first.top;
    expect(
      divided.lastWhere((box) => box.top == top).right,
      greaterThanOrEqualTo(firstLine.last.right),
    );
  });
}
