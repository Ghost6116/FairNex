# 0003 — Design system: tokens from Figma, exact colours, bundled font

Date: 2026-12-22 · Status: accepted

## Context
All screens are designed in Figma (`docs/DESIGN.md`). Both apps must match them, stay readable in light
and dark, work offline, and not send visitors' IP addresses to other companies.

## Decision
- **Tokens:** Figma decides, `docs/design/tokens.json` is the copy in the repo, `packages/app_ui`
  implements it, and app_ui's tests compare every value with that file.
- **Colours:** an explicit `ColorScheme` plus an `AppColors` theme extension. No
  `ColorScheme.fromSeed`, because it only comes close to the chosen colours.
- **Font:** Plus Jakarta Sans (SIL Open Font License 1.1), bundled in
  `packages/app_ui/lib/assets/fonts/`. No `google_fonts` package.
- **No requests to Google from the web apps:** each app's own pubspec also declares a family named
  `Roboto` that points at the bundled font, and web builds use `--no-web-resources-cdn`. Without the
  first, Flutter web downloads Roboto at every start; without the second, it loads its drawing engine
  from Google.
- **Navigation:** bottom bar under 600 px, rail from 600 px, 264 px side panel from 1200 px. The side
  panel is our own widget, because an extended `NavigationRail` cannot hold a fixed width or
  highlight a whole row.
- **Admin app:** same theme on a light page, with a side panel in the dark colours (phase 4), so nobody
  mistakes it for the user app.

## Alternatives considered
- **Seed colour**: less code, but the colours differ from the designs and their contrast is not the one
  checked in Figma.
- **`google_fonts`**: easy, but downloads at run time.
- **Fonts in `packages/app_ui/assets/`**: the usual place, but an app can only point at package files
  under `lib/`, which the `Roboto` entry needs.

## Consequences
- A colour or size change touches Figma, `tokens.json` and app_ui, in that order.
- Characters the font lacks (emoji, Hindi, Arabic, Chinese) still make Flutter web fetch a font from
  Google. This starts to matter in phase 1, when users can type names. Open question in MEMORY.md.
