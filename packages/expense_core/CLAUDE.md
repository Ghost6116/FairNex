# expense_core — pure-Dart money logic

Read `docs/MONEY_LOGIC.md` before any change.

## Rules
- No Flutter imports, no I/O, no clock, no randomness in `lib/`. Pure functions, immutable types.
- Money = `int` minor units + ISO 4217 code. Multiply-then-divide in `BigInt` (web ints are exact
  only up to 2^53).
- Stable ordering by member id; stable hash (FNV-1a), never `String.hashCode`.
- Public API exported from `lib/expense_core.dart`; implementation in `lib/src/`.
- 100% line coverage. Every bug fix starts with a failing test.
- Property tests use a fixed seed so results repeat on every run.

## Commands
- `dart test`, and `dart test -p node` for the same tests as JavaScript (`check.sh` runs both)
- Coverage: `bash scripts/check.sh` from the repo root lists every line that no test covers
