# app_ui

Shared theme, design tokens and widgets for `apps/user_app` and `apps/admin_web`.
Created as a Flutter package in phase 0 (`flutter create -t package packages/app_ui`).

Planned contents:
- Material 3 theme with the exact colours from `docs/design/tokens.json`, light and dark
- Font: Plus Jakarta Sans, bundled in `lib/assets/fonts/`
- Tokens: spacing, radius, elevation, type scale
- `AppScaffold`: NavigationBar under 600 px, NavigationRail from 600 px, 264 px side panel from 1200 px
- Shared widgets: amount text (green owed to you, orange you owe, plus words), avatar, empty state,
  sync status chip
