# Architecture diagram

**Finding:** the user app works offline, and it reads and writes only through database functions.
Admins reach data only through Edge Functions.

**Why it exists:** it shows where each kind of code is allowed to run. Use it to decide where new
code goes, and to check that nothing talks to the database from the wrong place.

```mermaid
flowchart TB
  subgraph Clients["Clients"]
    UA["User app<br/>Android, iOS and web (Flutter)"]
    LDB[("Local Drift database")]
    SYNC["Sync service"]
    AW["Admin web app<br/>Flutter web, MFA, roles"]
  end

  subgraph Supabase["Supabase backend"]
    AUTH["Auth<br/>email code, Google, Apple, MFA"]
    FN["Database functions (schema api)<br/>save_expense, sync_group, ..."]
    PG[("Postgres + RLS<br/>members see only their groups")]
    RT["Realtime<br/>private signal, no content"]
    ST["Storage<br/>avatars, receipts"]
    EF["Edge Functions<br/>FX fetch, push, admin actions"]
    JOBS["Scheduled jobs (pg_cron)<br/>recurring expenses, daily FX"]
  end

  FCM["Firebase Cloud Messaging"]
  FX["Currency rates API"]

  UA --> LDB
  LDB <--> SYNC
  UA -->|"sign-in only"| AUTH
  SYNC -->|"HTTPS"| FN
  FN -->|"checks the caller"| PG
  PG -->|"group changed"| RT
  RT -->|"pull now"| SYNC
  SYNC -->|"photos"| ST
  AW -->|"admin actions only"| EF
  EF -->|"aggregate views only"| PG
  JOBS --> EF
  EF --> FCM
  EF --> FX
```

Rules it encodes: widgets never call Supabase. Only the sync service does, and the sign-in code
(`features/auth/data`, `core/backend`) for sign-in alone. The admin app never queries tables; it calls
`admin-*` functions. How sync works: [decision 0004](../decisions/0004-sync-and-write-path.md) and
[SYNC_CONTRACT.md](../SYNC_CONTRACT.md).
