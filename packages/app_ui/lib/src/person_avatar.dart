import 'package:app_ui/src/app_icons.dart';
import 'package:app_ui/src/row_button.dart';
import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:material_ui/material_ui.dart';

/// A coloured circle with the initials of a person.
///
/// Screen readers skip it, so the name has to stand next to it.
class PersonAvatar extends StatelessWidget {
  /// Creates the avatar.
  const PersonAvatar({
    required this.id,
    required this.name,
    this.size = AppSizes.avatar,
    super.key,
  });

  /// Decides the colour. The same id has the same colour on every device.
  final String id;

  /// The first and the last word give the initials. Without a name there is an icon instead.
  final String name;

  /// Width and height.
  final double size;

  @override
  Widget build(BuildContext context) {
    final tones = AppColors.of(context).avatarTones;
    // Not `hashCode`: it differs between a phone and a browser.
    final tone =
        tones[id.codeUnits.fold(0, (sum, unit) => sum + unit) % tones.length];
    final initials = _initials(name);
    final fontSize = size * AppSizes.initialsToAvatarRatio;

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tone.background,
          shape: BoxShape.circle,
        ),
        child: initials.isEmpty
            ? Icon(AppIcons.friends, size: size / 2, color: tone.foreground)
            // Some scripts have very wide letters.
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  initials,
                  // The circle does not grow with the text size of the person, so the letters must not either.
                  textScaler: TextScaler.noScaling,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: tone.foreground, fontSize: fontSize),
                ),
              ),
      ),
    );
  }

  static final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// Counts in characters as people see them, so an emoji or a letter with its marks stays whole.
  static String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+'));
    final letters = [
      for (final word in words)
        // Skips brackets, quotes and emoji in front of or between the words.
        ?word.characters.where(_letterOrDigit.hasMatch).firstOrNull,
    ];
    return switch (letters) {
      [] => name.trim().characters.take(1).string,
      [final only] => _upper(only),
      [final first, ..., final last] => _upper(first) + _upper(last),
    };
  }

  // Browsers make two letters of some, for example "SS" of "ß".
  static String _upper(String letter) => letter.toUpperCase().characters.first;
}

/// Who is signed in, for the lower end of the side panel. The whole card is a button.
class PersonCard extends StatelessWidget {
  /// Creates the card.
  const PersonCard({
    required this.id,
    required this.name,
    required this.onTap,
    this.detail,
    super.key,
  });

  /// The id of the person, see [PersonAvatar.id].
  final String id;

  /// The name of the person.
  final String name;

  /// Shown below the name, for example the email address.
  final String? detail;

  /// Called when the card is pressed.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;

    return TextButton(
      onPressed: onTap,
      style: rowButtonStyle(
        context,
        minHeight: AppSizes.listRow,
        padding: const EdgeInsets.all(12),
        background: colors.muted,
      ),
      child: Row(
        spacing: 12,
        children: [
          PersonAvatar(id: id, name: name),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The page behind the card shows long names and addresses in full.
                Text(
                  name,
                  style: text.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (detail case final detail?)
                  Text(
                    detail,
                    style: text.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
