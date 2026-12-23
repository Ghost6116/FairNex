# Phase 2 — Social and polish (weeks 7–10)

Goal: the app feels complete for a real trip with friends.

## Read first
- docs/diagrams/user_diagram.md, docs/ARCHITECTURE.md (sync, web specifics)

## Tasks
- [ ] Activity feed per group and overall (from `activity_log`).
- [ ] Comments on expenses.
- [ ] Simplify-debts switch per group, wired to expense_core.
- [ ] Categories with icons; notes; photo attachments compressed to about 200 KB, private
      storage bucket, signed URLs.
- [ ] Recurring expenses: `recurrence_rule` plus a pg_cron job that creates the next expense.
- [ ] Push notifications through FCM on Android, iOS and web: new expense, settlement, reminder.
      `device_tokens` table (`/new-migration`).
- [ ] Dark mode; more languages if the owner picks any (English and German exist since phase 0, see
      MEMORY.md); RTL check.
      On Android, list the app's languages in `res/xml/locales_config.xml`, so users can choose one
      for FairNex in the system settings.
- [ ] Empty states that explain the next step; skeleton loaders; friendly error messages.
- [ ] Integration tests for comments, activity and recurring expenses.

## Gate
Ten beta users finish a real trip (or a month in a shared flat) with no data loss and no balance
disagreement.
