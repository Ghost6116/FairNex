# app_ui

Shared theme, design tokens and widgets for `apps/user_app` and `apps/admin_web`. The design is
described in `docs/DESIGN.md`, and the values come from `docs/design/tokens.json`. One
differs on purpose: the bottom bar is 64 px plus the safe area (`docs/DESIGN.md` section 4).

| Use | For |
| --- | --- |
| `AppTheme.light`, `AppTheme.dark` | the Material 3 themes |
| `AppColors.of(context)` | colours Material has no role for: owed, owing, avatars, hints |
| `AppTypography` | text styles by their Figma names, including the amount styles |
| `AppSpacing`, `AppRadii`, `AppSizes`, `AppBreakpoints` | spacing, corners, sizes, layout widths |
| `AppButtonStyles.small(context)`, `.danger(context)` | the button variants a theme cannot hold |
| `AppScaffold` | NavigationBar under 600 px, NavigationRail from 600 px, 264 px side panel from 1200 px |

Font: Plus Jakarta Sans, bundled in `lib/assets/fonts/` under the SIL Open Font License 1.1.

Coming in phase 1, when screens first need them: elevation tokens, the text field with its label
above, and widgets for avatars, sync status and amounts (green owed to you, orange you owe, plus
words; list amounts are Body/Strong with tabular figures, so columns line up). Empty states follow in
phase 2.
