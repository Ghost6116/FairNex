# Project brief

## Goal
FairNex is a bill-splitting app for a new generation of users. Friends, roommates, couples and
trip groups record who paid what, see who owes whom, and settle up. Every feature is free for
every user, forever: no daily limits, no premium tier, no data selling, and no ads at launch. The code is open
source so people can check that.

## Who uses it
- **Users**: students, young professionals, flatmates and friends who travel together. They expect
  a fast, modern, mobile-first app: adding an expense takes seconds, dark mode, works offline,
  payment-app links such as UPI. They use the mobile app (Android, iOS) or the web app.
- **Admins**: the owner and a few helpers. They use the admin web app to watch costs and health,
  handle reports and support, and post announcements. The admin app never shows them anyone's
  expenses, only a copy of text that a user reported.

## What ships
| Part | Platforms | Notes |
| --- | --- | --- |
| User app | Android, iOS, web | One Flutter codebase, offline-first |
| Admin web app | Desktop browser | Flutter web, MFA, roles |
| Landing page | Any browser | Static HTML for search engines and store links |
| Backend | Supabase | Postgres + RLS, Auth, Realtime, Storage, Edge Functions |

## Features (all free)
Phase numbers refer to `docs/ROADMAP.md`.

1. Sign in with a code by email, Google or Apple, without a password; profile with name, photo and
   default currency.
2. Friends; groups of type trip, home, couple or other; placeholder members for people without an
   account. Linking them to an account later. (3)
3. Add expense: equal, exact amounts, percentages, shares, adjustments, itemized; several payers.
4. Balances per friend and per group; settle up by recording cash, UPI, bank or other payments.
5. Works offline; syncs when back online. In a browser while the tab stays open; opening the web app
   offline follows. (3)
6. Activity feed, comments, simplify-debts switch per group, categories, notes, photos. (2)
7. Recurring expenses, push notifications, dark mode, several languages. (2)
8. Multi-currency with daily rates and manual override. (3)
9. Search across all history. (3)
10. Receipt scan with itemized split (on-device OCR on mobile; manual items on web). (3)
11. Charts and reports; CSV and PDF export. (3)
12. Invite by link, QR code or email; contacts on mobile. (3)
13. Payment deep links (UPI, PayPal.me, Venmo) that open the user's own app. (3)
14. Report abuse, contact support, export all data, delete account. (4)
15. Admin web app: overview, cost monitor, users, reports and moderation, announcements,
    app config, sync and FX health, support inbox, audit log. (4)

## Not in scope
- Importing bank or card transactions (needs paid aggregators).
- Moving or holding money (needs licenses). Settling up only records a payment.
- Paid tiers, tracking or analytics SDKs.
- Ads at launch. The owner may add ads later to fund new features; if so, they must be
  non-personalised, never use expense data, and appear in the privacy policy first.

## Success looks like
- Two people on different devices, one of them offline, always end with the same balances.
- A group can finish a two-week trip with 200 expenses and no data loss.
- The server bill stays inside a free or low-cost tier for the first few thousand users.
- The admin app and its functions never return an expense, only a copy of text that a user reported,
  and the tests prove it.

## Product rules when something is unclear
Pick the simplest behaviour people expect from popular bill-splitting apps, record it in
MEMORY.md under Decisions, and move on. FairNex has its own name and brand: never copy another
app's name, logo, text or artwork, and never describe FairNex as a copy of another app.
