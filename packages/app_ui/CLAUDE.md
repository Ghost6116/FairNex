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
- Test every widget in light and dark, at 200% text with German labels, and at each navigation tier it
  appears in. Layout tests call `loadBundledFont()`, so text has its real width; contrast tests must
  not (the reason is in `test/support/bundled_font.dart`).

## Known behaviour
- Material limits the labels of the bottom bar to 130% text scale. A label that is still too wide ends
  in "…", and a long press shows it in full. The rail and the side panel follow the user's text size.
- Material's bottom bar never reports an overflow, and Flutter's contrast check finds no text in the bar
  or the rail. The tests measure both directly.

## Commands
- `flutter test`
