# Architecture diagram

**Finding:** the user app works offline; admins reach data only through Edge Functions.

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
    AUTH["Auth<br/>email, Google, Apple, MFA"]
    PG[("Postgres + RLS<br/>members see only their groups")]
    RT["Realtime"]
    ST["Storage<br/>receipts, avatars"]
    EF["Edge Functions<br/>FX fetch, push, admin actions"]
    JOBS["Scheduled jobs (pg_cron)<br/>recurring expenses, daily FX"]
  end

  FCM["Firebase Cloud Messaging"]
  FX["Currency rates API"]

  UA --> LDB
  LDB --> SYNC
  SYNC -->|"HTTPS"| PG
  SYNC --> AUTH
  RT -->|"live updates"| SYNC
  UA -->|"signed URLs"| ST
  AW -->|"admin actions only"| EF
  EF -->|"aggregate views only"| PG
  JOBS --> EF
  EF --> FCM
  EF --> FX
```

Rules it encodes: widgets never call Supabase; only the sync service does. The admin app never
queries tables; it calls `admin-*` functions.
