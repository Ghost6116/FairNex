# Phase 4 — Admin web app and hardening (weeks 15–18)

Goal: you can run the service safely, and the privacy promise is proven by tests.

## Read first
- docs/SECURITY_AND_PRIVACY.md, docs/diagrams/admin_diagram.md, docs/DATA_MODEL.md (admin
  tables and views), apps/admin_web/CLAUDE.md, supabase/CLAUDE.md

## Tasks
- [ ] Migrations: admin_users, admin_audit_log, reports, announcements, support_messages, the other keys
      of app_config (the table exists since phase 2); aggregate views `admin_v_*`; RLS and pgTAP tests,
      including "admin cannot read expenses". The views run with their owner's rights (no
      `security_invoker`) and are granted to `service_role` only: allow each one by its exact name in
      `supabase/tests/init.test.sql`. Never give `service_role` rights on the tables underneath, even if
      an error message suggests it.
- [ ] Edge Functions `admin-*`: verify JWT, check role, validate input, read views only, write
      the audit log, return. Rate limits. Tests for 403 on a missing or wrong role.
- [ ] Decide the first step of the admin sign-in. The design (A01) shows a password, but since phase 1 the
      server refuses sign-in by password. The second step is an authenticator code in any case.
- [ ] admin_web: sign-in with this second factor, checked again by every function; `admin-me` role
      lookup; route guards; modules for overview, cost monitor, users, reports and moderation,
      announcements, app config, health, support inbox, audit log. Health also shows when each job in `cron.job` last
      ran without an error (`cron.job_run_details`): otherwise nobody notices that old data is not deleted any more.
- [ ] user_app: Report and Contact us entry points; announcement banner; maintenance check from app_config;
      export all my data; delete my account. Supabase Auth keeps the address of a deleted person in its own
      log (`auth.audit_log_entries`): empty that too.
- [ ] Opt-in crash reporting with personal data stripped.
- [ ] Accessibility pass (TalkBack, VoiceOver, screen reader on web, 200% text).
- [ ] Performance: startup time and list scrolling with 5,000 expenses on a mid-range phone and
      in a browser.
- [ ] Security-reviewer agent over the whole `supabase/` folder and `apps/admin_web/`.

## Gate
No test can read another group's data, or any expense as an admin, and the security-reviewer
agent reports no open high-severity issues.
