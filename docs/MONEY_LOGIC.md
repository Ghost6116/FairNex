# Money logic (packages/expense_core)

Everything here is pure Dart: no Flutter, no I/O, no clock, no randomness in production code.
Both apps and the tests use the same code, so a phone and a browser can never disagree.

## Money
- `Money(int amountMinor, String currency)`. The number of decimals comes from a table of the 155 ISO 4217
  currencies in use (JPY 0, USD 2, INR 2, KWD 3, ...). An entry of the table never changes, because stored
  amounts depend on it.
- Amounts lie between -9007199254740991 and 9007199254740991 (2^53 - 1), on every platform. `Money`
  throws beyond that. One expense or payment is at most 10^12 (`maxEntryMinor`), so that sums stay inside.
  The database has the same limits (docs/DATA_MODEL.md).
- Parse user input as a decimal string into minor units; never through `double`.
- **Web gotcha:** on the web, Dart `int` is a JavaScript number and is exact only up to 2^53.
  Do every multiply-then-divide (`total * weight / sum`) with `BigInt`, then convert back.
- Deterministic order: sort participants by member id before any rounding step.
- Stable hash: use FNV-1a with 32 bits over the UTF-8 bytes of the expense id (`a` = e40c292c,
  `foobar` = bf9cf968). Its usual multiplication passes 2^53, so multiply in two parts. Never
  `String.hashCode`, which differs between the Dart VM and the web.

## Typed and shown amounts
- A phone shows the decimal sign of its region, not of the app. So a comma and a point both work in every
  language. When a text has two possible meanings, the person is asked.
- With two different signs, the last one starts the decimals. The same sign several times separates
  thousands.
- A single comma or point starts the decimals. The one exception is the group sign of the app language
  with 1 to 3 digits before it (no leading zero) and exactly 3 after it. It separates thousands, or the
  person is asked when the currency has three decimals:

  | Typed | English app | German app |
  | --- | --- | --- |
  | `1,234` EUR | 1234.00 | refused: too many decimals |
  | `1.234` EUR | refused: too many decimals | 1234,00 |
  | `1,234` KWD | asks: 1.234 or 1234.000 | 1,234 |
  | `1.234` KWD | 1.234 | asks: 1,234 or 1234,000 |

- Too many decimals are refused, never rounded.
- The sign or code of the field's own currency is ignored (`€12.50`, `12,50 EUR`). Every other one is
  refused. `5,-` and `500/-` mean "no cents".
- Shown amounts: `€1,234.50` in English, `1.234,50 €` in German. Groups have three digits in every
  currency, also in rupees. Indian groups (`1,00,000`) are understood when typed.

## Split methods
Each returns one `owed` amount per participant, and the amounts add up exactly to the total.

| Method | Input | Rule |
| --- | --- | --- |
| Equal | participants | base = total ~/ n; the remainder r goes 1 unit each to r people, starting at index stableHash(expenseId) % n in sorted order |
| Exact | amount per person | must add up to the total, otherwise a validation error that says how much is left |
| Percent | basis points per person (10000 = 100%) | must add up to 10000; largest-remainder rounding |
| Shares | integer weight per person | largest-remainder rounding over the weights |
| Adjustment | +/- amount per person | equal split of (total - sum of adjustments), then add each adjustment. Neither that base nor anyone's rounded-down share (base ~/ n + adjustment) may be negative. This is checked before the remainder is handed out, so that the expense id never decides what is accepted |
| Itemized | items, each with a set of people; total includes tax, tip and discounts | each person's weight is the exact sum of their parts of the items (a fraction, not rounded); split the total once over these weights with largest-remainder rounding. Every item is above 0 and has at least one person |

Largest remainder: ideal_i = total * w_i / W. Give each person floor(ideal_i). Hand the leftover
units one each to the largest fractional parts; break ties by sorted member id.

Multiple payers: `paid` amounts must add up to the total, validated the same way as Exact.

Limits: 100 people, 100 items, 1,000,000 shares per person, a total of 10^12, and the same for one item and for
one adjustment.

## Balances
For one group, in the group currency:

```
net(member) = sum(paid) - sum(owed) + settlements paid - settlements received
```

Example: B owes A 50 and pays 50. Both nets are 0 afterwards.

- Positive net means the group owes this member.
- Currency conversion: for an expense in another currency, compute each member's net for that
  expense in the original currency (these sum to zero), convert with the stored `fx_rate`, and
  round with largest remainder so the converted nets still sum to zero.
- Friend balance = the debts between the two people, as each shared group shows them (pairwise, or
  simplified when that is on), added up per currency. So the friend page and the group page always agree.
- A total over several groups never fails (`totalOfGroups`). A group whose balance is beyond the limit of `Money`
  is left out, and so is a currency whose sum is. The screen says so.
- Balances are always derived. Never store them.

## Simplify debts
1. Compute every member's net.
2. Split members into creditors (net > 0) and debtors (net < 0).
3. Repeat: take the largest debtor and the largest creditor (ties by member id), transfer
   min(|debt|, credit), update both, drop anyone at zero.
4. Result: at most n - 1 payments. It is not always the absolute minimum, which is NP-hard,
   and that is fine.

## Debts between two people
With simplify off, a group shows who owes whom because of who paid for whom:

1. For each expense, take every member's net (paid - owed). A payer covers their own share first.
2. Take the members who owe, sorted by member id. Share each debt over what the payers are still owed at
   that moment, with largest-remainder rounding, and subtract it there. So every payer ends at exactly zero.
3. A payment is a debt in the other direction, between its two people only.
4. Add up per pair and subtract one direction from the other.

Everyone's debts add up to their net. Someone with a net of zero can still have debts: A owes B, B owes C
and C owes A the same amount.

## Edge cases that must have tests
- A payer who is not a participant.
- One participant; the payer is the only participant (net zero).
- Totals that do not divide evenly (1 unit split 3 ways; 100.00 split 3 ways: one person owes 33.34 and
  two owe 33.33, and the expense id decides who).
- Zero total (rejected) and very large totals (10^12 minor units, on VM and web; one more is rejected).
- Negative adjustments; adjustments that exceed the total or make one share negative (rejected for every
  expense id, or for none).
- Currencies with exponent 0 and 3.
- Deleting an expense after a settlement (balances change; the settlement stays).
- Removing a member with a non-zero balance (blocked).
- A placeholder member who later signs up (history merges, balances unchanged).
- The same expense edited offline on two devices (last write wins; both end equal).

## Test requirements
- 100% line coverage of expense_core.
- Fixed expenses with results from a second program (`test/golden/`), on the Dart VM and as JavaScript.
- Property tests with a fixed seed: for 1,000 random cases per method, shares sum to the total,
  each share is within one unit of its ideal, and the result is the same on every run.
- Simplify: for random groups, every net reaches zero and there are at most n - 1 payments.
