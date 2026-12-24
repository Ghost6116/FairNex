import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';
import 'support/show.dart';

void main() {
  setUpAll(loadBundledFont);

  final dialog = find.descendant(
    of: find.byType(Dialog),
    matching: find.byType(Material),
  );
  final frame = find.byType(PageOrDialogFrame);

  /// Opens a form in an app of the given size, and returns what it was closed with.
  Future<Future<String?>> open(
    WidgetTester tester,
    Size size, {
    Widget? child,
    ThemeData? theme,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: theme ?? AppTheme.light,
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: app!,
        ),
        home: const Scaffold(body: Text('Below')),
      ),
    );
    final result = showPageOrDialog<String>(
      tester.element(find.text('Below')),
      builder: (context) => child ?? const _Form(),
    );
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('a page under 600 px', (tester) async {
    await open(tester, const Size(599, 800));

    expect(find.byType(Dialog), findsNothing);
    expect(tester.getSize(frame), const Size(599, 800));
    expect(find.text('Below'), findsNothing);
    // As on every page with a form, the button is at the bottom.
    expect(tester.getRect(find.text('Speichern')).bottom, greaterThan(740));
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('a dialog like W05 from 600 px', (tester) async {
    await open(tester, const Size(600, 800));
    expect(find.text('Below'), findsOneWidget);
    expect(tester.getRect(dialog.first).width, lessThan(600));

    await open(tester, const Size(1440, 800));
    final box = tester.getRect(dialog.first);
    expect(box.width, 560);
    expect(box.center, const Offset(720, 400));
    final title = tester.getRect(find.text('Profil bearbeiten'));
    expect(title.left - box.left, 28);
    final field = tester.getRect(find.byType(TextField));
    expect((field.left - box.left, box.right - field.right), (28, 28));

    final save = tester.getRect(find.byType(FilledButton));
    final cancel = tester.getRect(find.byType(OutlinedButton));
    expect(box.right - save.right, 28);
    expect(save.left - cancel.right, 12);
    expect(cancel.center.dy, save.center.dy);
  });

  for (final size in [const Size(390, 800), const Size(1000, 800)]) {
    final kind = size.width < 600 ? 'page' : 'dialog';

    testWidgets('a $kind closes with its button, Escape and a result', (
      tester,
    ) async {
      for (final (close, expected) in <(Future<void> Function(), String?)>[
        (() => tester.tap(find.byType(CloseButton)), null),
        if (kind == 'dialog') ...[
          (() => tester.tap(find.text('Cancel')), null),
          (() => tester.sendKeyEvent(LogicalKeyboardKey.escape), null),
          (() => tester.tapAt(const Offset(5, 5)), null),
        ],
        (() => tester.tap(find.text('Speichern')), 'saved'),
      ]) {
        final result = await open(tester, size);
        await close();
        await tester.pumpAndSettle();

        expect(frame, findsNothing);
        expect(await result, expected);
      }
    });

    testWidgets('screen readers get the name of the $kind', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, size);

      expect(
        tester.getSemantics(find.text('Profil bearbeiten')),
        isSemantics(
          label: 'Profil bearbeiten',
          isHeader: true,
          namesRoute: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('the Tab key stays inside of the $kind', (tester) async {
      await open(tester, size);

      final reached = <String>{};
      for (var i = 0; i < 12; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus!.context!;
        expect(
          find.descendant(
            of: frame,
            matching: find.byElementPredicate((e) => e == focused),
          ),
          findsOneWidget,
        );
        for (final type in [
          CloseButton,
          TextField,
          OutlinedButton,
          FilledButton,
        ]) {
          if (find
              .ancestor(
                of: find.byElementPredicate((e) => e == focused),
                matching: find.byType(type),
              )
              .evaluate()
              .isNotEmpty) {
            reached.add('$type');
          }
        }
      }
      expect(reached, {
        'CloseButton',
        'TextField',
        'FilledButton',
        if (kind == 'dialog') 'OutlinedButton',
      });
    });

    testWidgets('a $kind fits with 200% text and an open keyboard', (
      tester,
    ) async {
      await open(tester, Size(size.width, 500), textScale: 2);
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Everything can be reached by scrolling.
      await tester.ensureVisible(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(FilledButton)).bottom,
        lessThanOrEqualTo(250),
      );
    });
  }

  testWidgets('a phone on its side shows a page, a low window too', (
    tester,
  ) async {
    await open(tester, const Size(844, 390));
    expect(find.byType(Dialog), findsNothing);
    expect(tester.getSize(frame), const Size(844, 390));

    await open(tester, const Size(1000, 800));
    tester.view.physicalSize = const Size(1000, 450);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.getSize(frame), const Size(1000, 450));
  });

  testWidgets('both buttons fit under each other at 200% text', (tester) async {
    await open(tester, const Size(600, 900), textScale: 2);

    expect(tester.takeException(), isNull);
  });

  testWidgets('a dialog fills a window that becomes narrow, with its text', (
    tester,
  ) async {
    await open(tester, const Size(1000, 800));
    await tester.enterText(find.byType(TextField), 'Lena');

    tester.view.physicalSize = const Size(390, 800);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.getSize(frame), const Size(390, 800));
    expect(find.text('Lena'), findsOneWidget);

    tester.view.physicalSize = const Size(1000, 800);
    await tester.pumpAndSettle();
    expect(tester.getRect(dialog.first).width, 560);
    expect(find.text('Lena'), findsOneWidget);
  });

  testWidgets('a page stays a page in a window that becomes wide', (
    tester,
  ) async {
    await open(tester, const Size(390, 800));
    tester.view.physicalSize = const Size(1000, 800);
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(tester.getSize(frame), const Size(1000, 800));
  });

  for (final (name, theme, colors) in [
    ('light', AppTheme.light, AppColors.light),
    ('dark', AppTheme.dark, AppColors.dark),
  ]) {
    testWidgets('colours, $name', (tester) async {
      await open(tester, const Size(1000, 800), theme: theme);
      expect(tester.widget<Material>(dialog.first).color, colors.surface);
      expect(
        PageOrDialogFrame.backgroundOf(tester.element(frame)),
        colors.surface,
      );
      expect(
        tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color,
        colors.scrim,
      );

      await open(tester, const Size(390, 800), theme: theme);
      expect(
        PageOrDialogFrame.backgroundOf(tester.element(frame)),
        colors.canvas,
      );
    });
  }

  group('PageOrDialog', () {
    Future<void> showPages(
      WidgetTester tester,
      Size size, {
      required String title,
      required VoidCallback onClosed,
    }) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Navigator(
            onDidRemovePage: (_) => onClosed(),
            pages: [
              const MaterialPage<void>(child: Scaffold(body: Text('Below'))),
              PageOrDialog<void>(
                key: const ValueKey('form'),
                child: PageOrDialogFrame(
                  title: title,
                  child: const TextField(),
                ),
              ),
            ],
          ),
        ),
      );
    }

    testWidgets('a click next to the dialog does not throw away the text', (
      tester,
    ) async {
      var closed = 0;
      await showPages(
        tester,
        const Size(1000, 800),
        title: 'A',
        onClosed: () => closed++,
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Lena');

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(closed, 0);
      expect(find.text('Lena'), findsOneWidget);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(closed, 1);
    });

    for (final size in [
      const Size(390, 800),
      const Size(800, 800),
      const Size(1440, 800),
    ]) {
      testWidgets('keeps the keyboard when the page below comes later, '
          '${size.width} px', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        // As with an address that opens the form at once: the app below still waits for its data.
        final isReady = ValueNotifier(false);
        addTearDown(isReady.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Navigator(
              onDidRemovePage: (_) {},
              pages: [
                MaterialPage<void>(
                  child: ValueListenableBuilder(
                    valueListenable: isReady,
                    builder: (context, isReady, _) => isReady
                        ? const _TabsBelow()
                        : const Scaffold(body: Text('Loading')),
                  ),
                ),
                const PageOrDialog<void>(
                  child: PageOrDialogFrame(title: 'A', child: TextField()),
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        isReady.value = true;
        await tester.pumpAndSettle();
        expect(find.text('Tab', skipOffstage: false), findsOneWidget);

        bool isIn(Finder finder) => find
            .ancestor(
              of: find.byElementPredicate(
                (e) => e == FocusManager.instance.primaryFocus!.context,
              ),
              matching: finder,
            )
            .evaluate()
            .isNotEmpty;
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(isIn(find.byType(CloseButton)), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(isIn(find.byType(TextField)), isTrue);
      });
    }

    testWidgets('gives the keyboard back to the button that opened it', (
      tester,
    ) async {
      final button = FocusNode();
      addTearDown(button.dispose);
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            focusNode: button,
            onPressed: () => Navigator.push(
              context,
              const PageOrDialog<void>(
                child: PageOrDialogFrame(title: 'A', child: TextField()),
              ).createRoute(context),
            ),
            child: const Text('Open'),
          ),
        ),
        size: const Size(1000, 800),
      );
      button.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(button.hasFocus, isFalse);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(frame, findsNothing);
      expect(button.hasFocus, isTrue);
    });

    testWidgets('shows what a newer page brings, and keeps the text', (
      tester,
    ) async {
      for (final size in [const Size(390, 800), const Size(1000, 800)]) {
        await tester.pumpWidget(const SizedBox());
        await showPages(tester, size, title: 'A', onClosed: () {});
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Lena');

        await showPages(tester, size, title: 'B', onClosed: () {});
        await tester.pumpAndSettle();
        expect(find.text('A'), findsNothing);
        expect(find.text('B'), findsOneWidget);
        expect(find.text('Lena'), findsOneWidget);
      }
    });
  });
}

/// Tabs with a navigator of their own, as go_router builds them.
class _TabsBelow extends StatelessWidget {
  const _TabsBelow();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Navigator(
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        builder: (context) =>
            TextButton(onPressed: () {}, child: const Text('Tab')),
      ),
    ),
  );
}

/// A form that keeps its text above the frame, as the documentation asks.
class _Form extends StatefulWidget {
  const _Form();

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageOrDialogFrame(
    title: 'Profil bearbeiten',
    mainButton: FilledButton(
      onPressed: () => Navigator.pop(context, 'saved'),
      child: const Text('Speichern'),
    ),
    child: LabeledField(label: 'Vollständiger Name', controller: _name),
  );
}
