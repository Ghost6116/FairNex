import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';

/// A page with nothing but a message in the middle, and what the person can do about it.
class MessagePage extends StatelessWidget {
  const MessagePage({
    required this.title,
    this.text,
    this.actions = const [],
    this.isLive = false,
    super.key,
  });

  /// Name of the page.
  final String title;

  /// More about it.
  final String? text;

  /// Buttons, the main one first.
  final List<Widget> actions;

  /// Whether the page can take the place of another one by itself. Screen readers say its name then.
  final bool isLive;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.formPaddingMobile),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: FormFrame.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sectionGap,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.listGap,
                  children: [
                    // Without an app bar, the title has to say itself that it is one.
                    Semantics(
                      container: true,
                      header: true,
                      namesRoute: true,
                      liveRegion: isLive,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (text case final text?)
                      Text(text, textAlign: TextAlign.center),
                  ],
                ),
                if (actions.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: actions,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
