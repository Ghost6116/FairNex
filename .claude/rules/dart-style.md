---
paths:
  - "**/*.dart"
---

# Dart and Flutter style

- Follow the root `analysis_options.yaml`; fix every analyzer info, not only errors.
- Material comes from `package:material_ui/material_ui.dart`, never `package:flutter/material.dart`
  (deprecated in Flutter 3.50). This includes tests. See `docs/decisions/0002-flutter-3-50-toolchain.md`.
- Immutable models with freezed. No mutable public fields.
- Riverpod with code generation: one provider per concern, no global singletons.
- Widgets stay small and `const` where possible. No business logic and no Supabase calls in widgets.
- Every user-visible string comes from `AppLocalizations` (ARB files). No hard-coded text.
- Colours, spacing, radii and type come from `packages/app_ui` tokens. No hard-coded values.
- Icon-only buttons get a `Semantics` label or tooltip. Check layouts at 200% text scale.
- Amounts are `Money` from expense_core and are formatted only with its formatter.
- Platform checks (`kIsWeb`, `Platform.isIOS`) live in a service at the edge, not inside widgets.
- Public APIs get a one-line doc comment that says what, not how.
