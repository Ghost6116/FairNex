# app_ui — shared theme, design tokens and widgets

Read `docs/DESIGN.md` before any change. The exact values are in `docs/design/tokens.json`.

## Rules
- Change Figma first (ask the owner), then `tokens.json`, then this package. `test/tokens_test.dart`
  compares the colours, text styles, fonts, radii, spacing, sizes and breakpoints with that file.
  Elevation comes in phase 1.
- No words in this package. Widgets take every visible text and semantic label as a parameter; the
  apps pass translated text from their ARB files.
- Material comes only from `package:material_ui/material_ui.dart`, in tests too.
- No router, database, backend or `expense_core` dependency. Amounts arrive as formatted text.
- The font files stay under `lib/assets/fonts/`, because the apps' pubspecs point at them
  (`docs/decisions/0003-design-system.md`).
- Icons are only `static const` plain `IconData` in `AppIcons`, so a release build can drop the ones
  that no app uses. To add one: name it by its meaning, write the Lucide name in the comment, and copy
  its code point into `test/support/lucide_codepoints.json`.
- The Lucide font, its licence and that list come from one version of the npm package `lucide-static`.
  Replace all three together, after a check of the package's integrity value.
- A licence file starts with one title line and an empty line, and has LF line ends. Otherwise the
  licence page of the apps does not show it. `test/licenses_test.dart` checks this.
- The logo is never recoloured, turned or stretched. Its rules are in `docs/DESIGN.md`, section 6.
- Test every widget in light and dark, at 200% text with German labels, and at each navigation tier it
  appears in. Layout tests call `loadBundledFont()`, so text has its real width; contrast tests must
  not (the reason is in `test/support/bundled_font.dart`).

## Known behaviour
- Material limits the labels of the bottom bar to 130% text scale. A label that is still too wide ends
  in "…", and a long press shows it in full. The rail and the side panel follow the user's text size.
- Material's bottom bar never reports an overflow, and Flutter's contrast check finds no text in the bar
  or the rail. The tests measure both directly.
- `LabeledField` reads an error aloud when it appears. The same words a second time are silent, unless the
  screen counts up `errorCount` with every error.
- `LabeledField` keeps the focus on Enter, and takes it back from a button when `errorCount` grows. A
  screen never calls `requestFocus` for an error. On the web, a field that loses and regains the focus at
  once stays without the browser's focus, and what people type is lost. Widget tests cannot see that:
  check a new kind of form in Chrome, with real key events.
- The focus ring of a button lies outside of it, up to 4 px. Leave that much room where something clips.
- `ProgressButton` blocks only itself. "Done" on the keyboard still calls `onSubmitted`, so the screen's
  handler returns early while it is busy. The ring never stops turning: in tests use `pump`, because
  `pumpAndSettle` runs into its time limit.

## Commands
- `flutter test`
