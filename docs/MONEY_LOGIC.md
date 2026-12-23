# Money logic (packages/expense_core)

Everything here is pure Dart: no Flutter, no I/O, no clock, no randomness in production code.
Both apps and the tests use the same code, so a phone and a browser can never disagree.

## Money
- `Money(int amountMinor, String currency)`. Currency exponents come from a table
  (JPY 0, USD 2, INR 2, KWD 3, ...).
- Amounts lie between -9007199254740991 and 9007199254740991 (2^53 - 1), on every platform. `Money`
  throws beyond that. The database has the same limit (docs/DATA_MODEL.md).
- Parse user input as a decimal string into minor units; never through `double`.
- **Web gotcha:** on the web, Dart `int` is a JavaScript number and is exact only up to 2^53.
  Do every multiply-then-divide (`total * weight / sum`) with `BigInt`, then convert back.
- Deterministic order: sort participants by member id before any rounding step.
- Stable hash: use FNV-1a over the UTF-8 bytes of the expense id. Never `String.hashCode`, which
  differs between the Dart VM and the web.

## Split methods
Each returns one `owed` amount per participant, and the amounts add up exactly to the total.

| Method | Input | Rule |
| --- | --- | --- |
| Equal | participants | base = total ~/ n; the remainder r goes 1 unit each to r people, starting at index stableHash(expenseId) % n in sorted order |
| Exact | amount per person | must add up to the total, otherwise a validation error that says how much is left |
| Percent | basis points per person (10000 = 100%) | must add up to 10000; largest-remainder rounding |
| Shares | integer weight per person | largest-remainder rounding over the weights |
| Adjustment | +/- amount per person | equal split of (total - sum of adjustments), then add each adjustment; neither that base nor a final share may be negative |
| Itemized | items, each with a set of people; total includes tax, tip and discounts | each person's weight is the exact sum of their parts of the items (a fraction, not rounded); split the total once over these weights with largest-remainder rounding. Every item is above 0 and has at least one person |

Largest remainder: ideal_i = total * w_i / W. Give each person floor(ideal_i). Hand the leftover
units one each to the largest fractional parts; break ties by sorted member id.

Multiple payers: `paid` amounts must add up to the total, validated the same way as Exact.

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
- Friend balance = sum of the member's net with that friend across every shared group, kept per
  currency when groups use different currencies.
- Balances are always derived. Never store them.

## Simplify debts
1. Compute every member's net.
2. Split members into creditors (net > 0) and debtors (net < 0).
3. Repeat: take the largest debtor and the largest creditor (ties by member id), transfer
   min(|debt|, credit), update both, drop anyone at zero.
4. Result: at most n - 1 payments. It is not always the absolute minimum, which is NP-hard,
   and that is fine.
5. With simplify off, show pairwise debts derived from who paid for whom.

## Edge cases that must have tests
- A payer who is not a participant.
- One participant; the payer is the only participant (net zero).
- Totals that do not divide evenly (1 unit split 3 ways; 100.00 split 3 ways = 33.34, 33.33, 33.33).
- Zero total (rejected) and very large totals (10^12 minor units, on VM and web).
- Negative adjustments; adjustments that exceed the total or make one share negative (rejected).
- Currencies with exponent 0 and 3.
- Deleting an expense after a settlement (balances change; the settlement stays).
- Removing a member with a non-zero balance (blocked).
- A placeholder member who later signs up (history merges, balances unchanged).
- The same expense edited offline on two devices (last write wins; both end equal).

## Test requirements
- 100% line coverage of expense_core.
- Property tests with a fixed seed: for 1,000 random cases per method, shares sum to the total,
  each share is within one unit of its ideal, and the result is the same on every run.
- Simplify: for random groups, every net reaches zero and there are at most n - 1 payments.
