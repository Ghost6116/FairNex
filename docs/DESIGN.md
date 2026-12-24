# FairNex design

**Finding:** every FairNex screen is designed in one Figma file, built from shared tokens and
components. `packages/app_ui` turns those tokens into the Flutter theme, so the apps match the
designs without anyone copying hex codes by hand.

**Why it exists:** Claude Code and humans need the same answer to "what does this look like?"
without spending the small Figma tool-call budget. This file is the map: where each screen is,
which token to use, and which Flutter widget each Figma component becomes.

**Where it is used:** `packages/app_ui` (theme, tokens, shared widgets), every screen in
`apps/user_app` and `apps/admin_web`, the `.claude/rules/ui-design.md` rule, and the app_ui
tests that compare code values with `docs/design/tokens.json`.

## 1. The Figma file

- File: [FairNex UI - Mobile and Web](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy) ·
  file key `RsniiHYORGOGUhVOWPEhAy`
- Pages (the Starter plan allows three):
  - **Foundations**: colours, text styles, icons and all components (frame `1:67`)
  - **Mobile app**: 15 screens, 390 × 844
  - **Web app + Admin**: two sections, the user web app (13 screens) and FairNex Admin
    (14 screens), all 1440 × 960
- Pictures of all 42 screens, of the Foundations page and of the logo board (PNG, 2x, exported on
  23 Dec 2026) are in the owner's folder, not in this public repo. Look there before any Figma call.
- Colour variables: collection `FairNex colors` (light) and `FairNex colors (dark)`. The Starter
  plan allows one mode per collection, so dark is a second collection with the same names.
- Font: **Plus Jakarta Sans** (SIL Open Font License 1.1).
- Every colour in every screen is bound to a variable, and every text uses Plus Jakarta Sans
  (checked on 22 Dec 2026 across all 42 screens: 0 unbound colours, 2,067 texts).

### Source of truth

1. **Figma** decides the look.
2. **`docs/design/tokens.json`** is the copy in the repo. It holds the exact values.
3. **`packages/app_ui`** implements them, and its tests fail if a value drifts from tokens.json.

To change a colour, size or font: change Figma first, then tokens.json, then app_ui, in the same
pull request as any screen that needs it. Never invent a colour or size in a feature widget.

## 2. Colours

Names are the Figma variable names. The Flutter column is the suggested mapping.

| Token | Light | Dark | Flutter |
| --- | --- | --- | --- |
| brand/primary | `#0F766E` | `#2DD4BF` | `ColorScheme.primary` |
| brand/on-primary | `#FFFFFF` | `#042F2E` | `onPrimary` |
| brand/primary-container | `#CCFBF1` | `#123F3B` | `primaryContainer` |
| brand/on-container | `#115E59` | `#99F6E4` | `onPrimaryContainer` |
| bg/canvas | `#F6F7F4` | `#0B0F0E` | `AppColors.canvas`, scaffold background |
| bg/surface | `#FFFFFF` | `#141A19` | `surface` (cards, sheets, dialogs) |
| bg/muted | `#EEF2EF` | `#1E2725` | `surfaceContainerHighest` (fields, chips, icon bubbles) |
| border/subtle | `#E3E8E5` | `#2B3532` | `outlineVariant` (card edges, dividers) |
| border/strong | `#808D88` | `#6F7C77` | `outline` (field and ghost-button outlines, radios) |
| text/primary | `#101816` | `#EEF3F1` | `onSurface` |
| text/secondary | `#4E5B56` | `#9DAAA5` | `onSurfaceVariant` |
| text/tertiary | `#63706B` | `#87948F` | `AppColors.textTertiary` (dates, hints, captions) |
| status/positive | `#15803D` | `#4ADE80` | `AppColors.positive` ("owes you", "you lent") |
| status/positive-bg | `#DCFCE7` | `#123222` | `AppColors.positiveContainer` |
| status/negative | `#C2410C` | `#FB923C` | `AppColors.negative` ("you owe"), also `error` |
| status/negative-bg | `#FFEDD5` | `#3A2010` | `AppColors.negativeContainer` |
| avatar/{teal,coral,violet,amber,sky}-bg and -fg | see tokens.json | see tokens.json | `AppColors.avatarTones` |
| overlay/scrim | `#101816` at 48% | `#000000` at 64% | `AppColors.scrim` (behind dialogs) |

`ColorScheme` has more roles than the designs name. They use the same tokens: `secondary` and
`tertiary` = brand/primary, their containers = brand/primary-container (Material uses these for tonal
buttons, selected chips and the tab highlight), `onError` = bg/surface, `errorContainer` =
status/negative-bg, every other surface level = bg/surface.

The logo has colours of its own, the same in light and dark mode. All but one equal a token above, so
only that one was added: `logo/mint-strong` `#14B8A6`, `AppColors.logoMintStrong`. The others that the
apps use are `logo/teal` (light brand/primary), `logo/white` (light brand/on-primary) and `logo/mint`
(dark brand/primary).

### Contrast (WCAG 2.2)

- Every text colour meets 4.5:1 on surface, canvas and muted, with one exception: light
  `status/positive` on `bg/muted` is 4.44. Do not put green amounts on `bg/muted`, or darken the
  green in Figma first (`#147D3B` gives 4.62).
  The tightest pairs are amber text on its badge (4.51), negative on its tint (4.52) and positive
  on its tint (4.57). `text/tertiary` is the lightest text colour allowed.
- `border/strong` meets 3:1 against surface, canvas and muted, so field outlines, ghost buttons, radios and
  the switch track are visible. `border/subtle` is decoration only, and nothing depends on it.
- Owed and owing never rely on colour alone: every coloured amount has a text note next to it
  ("owes you", "you owe", "you lent", "settled up").
- These values were fixed in Figma on 22 Dec 2026. The first draft's `text/tertiary` failed 4.5:1.

## 3. Type

One family, four weights: 400, 500, 600, 700. Sizes are logical pixels.

| Style (Figma) | Size / line | Weight | Spacing | Used for | Suggested TextTheme role |
| --- | --- | --- | --- | --- | --- |
| Hero | 52 / 60 | 700 | -1.2 | Web sign-in headline | `displayLarge` |
| Display | 32 / 40 | 700 | -0.6 | Brand name on welcome screens | `headlineLarge` |
| Title/Large | 24 / 32 | 700 | -0.4 | Screen and page titles | `headlineSmall` |
| Title/Medium | 18 / 24 | 600 | -0.2 | Section and card titles, app bar | `titleLarge` |
| Body/Regular | 15 / 22 | 400 | 0 | Default text | `bodyLarge`, `bodyMedium` |
| Body/Strong | 15 / 22 | 600 | 0 | Row titles, large button labels | `labelLarge`, `titleSmall` |
| Caption | 13 / 18 | 500 | 0 | Subtitles, helper text, small buttons | `bodySmall`, `labelMedium` |
| Label | 12 / 16 | 600 | 0.2 | Tabs, badges, table headers | `labelSmall` |
| Amount/Large | 36 / 44 | 700 | -0.8 | Main amount on a screen | `AppTypography.amountLarge` |
| Amount/Medium | 20 / 26 | 700 | -0.3 | Amounts on cards | `AppTypography.amountMedium` |
| Body/Strong with tabular figures | 15 / 22 | 600 | 0 | Amounts in lists | `AppTypography.amountSmall` |

- Bundle the font in `packages/app_ui/lib/assets/fonts/` (static TTFs for 400/500/600/700 plus
  `OFL.txt`). Each app's pubspec also declares a `Roboto` family that points at it, because Flutter
  web otherwise downloads Roboto from Google (`docs/decisions/0003-design-system.md`). No
  `google_fonts` package. The app font is never downloaded at run time, so it works offline and
  tells Google nothing. One gap is still open: for characters the font lacks (emoji, Hindi, Arabic,
  Chinese), Flutter web fetches a font from Google. See the open question in MEMORY.md.
- Amounts use tabular figures (`FontFeature.tabularFigures()`), so columns of money line up. The
  bundled font has them.
- Mind the names: the Figma style Title/Large is Flutter's `headlineSmall`, and Title/Medium is
  Flutter's `titleLarge`.
- Avatar initials are 0.375 × the avatar diameter. In Figma, resized avatars scale their initials,
  so those 78 text layers have no text style. That is expected.

## 4. Shape, spacing, size, elevation

- **Radius**: badge 999 (pill) · chip 18 · large button 14 · small button 10 · field 14 ·
  card 20 · hero card and dialog 24 · sign-in card 28 · group avatar 12 · icon button and FAB 20 ·
  table row 10.
- **Spacing scale**: 2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 40, 48, 56, 64. Mobile screen
  padding 16 (forms 24); web content padding 32; card padding 16 (large cards 24); gap between
  cards 16; gap between page sections 24.
- **Page edges on a phone (M03)**: cards start 16 px from the edge; page titles and section text
  start at 20 px.
- **Sizes**: large button 48 · small button 36 · chip 36 · field box 52 · list row 64 ·
  settings row 52 · app bar 56 · bottom nav 84 (with safe area; in Flutter 64 plus the safe area) ·
  side panel 264 · FAB 60 · icon button 40 · icons 24 (20 when small, also in small buttons), 2 px
  stroke · avatar 40 (32, 72, 96).
- **Forms (M02, W01)**: label, 6 px, field box, 6 px, help or error. 16 px between two fields.
- **Keyboard focus**: buttons get a ring in `brand/primary`, 2 px wide, with a gap of 2 px. Fields get their
  2 px outline. The ring is our choice, no picture shows a focus. Material only tints the button, with a
  contrast of about 1.2:1.
- **Elevation**: almost flat. Only the FAB (0/8/20, teal at 32%) and dialogs (0/24/48, near-black
  at 18%) cast shadows. Cards use `border/subtle` instead of shadows. Dialogs use Material's shadow of
  elevation 24, which comes close.

## 5. Layout

| Width | Navigation | Figma reference |
| --- | --- | --- |
| under 600 px | bottom `NavigationBar`, FAB for Add expense | M03 |
| 600 to 1199 px | `NavigationRail` | none (follows the rule) |
| 1200 px and up | 264 px side panel: brand, Add expense button, destinations, sync status, profile | W03 |

- Mobile tabs: Groups, Friends, Activity, Account. The wide side panel adds Search and Reports
  (Phase 3). On phones, Search is in the Groups header and Reports is in Account.
- On wide screens, Create group, Add expense and Settle up open as dialogs over the current page
  (W05, W07, W09). On phones they are full screens (M05, M08, M10). `PageOrDialog` decides that once, when it
  opens, so turning a phone never loses what somebody has typed. A dialog needs a window of at least 600 x
  500 px: a phone on its side gets the full screen too.
- On phones only the four tab pages show the bottom bar. Every page below them has the whole window (M04,
  M07). The rail and the side panel always stay.
- Page titles from 1200 px start 32 px from the side panel, in an area 84 px high (W03).
- Forms that fill a page have 24 px at the sides and the main button at the bottom (M01, M02). On tablets
  they stay in the middle, at most 480 px wide. The 480 is our choice: no tablet is designed.
- Admin: desktop-first, must still work at 1024 px. The admin side panel uses the **dark** colour
  set on a light page, so the admin app never looks like the user app.

## 6. Components → Flutter

Figma components live on the Foundations page. Build each one in `app_ui` in the phase that first
needs it.

| Figma component | Flutter (`packages/app_ui`) | Phase |
| --- | --- | --- |
| Colour variables | `AppColors` ThemeExtension (light, dark) + explicit `ColorScheme` | 0 |
| Text styles | `AppTypography` + `TextTheme` | 0 |
| Button: Primary, Secondary, Ghost, Danger × Large, Small | `FilledButton`, `FilledButton.tonal`, `OutlinedButton` (border/strong, text/primary), danger style helper; heights 48/36 | 0 (themes) |
| Chip: Default, Selected | `ChoiceChip` / `FilterChip` theme | 0 (theme) |
| Text field | `LabeledField`: label above the box, help or error below. The box comes from `InputDecorationTheme`: filled `bg/muted`, 1 px `border/strong`, radius 14 | 0 (theme), 1 |
| Switch | `Switch`; its colours come from the `ColorScheme` | 0 (theme) |
| App bar | `AppBarTheme`: 56 high, canvas colour, Title/Medium. For sub-pages. The four tab pages use `TabAppBar` in user_app: Title/Large, always on the left | 0 |
| Bottom nav | `NavigationBarTheme` inside `AppScaffold`; indicator `primary-container`; icon and label of the open tab `on-container`, plus the bar described below | 0, 1 (bar) |
| Side nav (web) | `AppScaffold` side panel, exactly 264 px, own widget (not an extended `NavigationRail`). Its parts: `FairNexBrand`, the destinations, `StatusLine`, `PersonCard` | 0 (destinations only), 1 (the rest, Add expense) |
| FAB | `FloatingActionButtonThemeData`: 60, radius 20. The teal shadow needs a small widget | 0 (theme), 1 (shadow) |
| Icon button: Plain, Tonal | `IconButton`, `IconButton.filledTonal` | 0 (theme) |
| Avatar | `PersonAvatar(id, name, size)`; it finds the initials and the tone itself, the tone from a stable hash of the id | 1 |
| Group avatar | `GroupAvatar(icon, tone)` | 1 |
| List row: Positive, Negative, Neutral | `BalanceTile` (title, subtitle, note text + coloured amount) | 1 |
| Expense row | `ExpenseTile` (date, category icon, title, payer line, note + amount) | 1 |
| Settings row: Chevron, Switch | `SettingsTile` in a `SettingsCard`. Only with a chevron so far | 1 |
| Status bar | not built (the OS draws it) | none |
| Badge: Positive, Negative, Warning, Info, Neutral, Brand | `StatusBadge(label, tone)` | 4 |
| Admin side nav | admin shell side panel using dark `AppColors` | 4 |
| Icons (outline, 24 px, 2 px stroke) | `AppIcons`: the Lucide font, named by meaning | 1 |
| Logo: Tile, Light tile, Plain | `FairNexLogo(size, style)` | 1 |
| none: button that is working | `ProgressButton`: a ring instead of the words, same size | 1 |
| none: page with a form | `FormFrame` (section 5) | 1 |
| none: page on phones, dialog on wide screens | `PageOrDialog`, `showPageOrDialog`, both with a `PageOrDialogFrame` | 1 |
| none: field with a list behind it (M02) | `SelectField`, and `showPicker` for the list | 1 |
| none: value in a form that cannot be changed | `ReadOnlyField`: pale outline, no button | 1 |
| none: sync status (W03, W13) | `StatusCard`, `StatusLine` | 1 |

**Icons** are decided: the official Lucide font, as a file in app_ui
(`docs/decisions/0005-phase-1-packages.md`). Two of them differ from the pictures: "Sign out" has its
own icon instead of the lock in M14, and Lucide's bin now has two lines. Icons that no picture shows
yet: sync, offline, warning, info.

**Logo** is decided: A, "Even split", a coin cut into two equal halves. Rules from the logo board: at
least 16 px with a tile and 24 px without one, a quarter of its size free around it, never stretched,
turned, recoloured or with a shadow. Tile on light and dark pages, Light tile on teal, Plain only on
light backgrounds. The name next to it is text: "FairNex", in near-black (white on teal).

**The open tab** has a bolder label and a small bar in `brand/primary`, 3 px thick and fully round: under the
icon in the bottom bar and the rail, before the icon in the side panel. The pictures do not have it. It is
there because the highlight of the design has a contrast of only 1.13:1 in light mode and 1.51:1 in dark
mode, too weak to be a sign on its own. The bell is not a tab icon: it is a button in the header.
With the keyboard, the destinations get the same ring as the buttons (section 4): around the highlight in the
bottom bar and the rail, around the whole row in the side panel.

Every widget takes its words as parameters. app_ui contains no hard-coded text, and all text comes
from the apps' ARB files. Amounts are always formatted by expense_core.

## 7. Screens

Links open the frame in Figma (`node-id`). Routes are suggestions; `docs/diagrams/user_diagram.md`
and the router decide. Phase = when the screen is built; `1c` and `1e` mean slices 9 and 12, and 16 to 27,
in `docs/phases/phase-1-core.md`.

Sign-in has two steps that are not in Figma: `/welcome/email` (type the address) and `/welcome/code` (type
the 8-digit code from the mail). How the app differs from M01 and W01:

- W01 starts at 1200 px, because its panel alone is 640 px wide. Below that, tablets included, the app
  shows M01, in the middle and at most 480 px wide.
- W01 has the email field in its card, so `/welcome` and `/welcome/email` look the same there.
- The mail holds a code, so no text speaks of a link.
- The people in the sample card are our own, and the card is marked "Example".
- The panel does not say "Works offline", but that FairNex keeps working without a connection. In a browser
  only an open tab does (`docs/ARCHITECTURE.md`, "Web specifics").
- After a sign-out that did not fully work, a `StatusCard` says so: in the place of the sample card on phones,
  above the card in wide windows.
- The open language is underlined. The pictures show no difference.
- The teal panel keeps its light colours in dark mode. No dark W01 is designed.
- The Google and Apple buttons, the "or" line and the line about terms are left out until they work.

How the app differs from the profile setup (M02, W02):

- "Sign out" in words instead of the arrow: there is no page to go back to. The title stands only once.
- No button for a photo until the storage for photos exists.
- The line below the email address says what it is for, and that friends do not see it.
- From 150% text the two fields next to each other in W02 stand below each other.

How it differs from Account (M14, W13):

- Everything that does not work yet is left out: photo, theme, notifications, reports, export, deleting the
  account.
- The sync status is on phones too, not only in W13, with a line of its own for every state.
- Tablets have one column, at most 640 px wide.
- The licences are a page of our own in the same style: the names of the packages in a card, and the texts in a
  dialog, on phones on a page.
- The colour of a person comes from their id, so it is not always the one in the pictures.

The side panel (W03) gets "Add expense", Search and Reports with the slices that build them. Editing the
profile, the lists for currency and language, and the question before a sign-out are not in Figma. They follow
M02, W05 and A06.

### Mobile (390 × 844)

| Frame | Node | Suggested route | Phase |
| --- | --- | --- | --- |
| [M01 Welcome](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-405) | 2:405 | `/welcome` | 1c |
| [M02 Profile setup](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-465) | 2:465 | `/profile-setup` | 1c |
| [M03 Groups (home)](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-541) | 2:541 | `/groups` | 0 shell, 1e content |
| [M04 Group detail](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-710) | 2:710 | `/groups/:groupId` | 1e |
| [M05 Create group](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-901) | 2:901 | `/groups/new` | 1e |
| [M06 Friends](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-1060) | 2:1060 | `/friends` | 0 shell, 1e |
| [M07 Friend detail](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-1194) | 2:1194 | `/friends/:friendId` | 1e |
| [M08 Add expense](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-1331) | 2:1331 | `/expenses/new` | 1e |
| [M09 Expense detail](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-1474) | 2:1474 | `/expenses/:expenseId` | 1e (comments: 2) |
| [M10 Settle up](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-1571) | 2:1571 | `/settle-up` | 1e |
| [M11 Activity](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-1657) | 2:1657 | `/activity` | 0 shell, 2 |
| [M12 Search](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-1789) | 2:1789 | `/search` | 3 |
| [M13 Reports](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-1919) | 2:1919 | `/reports` | 3 |
| [M14 Account](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=2-2046) | 2:2046 | `/account` | 0 shell, 1c |
| [M15 Groups, dark](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-761) | 3:761 | dark theme of `/groups` | 2 |

### Web app (1440 × 960)

| Frame | Node | Suggested route | Phase |
| --- | --- | --- | --- |
| [W01 Sign in](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-896) | 3:896 | `/welcome` | 1c |
| [W02 Profile setup](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-998) | 3:998 | `/profile-setup` | 1c |
| [W03 Groups (home)](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-1063) | 3:1063 | `/groups` | 0 shell, 1e |
| [W04 Group detail](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-1396) | 3:1396 | `/groups/:groupId` | 1e |
| [W05 Create group (dialog)](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-1708) | 3:1708 | `/groups/new` | 1e |
| [W06 Friends + detail panel](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-1953) | 3:1953 | `/friends/:friendId` | 1e |
| [W07 Add expense (dialog)](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-2252) | 3:2252 | `/expenses/new` | 1e |
| [W08 Expense detail](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-2472) | 3:2472 | `/expenses/:expenseId` | 1e |
| [W09 Settle up (dialog)](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-2678) | 3:2678 | `/settle-up` | 1e |
| [W10 Activity](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-2823) | 3:2823 | `/activity` | 2 |
| [W11 Search](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-3066) | 3:3066 | `/search` | 3 |
| [W12 Reports](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-3208) | 3:3208 | `/reports` | 3 |
| [W13 Account](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=3-3476) | 3:3476 | `/account` | 1c |

### FairNex Admin (1440 × 960, works at 1024)

| Frame | Node | Suggested route | Roles |
| --- | --- | --- | --- |
| [A01 Sign in](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=7-3491) | 7:3491 | `/sign-in` | everyone |
| [A02 Two-step check](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=7-3529) | 7:3529 | `/sign-in/code` | everyone |
| [A03 Overview](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=7-3558) | 7:3558 | `/overview` | all roles |
| [A04 Cost monitor](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=7-3752) | 7:3752 | `/cost` | all roles |
| [A05 Users](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=7-3937) | 7:3937 | `/users`, `/users/:userId` | super admin, support |
| [A06 Disable account (dialog)](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=7-4176) | 7:4176 | dialog on `/users/:userId` | super admin, support |
| [A07 Reports and moderation](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=7-4329) | 7:4329 | `/reports` | super admin, support |
| [A08 Announcements](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=8-3500) | 8:3500 | `/announcements` | super admin, support |
| [A09 Support inbox](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=8-3733) | 8:3733 | `/support` | super admin, support |
| [A10 App config](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=8-3933) | 8:3933 | `/config` | super admin |
| [A11 Sync and FX health](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=8-4178) | 8:4178 | `/health` | all roles |
| [A12 Audit log](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=8-4355) | 8:4355 | `/audit-log` | super admin |
| [A13 Admin accounts](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=8-4550) | 8:4550 | `/admins` | super admin |
| [A14 Access denied](https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy?node-id=8-4728) | 8:4728 | `/no-access` | not in `admin_users` |

Phase 0 builds only the admin `/sign-in` placeholder and an empty `/overview` (no form, per the
Phase 0 plan). Everything else in the admin app is Phase 4. Until then the text of the placeholder says
that nobody can sign in yet, instead of "Every sign-in attempt is logged" (A01).

The admin designs follow `docs/SECURITY_AND_PRIVACY.md`: users appear only as email, status,
dates and counts (`admin_v_users`). No screen shows an expense amount, description, note, receipt
or comment, and reported text appears only as the report's snapshot (A07).

## 8. Sample data

All people, emails and amounts in the designs are made up. Never copy them into the app. The
numbers add up, so they can be reused as test fixtures:

- Lisbon Trip 2026, 4 members, equal splits: dinner €96.00, tram €12.80 and boat tour €139.60
  paid by Ansh, pastries €15.60 paid by Jonas. Group spend €264.00, Ansh paid €248.40, his share is
  €66.00, so he is owed €182.40 = Lena €62.10 + Priya €62.10 + Jonas €58.20.
- These are pairwise balances, so "Simplify group debts" is off in W04. With it on, expense_core
  would net them to Lena €66.00, Priya €66.00 and Jonas €50.40 (still €182.40 in total), which
  makes a good test case.
- Overall for Ansh: owed €194.40 (Lisbon €182.40 + Friday Football €12.00), owes Sofia €46.20 in
  Flat 3B, net **+€148.20**.
- December reports: share €412.60 = Home and bills €215.40 + Food and drinks €88.90 + Fun €58.90 +
  Groceries €46.20 + Transport €3.20, and by group Flat 3B €298.60 + Lisbon €66.00 +
  Friday Football €24.00 + Ansh & Priya €24.00.

## 9. Not designed yet

Build these from the tokens and components, following the closest designed screen, or design them
first if they are big:

- Empty states, loading skeletons, error and offline banners (Phase 2 task).
- The two steps after "Continue with email". Built in slice 9 from the tokens and from M02 (section 7).
- Pages with only a message: "page not found", "FairNex cannot start" and the page that waits for the profile.
  All use `MessagePage` in user_app: title, text and buttons in the middle, at most 480 px wide.
- Join a group from an invite link (`/join/:inviteCode`), edit group, members, placeholder members,
  leave or delete a group.
- Add expense variants: exact, percent, shares, adjust and by-item with the live "amount left" hint;
  several payers; currency picker.
- Receipt scan and item assignment (Phase 3); export options; charts per person.
- In-app: report content, contact us, announcement banner placement, update-required and
  maintenance screens, delete-account flow (Phase 4); support and donation screen (Phase 5).
- Admin: what a viewer sees (hidden modules), the deletion-request dialog, legal data requests.
- Splash screen. The app icon is on the logo board, but the apps still ship Flutter's own icon.

## 10. Open design questions

- [x] Logo: A, "Even split" (section 6).
- [ ] 16 px icons: an earlier version of this file named them, but tokens.json has only 24 and 20.
      If Figma uses them, add a token.
- [x] Icons in Flutter: the official Lucide font as a file in app_ui, no package (section 6).
- [x] The sign for the open tab besides colour: a bolder label and a small bar (section 6).
- [ ] Google and Apple sign-in buttons: the designs show neutral placeholders. The real buttons
      must follow Google's and Apple's branding rules and use their official assets.
- [ ] Announcements in English and German: `announcements` has one `title` and `body`. Decide
      before Phase 4 whether each language gets its own text.
- [ ] Admin idle sign-out: designed as 15 minutes. Confirm the value.
- [ ] Mobile Account (M14) shows a "Dark mode" switch; web Account (W13) shows "Theme: System".
      Use one control on both, with System, Light and Dark.
- [ ] Money format by language: the designs show English formatting (`€96.00`). German shows
      `96,00 €`; expense_core's formatter decides.

## 11. Using Figma from Claude Code

The Figma account is on the free Starter plan with a View seat: about **20 Figma MCP tool calls a
month for the whole account**, shared by every app that connects to it (13 were used in December
2026 to make these designs; the allowance resets each month). So:

- Read this file and `docs/design/tokens.json` first. They answer most questions with no Figma
  call.
- Use Figma only to check one specific frame while building it, with the node link from section 7
  (`get_design_context` or `get_screenshot`). At most one read per screen and per work slice, and
  ask the owner first. Exported PNGs from the owner cost no calls.
- Never write to the Figma file from Claude Code unless the owner asks.
- Setup: install Figma's plugin (`claude plugin install figma@claude-plugins-official`) or add
  the server by hand (`claude mcp add --transport http figma https://mcp.figma.com/mcp`), then
  run `/mcp`, choose `figma` and authenticate.
