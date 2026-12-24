import 'package:app_ui/src/form_frame.dart';
import 'package:app_ui/src/spoken_text.dart';
import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:material_ui/material_ui.dart';

/// Opens [builder] over everything: as a page on phones, and as a dialog where the window is large enough.
///
/// For lists and other short choices without an address of their own. A click next to the dialog closes it.
/// Pages with an address use [PageOrDialog]. Both show a [PageOrDialogFrame].
Future<T?> showPageOrDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => Navigator.of(
  context,
  rootNavigator: true,
).push(_route(context, builder: builder, isDismissible: true));

/// The same as [showPageOrDialog] for a router that works with pages, such as go_router.
///
/// It must lie on the navigator of the whole app, so that it covers the navigation too. A click next to the
/// dialog does nothing: it must not throw away what somebody has typed.
class PageOrDialog<T> extends Page<T> {
  /// Creates the page.
  const PageOrDialog({
    required this.child,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
  });

  /// What to show, usually with a [PageOrDialogFrame].
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => _route(
    context,
    settings: this,
    isDismissible: false,
    // From the settings, because the router can replace this page by a newer one.
    builder: (context) =>
        (ModalRoute.settingsOf(context)! as PageOrDialog).child,
  );
}

/// Page or dialog is decided once, when it opens. Another route for another window size would lose what
/// somebody has typed.
Route<T> _route<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  required bool isDismissible,
  RouteSettings? settings,
}) {
  Widget build(BuildContext context) =>
      _KeepsFocus(child: Builder(builder: builder));

  return _hasRoomForDialog(context)
      ? DialogRoute(
          context: context,
          settings: settings,
          barrierColor: AppColors.of(context).scrim,
          barrierDismissible: isDismissible,
          // PageOrDialogFrame keeps clear of the notch itself.
          useSafeArea: false,
          builder: build,
        )
      : MaterialPageRoute(
          settings: settings,
          fullscreenDialog: true,
          builder: build,
        );
}

/// Without the height, a phone on its side would get a dialog that is too low for the keyboard.
bool _hasRoomForDialog(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width >= AppBreakpoints.medium && size.height >= 500;
}

/// Keeps the focus of the keyboard inside of the page or dialog while nothing lies over it.
///
/// Flutter gives the focus to the route that was built last. After a start with the address of a form, that is
/// the app below it, and the Tab key would go through buttons that nobody can see.
class _KeepsFocus extends StatefulWidget {
  const _KeepsFocus({required this.child});

  final Widget child;

  @override
  State<_KeepsFocus> createState() => _KeepsFocusState();
}

class _KeepsFocusState extends State<_KeepsFocus> {
  late ModalRoute<Object?> _route;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_takeBack);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeBack());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context)!;
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_takeBack);
    super.dispose();
  }

  void _takeBack() {
    if (!mounted || !_route.isCurrent) return;
    final inside = FocusScope.of(context, createDependency: false);
    // The focus can also be outside of the app, for example in the address bar of the browser.
    final app = _route.navigator!.focusNode.enclosingScope;
    if (!inside.hasFocus && (app?.hasFocus ?? false)) inside.requestFocus();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What a [PageOrDialog] shows: a title with a button that closes it, and the content.
///
/// On phones it looks like every page with a form, with an app bar and a [FormFrame]. A dialog fills the
/// window when somebody makes the window narrow. The [child] moves then, so keep what was typed above this
/// widget.
class PageOrDialogFrame extends StatelessWidget {
  /// Creates a frame around a form.
  const PageOrDialogFrame({
    required this.title,
    required Widget this.child,
    this.mainButton,
    super.key,
  }) : slivers = null,
       controller = null;

  /// Creates a frame around a long list. A dialog gets a fixed height, so it does not jump while a search
  /// makes the list shorter.
  ///
  /// Where the window is low, for example above the keyboard of a phone on its side, the title scrolls away
  /// with the list.
  const PageOrDialogFrame.list({
    required this.title,
    required List<Widget> this.slivers,
    this.controller,
    super.key,
  }) : child = null,
       mainButton = null;

  /// The title.
  final String title;

  /// The form.
  final Widget? child;

  /// The button that finishes the form: at the lower end of a page, or in the lower corner of a dialog, next
  /// to "Cancel".
  final Widget? mainButton;

  /// The parts of the list.
  final List<Widget>? slivers;

  /// Scrolls the list.
  final ScrollController? controller;

  // Measured in W05.
  static const double _dialogWidth = 560;
  static const double _dialogPadding = 28;

  /// Our choice: no dialog with a list is designed.
  static const double _listHeight = 640;

  /// Enough for the title, a search field and a few rows.
  static const double _heightForFixedTitle = 400;

  /// The colour behind the content.
  static Color backgroundOf(BuildContext context) => _isDialog(context)
      ? AppColors.of(context).surface
      : AppColors.of(context).canvas;

  static bool _isDialog(BuildContext context) =>
      ModalRoute.of(context) is DialogRoute && _hasRoomForDialog(context);

  @override
  Widget build(BuildContext context) {
    final height =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final doesTitleScroll = slivers != null && height < _heightForFixedTitle;

    return _isDialog(context)
        ? _dialog(context, doesTitleScroll: doesTitleScroll)
        : _page(doesTitleScroll: doesTitleScroll);
  }

  Widget _page({required bool doesTitleScroll}) {
    final bar = AppBar(
      primary: !doesTitleScroll,
      leading: const CloseButton(),
      // As in M05: the title starts right after the button, on iPhones too.
      centerTitle: false,
      titleSpacing: 0,
      title: Text(title, semanticsLabel: spoken(title)),
    );

    return Scaffold(
      appBar: doesTitleScroll ? null : bar,
      body: switch (slivers) {
        null => FormFrame(footer: mainButton, child: child!),
        final slivers => SafeArea(
          left: false,
          right: false,
          bottom: false,
          child: CustomScrollView(
            controller: controller,
            slivers: [
              if (doesTitleScroll)
                SliverToBoxAdapter(
                  child: SizedBox(height: AppSizes.appBar, child: bar),
                ),
              for (final sliver in slivers)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPaddingMobile,
                  ),
                  sliver: SliverSafeArea(
                    top: false,
                    bottom: false,
                    sliver: sliver,
                  ),
                ),
              const SliverSafeArea(
                top: false,
                sliver: SliverPadding(padding: EdgeInsets.only(bottom: 16)),
              ),
            ],
          ),
        ),
      },
    );
  }

  Widget _dialog(BuildContext context, {required bool doesTitleScroll}) {
    return SafeArea(
      child: Dialog(
        clipBehavior: Clip.antiAlias,
        constraints: const BoxConstraints(maxWidth: _dialogWidth),
        child: switch (slivers) {
          null => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DialogHeader(title),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    _dialogPadding,
                    8,
                    _dialogPadding,
                    _dialogPadding,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      child!,
                      if (mainButton case final mainButton?)
                        OverflowBar(
                          alignment: MainAxisAlignment.end,
                          overflowAlignment: OverflowBarAlignment.end,
                          spacing: 12,
                          overflowSpacing: 12,
                          children: [
                            OutlinedButton(
                              onPressed: () => Navigator.maybePop(context),
                              child: Text(
                                MaterialLocalizations.of(context)
                                    .cancelButtonLabel,
                              ),
                            ),
                            mainButton,
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          final slivers => SizedBox(
            height: _listHeight,
            child: Column(
              children: [
                if (!doesTitleScroll) _DialogHeader(title),
                Expanded(
                  child: CustomScrollView(
                    controller: controller,
                    slivers: [
                      if (doesTitleScroll)
                        SliverToBoxAdapter(
                          // Without a colour, the search field would shine through where it slides below.
                          child: ColoredBox(
                            color: backgroundOf(context),
                            child: _DialogHeader(title),
                          ),
                        ),
                      for (final sliver in slivers)
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _dialogPadding,
                          ),
                          sliver: sliver,
                        ),
                      const SliverPadding(
                        padding: EdgeInsets.only(bottom: _dialogPadding),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        },
      ),
    );
  }
}

class _DialogHeader extends StatelessWidget {
  const _DialogHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Padding(
      // The button reacts 4 px around the circle too, so it needs 4 px less than the rest of the dialog.
      padding: const EdgeInsetsDirectional.fromSTEB(28, 24, 24, 4),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Semantics(
              container: true,
              header: true,
              namesRoute: true,
              child: Text(
                title,
                semanticsLabel: spoken(title),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ),
          CloseButton(
            style: IconButton.styleFrom(
              backgroundColor: colors.muted,
              foregroundColor: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
