# Phase 4 — Admin web app and hardening (weeks 15–18)

Goal: you can run the service safely, and the privacy promise is proven by tests.

## Read first
- docs/SECURITY_AND_PRIVACY.md, docs/diagrams/admin_diagram.md, docs/DATA_MODEL.md (admin
  tables and views), apps/admin_web/CLAUDE.md, supabase/CLAUDE.md

## Tasks
- [ ] Migrations: admin_users, admin_audit_log, reports, announcements, app_config,
      support_messages; aggregate views `admin_v_*`; RLS and pgTAP tests, including
      "admin cannot read expenses".
- [ ] Edge Functions `admin-*`: verify JWT, check role, validate input, read views only, write
      the audit log, return. Rate limits. Tests for 403 on a missing or wrong role.
- [ ] admin_web: MFA sign-in; `admin-me` role lookup; route guards; modules for overview, cost
      monitor, users, reports and moderation, announcements, app config, health, support inbox,
      audit log.
- [ ] user_app: Report and Contact us entry points; announcement banner; minimum-version and
      maintenance checks from app_config; export all my data; delete my account.
- [ ] Opt-in crash reporting with personal data stripped.
- [ ] Accessibility pass (TalkBack, VoiceOver, screen reader on web, 200% text).
- [ ] Performance: startup time and list scrolling with 5,000 expenses on a mid-range phone and
      in a browser.
- [ ] Security-reviewer agent over the whole `supabase/` folder and `apps/admin_web/`.

## Gate
No test can read another group's data, or any expense as an admin, and the security-reviewer
agent reports no open high-severity issues.
