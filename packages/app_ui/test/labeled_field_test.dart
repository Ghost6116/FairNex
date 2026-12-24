import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/scheduler.dart';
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

  // The tests cannot see the focus of a browser or the keyboard of a phone. They check what Flutter tells
  // the engine, and when.
  group('the person can type on', () {
    late FocusNode focus;
    late TextEditingController text;
    setUp(() {
      focus = FocusNode();
      text = TextEditingController(text: 'lena@');
    });
    tearDown(() {
      focus.dispose();
      text.dispose();
    });

    List<String> messages(WidgetTester tester) => [
      for (final call in tester.testTextInput.log) call.method,
    ];

    for (final enter in [null, TextInputAction.done, TextInputAction.send]) {
      testWidgets('after Enter, and the keyboard stays: $enter', (
        tester,
      ) async {
        final submitted = <String>[];
        await show(
          tester,
          LabeledField(
            label: 'E-Mail',
            controller: text,
            focusNode: focus,
            textInputAction: enter,
            autofocus: true,
            onSubmitted: submitted.add,
          ),
        );
        await tester.pump();
        tester.testTextInput.log.clear();

        await tester.testTextInput.receiveAction(enter ?? TextInputAction.done);
        await tester.pump();

        expect(submitted, ['lena@']);
        expect(focus.hasPrimaryFocus, isTrue);
        expect(messages(tester), isNot(contains('TextInput.hide')));
        expect(tester.testTextInput.isVisible, isTrue);
      });
    }

    testWidgets('after Enter in a browser, because the input stays open', (
      tester,
    ) async {
      for (final wanted in [null, ...TextInputAction.values]) {
        expect(enterKeyFor(wanted, isWeb: false), wanted);
      }
      final enter = enterKeyFor(TextInputAction.send, isWeb: true)!;
      final submitted = <String>[];
      await show(
        tester,
        LabeledField(
          label: 'E-Mail',
          controller: text,
          textInputAction: enter,
          autofocus: true,
          onSubmitted: submitted.add,
        ),
      );
      await tester.pump();
      tester.testTextInput.log.clear();

      await tester.testTextInput.receiveAction(enter);
      await tester.pump();

      expect(submitted, ['lena@']);
      // With "Send" there would be a TextInput.clearClient, and the browser's focus would be gone.
      expect(messages(tester), isEmpty);
    });

    testWidgets('in the next field, when Enter says so', (tester) async {
      final next = FocusNode();
      addTearDown(next.dispose);
      final submitted = <String>[];
      await show(
        tester,
        Column(
          children: [
            LabeledField(
              label: 'Vorname',
              controller: text,
              textInputAction: TextInputAction.next,
              autofocus: true,
              onSubmitted: submitted.add,
            ),
            LabeledField(label: 'Nachname', focusNode: next),
          ],
        ),
      );
      await tester.pump();

      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();

      expect(submitted, ['lena@']);
      expect(next.hasPrimaryFocus, isTrue);
    });

    testWidgets('after an error that a button found, as soon as the web engine '
        'has cleaned up', (tester) async {
      // Like the engine: closing the input starts a timer, and it draws a field without the focus. Only a
      // field that gets the focus after both keeps it.
      var hasDrawn = false;
      var hasCleanedUp = false;
      focus.addListener(() {
        if (focus.hasFocus) return;
        SchedulerBinding.instance.addPostFrameCallback((_) => hasDrawn = true);
        Timer.run(() => hasCleanedUp = true);
      });
      var errors = 0;
      await show(
        tester,
        StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              LabeledField(
                label: 'E-Mail',
                controller: text,
                focusNode: focus,
                errorText: errors == 0 ? null : 'Fehler',
                errorCount: errors,
                autofocus: true,
              ),
              TextButton(
                onPressed: () => setState(() => errors++),
                child: const Text('Weiter'),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      text.selection = const TextSelection.collapsed(offset: 5);

      for (var i = 1; i <= 2; i++) {
        hasDrawn = hasCleanedUp = false;
        await tester.tap(find.text('Weiter'));
        expect(focus.hasFocus, isFalse, reason: 'a click on a button takes it');
        for (var pumps = 0; pumps < 5 && !focus.hasFocus; pumps++) {
          await tester.pump(const Duration(milliseconds: 1));
        }

        expect(find.text('Fehler'), findsOneWidget);
        expect(focus.hasPrimaryFocus, isTrue, reason: 'error $i');
        expect((hasDrawn, hasCleanedUp), (true, true));
        // The next key goes on where the person stopped. It does not replace the text.
        expect(text.selection, const TextSelection.collapsed(offset: 5));
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    for (final isWeb in [true, false]) {
      testWidgets('after another layout has moved the field, web: $isWeb', (
        tester,
      ) async {
        refocusesAfterMove = isWeb;
        addTearDown(() => refocusesAfterMove = false);
        // As above: only a field that gets the focus after both keeps it.
        var hasDrawn = false;
        var hasCleanedUp = false;
        focus.addListener(() {
          if (focus.hasFocus) return;
          SchedulerBinding.instance.addPostFrameCallback(
            (_) => hasDrawn = true,
          );
          Timer.run(() => hasCleanedUp = true);
        });
        final field = LabeledField(
          key: GlobalKey(),
          label: 'E-Mail',
          controller: text,
          focusNode: focus,
        );
        await show(tester, field);
        focus.requestFocus();
        await tester.pump();
        text.selection = const TextSelection.collapsed(offset: 5);
        tester.testTextInput.log.clear();

        await show(tester, Padding(padding: EdgeInsets.zero, child: field));
        for (var pumps = 0; pumps < 5; pumps++) {
          await tester.pump(const Duration(milliseconds: 1));
        }

        expect(focus.hasPrimaryFocus, isTrue);
        expect((hasDrawn, hasCleanedUp), (isWeb, isWeb));
        // On a phone, the keyboard does not go down.
        expect(messages(tester).contains('TextInput.clearClient'), isWeb);
        expect(text.selection, const TextSelection.collapsed(offset: 5));
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }

    testWidgets(
      'and a field without the focus does not take it when it moves',
      (tester) async {
        refocusesAfterMove = true;
        addTearDown(() => refocusesAfterMove = false);
        final field = LabeledField(
          key: GlobalKey(),
          label: 'E-Mail',
          focusNode: focus,
        );
        await show(tester, field);
        await show(tester, Padding(padding: EdgeInsets.zero, child: field));
        await tester.pumpAndSettle();

        expect(focus.hasFocus, isFalse);
      },
    );

    testWidgets('but an error on a covered page leaves the focus alone', (
      tester,
    ) async {
      Widget page(int errors) => MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: LabeledField(
            label: 'E-Mail',
            focusNode: focus,
            errorText: errors == 0 ? null : 'Fehler',
            errorCount: errors,
          ),
        ),
      );
      await tester.pumpWidget(page(0));
      showDialog<void>(
        context: tester.element(box),
        builder: (_) => const Dialog(child: TextField(autofocus: true)),
      );
      await tester.pumpAndSettle();
      final before = FocusManager.instance.primaryFocus;

      await tester.pumpWidget(page(1));
      await tester.pumpAndSettle();

      expect(find.text('Fehler'), findsOneWidget);
      expect(focus.hasFocus, isFalse);
      expect(FocusManager.instance.primaryFocus, before);
    });
  });
}
