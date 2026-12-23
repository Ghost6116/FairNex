# expense_core

FairNex's money logic in pure Dart, shared by both apps: no Flutter, no I/O, no clock, no randomness.

| File in `lib/src/` | What it does |
| --- | --- |
| `money.dart` | `Money`: integer minor units plus an ISO 4217 code. `maxEntryMinor`: the limit of one expense or payment |
| `currency.dart` | the 155 currencies with their decimals and signs |
| `money_format.dart` | `formatAmount`, `formatAmountForInput` and `parseAmount`, in English and German |
| `split.dart` | `computeSplit` for the six split methods, `checkPayers`, what is left while someone types |
| `balances.dart` | `LedgerEntry` for an expense or a payment, `netBalances`, sums per currency |
| `debts.dart` | who owes whom, simplified debts, the balance with a friend |

`allocate.dart` (the only place that rounds) and `stable_hash.dart` are internal.

```dart
final split = computeSplit(
  expenseId: id,
  total: Money(10000, 'EUR'),
  input: EqualSplit({'ana', 'ben', 'cem'}),
);
switch (split) {
  case ValidSplit(:final shares):
    save(shares); // one row per person; they add up to 100.00
  case SplitProblem():
    showWhatIsMissing(split);
}
```

The rules are in `docs/MONEY_LOGIC.md`. Every line is covered by tests; `bash scripts/check.sh` fails
when one is not.

```bash
dart test                # on the Dart VM, like a phone
dart test -p node        # as JavaScript, like a browser (needs Node.js 22.3 or later)
bash tool/check_web.sh   # only the golden splits as JavaScript, in a few seconds
```
