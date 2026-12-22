---
paths:
  - "packages/app_ui/**"
  - "apps/user_app/lib/**"
  - "apps/admin_web/lib/**"
---

# UI and design

- The designs are in Figma. `docs/DESIGN.md` is the map (screens, node links, component mapping)
  and `docs/design/tokens.json` holds the exact values. Read both before you build or change a
  screen.
- Use app_ui tokens and themes (`AppColors`, `AppTypography`, `AppSpacing`, `AppRadii`). Never
  write a hex colour, font size, radius or shadow in a feature widget.
- Missing token: change Figma first (ask the owner), then tokens.json, then app_ui. Never invent a
  colour in code. The app_ui tests compare every token with tokens.json.
- Text keeps 4.5:1 contrast (no green amounts on `bg/muted` in light mode: 4.44); outlines that identify a control keep 3:1. `text/tertiary` is the
  lightest text colour allowed. Owed vs owing always has a text note next to the coloured amount.
- Navigation: bottom bar under 600 px, rail from 600 px, 264 px side panel from 1200 px. Dialogs on
  wide screens, full screens on phones (see DESIGN.md section 5).
- Fonts come only from the bundled Plus Jakarta Sans in `packages/app_ui/lib/assets/fonts/`. No
  `google_fonts`, no font URLs. Keep the `Roboto` entry in each app's pubspec: it stops a Google
  download.
- People, emails and amounts in the designs are made up. Do not copy them into the app; tests may
  reuse them (DESIGN.md section 8).
- Figma MCP calls are scarce (about 20 a month for the whole account). Ask the owner before any
  Figma call, use at most one read call per work slice, only for a frame in DESIGN.md, and never
  write to the Figma file unless the owner asks.
