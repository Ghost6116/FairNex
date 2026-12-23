import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/features/auth/presentation/example_card.dart';
import 'package:user_app/features/auth/presentation/sign_in_flow.dart';

/// Whether the window has room for the teal panel next to the sign-in. The pages then put their form in
/// a card.
bool hasWelcomePanel(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;

/// Around the welcome page and the steps of the sign-in. Wide windows get a panel about FairNex on the
/// left (W01), which stays in its place while the steps change.
class WelcomeShell extends ConsumerWidget {
  const WelcomeShell({required this.child, super.key});

  /// The open page.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keeps the address of the person from the first step to the last, and not longer.
    ref.listen(signInFlowProvider, (_, _) {});
    final hasPanel = hasWelcomePanel(context);

    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Row(
        children: [
          if (hasPanel) const SizedBox(width: _Panel.width, child: _Panel()),
          // The key keeps the page and its state when the panel comes or goes.
          Expanded(
            key: const ValueKey('page'),
            child: ClipRect(
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: hasPanel,
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel();

  // Measured in W01.
  static const double width = 640;
  static const double _side = 64;
  static const double _exampleWidth = 440;

  // Brand colours, the same in dark mode: the light teal of dark mode would be glaring on this area.
  static const _teal = AppColors.light;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme
        .apply(bodyColor: _teal.onPrimary, displayColor: _teal.onPrimary);

    return ColoredBox(
      color: _teal.primary,
      child: SafeArea(
        right: false,
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: _side,
                  vertical: 56,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: AppSpacing.sectionGap,
                  children: [
                    Row(
                      spacing: 12,
                      children: [
                        const FairNexLogo(
                          size: 44,
                          style: FairNexLogoStyle.lightTile,
                        ),
                        Flexible(
                          child: Text(l10n.appTitle, style: text.headlineSmall),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.welcomeHeadline,
                            style: text.displayLarge,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(l10n.welcomeAbout, style: text.bodyLarge),
                        const SizedBox(height: 20),
                        for (final point in [
                          l10n.welcomePointExact,
                          l10n.welcomePointOffline,
                          l10n.welcomePointLanguages,
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: _Point(point, style: text.titleSmall),
                          ),
                        const SizedBox(height: 28),
                        // As padding, not as a width: for the height of the page Flutter asks how high the
                        // card is, and ignores its width then. Large text would overflow.
                        const Padding(
                          padding: EdgeInsets.only(
                            right: width - 2 * _side - _exampleWidth,
                          ),
                          child: ExampleCard(rows: 3),
                        ),
                      ],
                    ),
                    Text(l10n.welcomeLicense, style: text.bodySmall),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One line with a check mark.
class _Point extends StatelessWidget {
  const _Point(this.point, {required this.style});

  final String point;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      CircleAvatar(
        radius: 12,
        backgroundColor: _Panel._teal.primaryContainer,
        child: Icon(AppIcons.check, size: 14, color: _Panel._teal.onContainer),
      ),
      Flexible(child: Text(point, style: style)),
    ],
  );
}
