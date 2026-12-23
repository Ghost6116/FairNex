import 'package:app_ui/app_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';

void main() {
  setUpAll(loadBundledFont);

  Future<void> show(WidgetTester tester, Widget field, {ThemeData? theme}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: theme ?? AppTheme.light,
          home: Scaffold(body: Center(child: field)),
        ),
      );

  // The box without the lines above and below it.
  final box = find.byType(TextField);

  testWidgets('looks like the design: label, 6 px, box of 52 px', (
    tester,
  ) async {
    await show(tester, const LabeledField(label: 'E-Mail'));

    final label = tester.getRect(find.text('E-Mail'));
    expect(label.height, 18);
    expect(label.left, tester.getRect(box).left);
    expect(tester.getRect(box).top - label.bottom, 6);
    expect(tester.getSize(box).height, AppSizes.fieldBox);
  });

  testWidgets('icons before and after the text do not make the box higher', (
    tester,
  ) async {
    await show(
      tester,
      LabeledField(
        label: 'Suche',
        prefix: const Icon(AppIcons.search),
        suffix: IconButton(
          onPressed: () {},
          tooltip: 'Leeren',
          icon: const Icon(AppIcons.close),
        ),
      ),
    );

    expect(tester.getSize(box).height, AppSizes.fieldBox);
  });

  for (final (name, theme, colors) in [
    ('light', AppTheme.light, AppColors.light),
    ('dark', AppTheme.dark, AppColors.dark),
  ]) {
    testWidgets('an error replaces the help and marks the box, $name', (
      tester,
    ) async {
      const help = 'Wir schicken dir einen Code.';
      const error = 'Diese Adresse gibt es nicht.';
      final drawnBox = find.descendant(
        of: box,
        matching: find.byWidgetPredicate(
          (widget) => '${widget.runtimeType}' == '_BorderContainer',
        ),
      );
      Color textColor(String text) =>
          tester.widget<Text>(find.text(text)).style!.color!;

      await show(
        tester,
        const LabeledField(label: 'E-Mail', helperText: help),
        theme: theme,
      );
      final withoutError = tester.getRect(box);
      expect(textColor('E-Mail'), colors.textSecondary);
      expect(textColor(help), colors.textTertiary);
      expect(
        drawnBox,
        paints
          ..rrect(color: colors.muted)
          ..rrect(color: colors.borderStrong),
      );

      await show(
        tester,
        const LabeledField(label: 'E-Mail', helperText: help, errorText: error),
        theme: theme,
      );
      await tester.pumpAndSettle();
      expect(find.text(help), findsNothing);
      expect(textColor(error), colors.negative);
      expect(
        drawnBox,
        paints
          ..rrect(color: colors.muted)
          ..rrect(color: colors.negative),
      );
      expect(tester.getRect(box), withoutError, reason: 'nothing jumps');
      expect(tester.getRect(find.text(error)).top - withoutError.bottom, 6);
    });
  }

  testWidgets('screen readers get label, text, help and error', (tester) async {
    final handle = tester.ensureSemantics();
    final text = TextEditingController(text: 'lena@example.com');
    addTearDown(text.dispose);

    await show(
      tester,
      LabeledField(label: 'E-Mail', controller: text, helperText: 'Hilfe'),
    );
    expect(
      tester.getSemantics(box),
      isSemantics(
        label: 'E-Mail',
        value: 'lena@example.com',
        hint: 'Hilfe',
        isTextField: true,
        validationResult: SemanticsValidationResult.none,
      ),
    );
    expect(
      tester.getSemantics(find.text('Hilfe')),
      isSemantics(label: 'Hilfe', isLiveRegion: false),
    );
    // The label above the box is not read a second time.
    expect(find.semantics.byLabel('E-Mail'), findsOne);

    await show(
      tester,
      LabeledField(
        label: 'E-Mail',
        controller: text,
        helperText: 'Hilfe',
        errorText: 'Fehler',
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(box),
      isSemantics(
        label: 'E-Mail',
        hint: 'Fehler',
        validationResult: SemanticsValidationResult.invalid,
      ),
    );
    // A live region is read out as soon as it appears.
    expect(
      tester.getSemantics(find.text('Fehler')),
      isSemantics(label: 'Fehler', isLiveRegion: true),
    );
    handle.dispose();
  });

  testWidgets('the same error is read again when the next try fails too', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Future<int> liveRegion(int errorCount) async {
      await show(
        tester,
        LabeledField(
          label: 'E-Mail',
          errorText: 'Fehler',
          errorCount: errorCount,
        ),
      );
      final node = tester.getSemantics(find.text('Fehler'));
      expect(node, isSemantics(label: 'Fehler', isLiveRegion: true));
      return node.id;
    }

    // Screen readers only notice a new node when the words stay the same.
    final first = await liveRegion(1);
    expect(await liveRegion(1), first);
    expect(await liveRegion(2), isNot(first));
    handle.dispose();
  });

  testWidgets('a pasted code with a space fits, and there is no counter', (
    tester,
  ) async {
    final code = TextEditingController();
    addTearDown(code.dispose);
    final changes = <String>[];
    await show(
      tester,
      LabeledField(
        label: 'Code',
        controller: code,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: 8,
        onChanged: changes.add,
      ),
    );

    await tester.enterText(box, '1234 56789');
    await tester.pump();

    expect(code.text, '12345678');
    expect(changes, ['12345678']);
    expect(find.textContaining('/8'), findsNothing);
    expect(tester.getSize(box).height, AppSizes.fieldBox);
  });

  testWidgets('passes on what the keyboard and the autofill need', (
    tester,
  ) async {
    final submitted = <String>[];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await show(
      tester,
      LabeledField(
        label: 'E-Mail',
        hintText: 'name@example.com',
        focusNode: focus,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.send,
        autofillHints: const [AutofillHints.email],
        autocorrect: false,
        autofocus: true,
        onSubmitted: submitted.add,
      ),
    );
    await tester.pump();

    expect(focus.hasFocus, isTrue);
    expect(find.text('name@example.com'), findsOneWidget);
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.keyboardType, TextInputType.emailAddress);
    expect(field.autofillHints, [AutofillHints.email]);
    expect(field.autocorrect, isFalse);
    await tester.enterText(box, 'lena@example.com');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    expect(submitted, ['lena@example.com']);
  });
}
