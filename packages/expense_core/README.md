# expense_core

FairNex's money logic in pure Dart, shared by both apps: no Flutter, no I/O, no clock, no randomness.

- Now: `Money`, an exact amount in integer minor units plus an ISO 4217 currency code.
- Phase 1: every split type, balances, settle up, debt simplification, parsing and formatting.

The rules are in `docs/MONEY_LOGIC.md`. Every line is covered by tests; `bash scripts/check.sh` fails
when one is not.

```bash
dart test           # on the Dart VM, like a phone
dart test -p node   # as JavaScript, like a browser (needs Node.js)
```
