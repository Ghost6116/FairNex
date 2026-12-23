# expense_core — pure-Dart money logic

Read `docs/MONEY_LOGIC.md` before any change.

## Rules
- No Flutter imports, no I/O, no clock, no randomness in `lib/`. Pure functions, immutable types.
- Money = `int` minor units + ISO 4217 code. Multiply-then-divide in `BigInt` (web ints are exact
  only up to 2^53). `allocate` is the only place that rounds.
- Stable ordering by member id; stable hash (FNV-1a), never `String.hashCode`.
- Public API exported from `lib/expense_core.dart`; implementation in `lib/src/`. Tests import the
  public library, so that a missing export breaks them. Only `allocate` and `stableHash` are internal.
- Amounts per person are a `Map<String, Money>` by member id everywhere.
- Unfinished or wrong input of a person is a normal answer (`AmountProblem`, `SplitProblem`: one subclass
  per problem). Stored rows that cannot be counted throw a `LedgerException`. Wrong use by the app, like a
  negative weight or a second currency in a split, throws an `ArgumentError`.
- 100% line coverage. Every bug fix starts with a failing test.
- Property tests use a fixed seed so results repeat on every run.
- `test/golden/splits.json` comes from `node test/golden/make_splits.mjs`, a second program without code
  from `lib/`. Change it only when a rule in `docs/MONEY_LOGIC.md` changes, never to make a test pass.

## Commands
- `dart test`, and `dart test -p node` for the same tests as JavaScript (`check.sh` runs both)
- `bash tool/check_web.sh`: only the golden splits as JavaScript, in a few seconds
- Coverage: `bash scripts/check.sh` from the repo root lists every line that no test covers
