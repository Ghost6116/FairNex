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
| `AppScaffold` | NavigationBar under 600 px, NavigationRail from 600 px, 264 px side panel from 1200 px with places for a brand, a status and the person |
| `AppIcons` | the icons, named by what they mean |
| `FairNexLogo`, `FairNexBrand` | the logo mark: on its tile, on a light tile for teal pages, or without a tile; the tile with the name next to it |
| `LabeledField` | a text field with its label above and help or an error below |
| `ProgressButton` | the main button of a form, with a ring while the work runs |
| `FormFrame` | a page with a form: scrolls above the keyboard, at most 480 px wide |
| `SelectField` | looks like `LabeledField`, but is a button that opens a list |
| `ReadOnlyField` | a value in a form that cannot be changed there |
| `showPicker` | the list behind a `SelectField`, with a search that ignores case and accents |
| `PageOrDialog`, `showPageOrDialog` | a full page on phones, a dialog in windows of at least 600 x 500 px; the first is a page for go_router, the second needs no address |
| `PageOrDialogFrame` | what both of them show: title, close button, content, main button |
| `SettingsCard`, `SettingsTile` | a card with rows: name and arrow, if wanted with an icon and the current value |
| `StatusCard`, `StatusLine` | how something stands, for example the sync: icon, words and a tone |
| `PersonAvatar`, `PersonCard` | a circle with initials; the same with name and address for the side panel |
| `hasLargeText`, `spoken` | whether the text is so large that columns no longer fit; a text without soft hyphens for screen readers |

Fonts, both bundled in `lib/assets/fonts/`: Plus Jakarta Sans (SIL Open Font License 1.1) for text and
Lucide 1.96.0 (ISC, some icons MIT) for icons. The apps show both licences on their licence page.

Coming in phase 1, when screens first need them: elevation tokens, and widgets for groups and amounts
(green owed to you, orange you owe, plus words, in `AppTypography.amountSmall`). Empty states follow in
phase 2.
