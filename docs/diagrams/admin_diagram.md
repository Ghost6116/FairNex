# Admin diagram

**Finding:** admins act only through checked functions. The admin app never shows them anyone's
expenses, only a copy of text that a user reported.

**Why it exists:** admin tools are the riskiest part of a privacy-first app. The diagram fixes who
can do what before any screen exists, and turns the privacy promise into tests: every "never
returned" item must fail to read.

**Where it is used:** `admin_users` roles and aggregate views in `supabase/migrations/`; the role
check and audit-log write at the top of every `supabase/functions/admin-*`; privacy tests in
`supabase/tests/`; route guards in `apps/admin_web/`; the security-reviewer agent; the privacy
policy.

```mermaid
flowchart TB
  OPEN["Opens admin.your-domain<br/>separate Flutter web app"] --> MFA["Signs in with MFA<br/>password plus authenticator code"]
  MFA --> CHECK{"In admin_users?"}
  CHECK -->|"no"| BLOCK["Blocked and logged<br/>alerts after repeated tries"]
  CHECK -->|"yes"| SUPER["Super admin<br/>every module, manages admin accounts,<br/>approves legal data requests"]
  CHECK -->|"yes"| SUPPORT["Support<br/>users, reports, inbox, announcements;<br/>cannot change app config"]
  CHECK -->|"yes"| VIEWER["Viewer<br/>overview, cost monitor, sync and FX health;<br/>read only"]

  SUPER --> CALL["Calls an Edge Function<br/>never the database directly"]
  SUPPORT --> CALL
  VIEWER --> CALL
  CALL --> RECHECK["Role checked again<br/>on the server, every call"]
  RECHECK --> AUDIT["Written to admin_audit_log<br/>who, what, when, why"]
  RECHECK -->|"returns only"| OK["Returned to admins<br/>totals and counts from aggregate SQL views<br/>account email, status and sign-up date"]
  RECHECK -. "never" .-> NEVER["Never returned<br/>expense amounts, descriptions and receipt photos<br/>notes and comments, unless a user reported them"]
```
