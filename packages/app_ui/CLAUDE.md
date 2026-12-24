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
- When another layout moves a `LabeledField`, for example in a window that becomes narrow, the web engine builds a
  new input for it. The field takes the focus again by itself and keeps the caret, if a `GlobalKey` keeps its state.
- The focus ring of a button lies outside of it, up to 4 px. Leave that much room where something clips. Rows
  that are buttons (`rowButtonStyle`) have it inside, because they lie close together.
- `PageOrDialog` belongs on the navigator of the whole app (`parentNavigatorKey` in go_router), so it covers
  the navigation. Page or dialog is decided when it opens; a dialog needs at least 600 x 500 px. A dialog in a
  window that becomes narrow turns into a page and builds its content again: keep controllers above the
  `PageOrDialogFrame`.
- Pages and dialogs from `PageOrDialog` and `showPageOrDialog` keep the focus of the keyboard inside. Flutter
  alone gives it to the app below when a form is opened by its address.
- `showPicker` puts the current choice on top when the list has a search. The other options keep their order.
- Long German words carry a soft hyphen (`\u00ad` in the ARB files), so that they are divided in the right
  place. Phones show a hyphen there, browsers only divide the word. Some screen readers read it aloud: give them
  `spoken(text)`. The widgets here do that themselves. In tests, `find.text` needs the soft hyphen too.
- `hasLargeText(context)` is true from 150% text. Then put things below each other instead of next to each
  other.
- A click next to a dialog, or Escape, closes `showPageOrDialog`, but not `PageOrDialog`: that one usually holds
  a form, and neither may throw away what somebody has typed. As a page on phones, both close with their buttons
  and with "back".
- "Cancel" and "Close" in dialogs come from Flutter's own translations, so they need no parameter.
- `PersonAvatar` counts its colour from the letters of the id. Another formula would give everybody another
  colour; `hashCode` differs between phones and browsers.
- `StatusCard` and `StatusLine` are not read aloud by themselves. A screen that wants that adds a live region.
- `AppScaffold` lets the Tab key leave a page that has nothing to press. Flutter alone would stay in it.
- `ProgressButton` blocks only itself. "Done" on the keyboard still calls `onSubmitted`, so the screen's
  handler returns early while it is busy. The ring never stops turning: in tests use `pump`, because
  `pumpAndSettle` runs into its time limit.

## Commands
- `flutter test`
