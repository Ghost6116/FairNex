# User diagram

**Finding:** every expense is saved on the device first, then updates everyone's balance.
The diagram shows the finished app; `docs/ROADMAP.md` says which part comes when.

**Why it exists:** it fixes navigation before screens are coded, so routes are built once. Each
arrow is a path a real person takes, so each becomes an end-to-end test. The invite-link path lets
a friend join from a browser without installing anything.

**Where it is used:** go_router routes and deep links in `apps/user_app/lib/core/router/`; one
integration test per path in `apps/user_app/integration_test/`; the QA checklist before a release;
the order of store screenshots.

```mermaid
flowchart TB
  OPEN["Opens the app<br/>Android, iOS or the web app"] --> SIGNED{"Signed in?"}
  INVITE["Taps an invite link<br/>opens the web app if not installed"] --> SIGNED
  SIGNED -->|"no"| SIGNUP["Sign in, new or known<br/>8-digit code by email, Google or Apple<br/>then name and currency"]
  SIGNUP --> HOME
  SIGNED -->|"yes"| HOME["Home<br/>tabs: Groups, Friends, Activity, Account<br/>Add expense button on every tab, works offline"]

  HOME --> GROUP["Group page<br/>expenses, balances, charts, invite"]
  HOME --> ADD["Add expense<br/>amount, who paid, split method"]
  HOME --> TOOLS["Account and tools<br/>search, reports, export, settings, delete account"]

  ADD --> SAVED["Saved on the device<br/>works with no network"]
  SAVED --> SYNCED["Synced to the server<br/>friends get a push"]
  SYNCED --> BAL["Balances update<br/>everyone sees who owes whom"]

  GROUP -->|"to pay back"| SETTLE["Settle up<br/>record cash, UPI or bank<br/>can open a payment app"]
  SETTLE -->|"recorded and synced the same way"| BAL
  BAL -->|"shown on Home"| HOME
  INVITE -. "joins the group after sign-in" .-> GROUP
```

## Paths to test end to end
1. New user: open, enter the email address and the code, set name and currency, reach Home.
2. Invite (Phase 3): tap link in a browser, sign in, land in the group.
3. Offline expense: without a connection, add an expense, see it locally, reconnect, see it on a second
   device with the same balances.
4. Settle up: record a payment, both sides reach zero.
