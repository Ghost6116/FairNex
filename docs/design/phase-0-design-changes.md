# Phase 0: changes from the Figma designs

Status: merged into the plan "FairNex Phase 0 (Setup): plan" and approved by the owner on
2026-12-22, with the corrections below. Everything not mentioned here stays as the plan says (toolchain
pins, Supabase CLI 3 fixes, slice order, review workflow, Windows risks, the owner's steps).

**Why:** Phase 0 builds `app_ui` and both app shells. Building them to match the designs now costs
little; restyling every screen later costs a lot.

## Corrections after checking Flutter 3.50.4 and material_ui 1.14.0

Where this list and the text below differ, this list is right.

- **Fonts** go in `packages/app_ui/lib/assets/fonts/`, and each app also declares a `Roboto` family
  that points at them. Bundling alone does not stop Flutter web from downloading Roboto.
- **Network check:** no request to any Google address, on a build with `--no-web-resources-cdn`. The
  drawing engine would otherwise load from `www.gstatic.com`.
- **Side panel:** our own 264 px widget, not `NavigationRail(extended: true)`.
- **Bottom bar:** 64 px plus the safe area, because Flutter adds the safe area on top.
- **Buttons:** set standard density, or desktop browsers shrink 48 px to 40 px.
- **Label above the text field and the teal FAB shadow** need small widgets (Phase 1), not a theme.
- **Navigation text** also changes in `docs/ARCHITECTURE.md`, `docs/phases/phase-0-setup.md` and
  `packages/app_ui/README.md`.
- **Decision record** is `docs/decisions/0003-design-system.md`.
- **Figma permission** rules are `mcp__plugin_design_figma` and `mcp__plugin_figma_figma`.

## Slice 0: Groundwork

- Commit the design files the owner added: `docs/DESIGN.md`, `docs/design/tokens.json`,
  `docs/design/phase-0-design-changes.md`, `.claude/rules/ui-design.md`.
- `CLAUDE.md`
  - "What lives where": add `docs/DESIGN.md — Figma link, screen list, tokens and component map`.
  - Platform notes, web user app: replace "bottom NavigationBar under 600 px wide,
    NavigationRail above" with "bottom NavigationBar under 600 px, NavigationRail from 600 px,
    264 px side panel from 1200 px".
- `apps/user_app/CLAUDE.md`: the same three-tier shell line, and `settings` → `account` in the
  features list (the route, the tab and the designs all say Account).
- New decision record with the next free number, for example
  `docs/decisions/0004-design-system.md`: tokens come from Figma through `tokens.json`; an
  explicit colour scheme instead of a seed; bundled Plus Jakarta Sans; three-tier navigation; a
  dark side panel for the admin app.
- `MEMORY.md`: add the entries at the end of this file.

## Slice 2: app_ui

Replace "Material 3 light and dark themes from #0F766E" with:

- **Colours:** an `AppColors` ThemeExtension with all 27 tokens for light and dark from
  `tokens.json`, plus an explicit `ColorScheme` using the mapping in `docs/DESIGN.md` section 2.
  No `ColorScheme.fromSeed`, so the colours are exact.
- **Font:** `packages/app_ui/assets/fonts/` holds `PlusJakartaSans-Regular.ttf`, `-Medium`,
  `-SemiBold` and `-Bold` (weights 400, 500, 600, 700) and `OFL.txt`. They are declared under
  `flutter: fonts:` in the app_ui pubspec and used with `package: 'app_ui'`. The owner downloads
  the files (see the handoff prompt). If they are missing when Slice 2 starts, stop and ask.
- **Type:** `AppTypography` with the 10 styles and the `TextTheme` roles from DESIGN.md section 3.
  Amount styles use tabular figures if the font has them.
- **Spacing and radii:** `AppSpacing` and `AppRadii` from `tokens.json` (replace any invented
  scale).
- **Component themes:** filled, tonal and outlined buttons (outline `border/strong`) at 48 and
  36 px, a danger button style, chips, input decoration (filled `bg/muted`, 1 px
  `border/strong`, radius 14), switch, navigation bar, navigation rail, app bar, FAB and icon
  buttons.
- **AppScaffold:** three tiers. Under 600 px a `NavigationBar`; 600 to 1199 px a
  `NavigationRail`; from 1200 px a 264 px side panel, for example `NavigationRail(extended: true)`
  with a leading brand slot and a trailing slot. The panel shows only the destinations in Phase 0;
  the Add expense button and sync status come in Phase 1. All labels are passed in, so app_ui
  still contains no words.
- **Tests,** added to the planned ones:
  - every `AppColors` value in both modes equals `../../docs/design/tokens.json`, and every
    `AppTypography` size, line height and weight equals it too;
  - widths 599, 600, 1199 and 1200 px pick bar, rail, rail and side panel;
  - the planned contrast guideline test, light and dark (the Figma tokens were fixed to pass it);
  - the theme's font family is the bundled one.
- New `packages/app_ui/CLAUDE.md` (the plan already creates one): "Read docs/DESIGN.md. Values
  come from docs/design/tokens.json. Change Figma first, then tokens.json, then this package."

## Slice 3: user_app identity

- `web/manifest.json`: `theme_color` `#0F766E` (already planned) and `background_color`
  `#F6F7F4` (`bg/canvas`).
- `web/index.html`: `<meta name="theme-color" content="#0F766E">`.

## Slice 4: user_app shell

- Placeholder folder `features/account/` instead of `features/settings/`, to match `/account`,
  the tab label and the designs. Update `docs/ARCHITECTURE.md` to match.
- Tabs in this order: Groups, Friends, Activity, Account (matches M03). From 1200 px the side panel
  shows the same four; Search and Reports join it in Phase 3 (W03 shows the final six).
- Visual check in Chrome at 390, 800 and 1440 px against M03 and W03: shell, spacing and colours
  only, since the screens are still placeholders. Attach the three screenshots to the pull request.
- Font check: in Chrome DevTools > Network, confirm that nothing loads from `fonts.gstatic.com`
  or `fonts.googleapis.com`. Write the result in MEMORY.md. This answers the plan's open question
  about Roboto. If something still loads, record what loads and fix it before the first public
  web release.

## Slice 5: admin_web

- Add `app_ui` as a dependency, so the admin app uses the same theme and font.
- The `/sign-in` placeholder uses the A01 card look (FairNex mark, "Admin" badge, a line saying
  sign-in arrives in Phase 4) and still has no form or button, as the plan says. The dark side
  panel and all modules come in Phase 4.

## Slice 7: CI and docs

- README: one line pointing to `docs/DESIGN.md`.

## Slice 8: gate

Add to the gate report: the app_ui token test passes, and the shell matches M03 and W03 at the
three widths (screenshots in the pull request).

## Plan text to update

- Remove the assumption "The generated Material green may differ slightly from #0F766E": the
  colours are now exact.
- Open question "Fonts: bundle the font before the first public web release?" becomes a decision:
  bundle Plus Jakarta Sans in app_ui now.
- No new package is needed (no `google_fonts`).
- New open questions (none block Phase 0): logo, icon package, official Google and Apple sign-in
  buttons, announcements in two languages, admin idle timeout, one theme control on mobile and
  web. Details are in `docs/DESIGN.md` section 10.

## Optional: Figma MCP permissions

If Figma is connected to Claude Code as a server named `figma`, add this to the `ask` list in
`.claude/settings.json` so every Figma call needs the owner's OK and the monthly budget is
protected:

```json
"mcp__figma"
```

If you installed Figma's plugin instead, run `/mcp` to see the server's name and use
`mcp__<that name>`.

## MEMORY.md entries

Under "Decisions":

```markdown
- Design (22 Dec 2026): Figma file https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy
  (pages Foundations, Mobile app, Web app + Admin). Map and rules: docs/DESIGN.md. Values:
  docs/design/tokens.json. Change Figma first, then tokens.json, then app_ui.
- Brand: teal #0F766E (dark mode #2DD4BF) on canvas #F6F7F4. Font Plus Jakarta Sans (OFL),
  bundled in app_ui, no runtime font downloads.
- Navigation: bottom bar under 600 px, rail from 600 px, 264 px side panel from 1200 px.
  The admin side panel uses the dark colour set.
- Figma MCP: Starter plan, View seat, about 20 tool calls a month for the whole account.
  Ask the owner before any call.
```

Under "Open questions for the owner", replace `- [ ] Logo and brand colours` with:

```markdown
- [x] Brand colours (teal, see docs/DESIGN.md)
- [ ] Logo (the "F" square is a placeholder)
- [ ] Icon package (Material outlined or a Lucide package), decide in Phase 1
- [ ] Official Google and Apple sign-in buttons
- [ ] Announcements in English and German (data model has one title and body)
- [ ] Admin idle sign-out time (designed as 15 minutes)
- [ ] One theme control (System, Light, Dark) on mobile and web Account
```
