# Phase 2 — Social and polish (weeks 7–10)

Goal: the app feels complete for a real trip with friends.

## Read first
- docs/diagrams/user_diagram.md, docs/ARCHITECTURE.md (sync, web specifics)
- docs/SECURITY_AND_PRIVACY.md (what must be ready before real users)

## First: ready for real users
Ten beta users arrive in this phase, so this comes before the features.

- [ ] Hosted Supabase project with the same strict sign-in settings as `supabase/config.jsonc`. That file
      never reaches the hosted project: set them by hand and check them there. That includes the function
      that refuses sign-in by password. Also allow only encrypted database connections, and turn the old
      API keys off. Setup of the GitHub environments: top of `.github/workflows/deploy.yml`.
- [ ] A domain and our own mail service, with the code mail as template for new and for known people. A free
      hosted project cannot send sign-in codes without one. Test with an address outside the team.
- [ ] Backups of the hosted database, encrypted with `age` before upload; the private key stays with the
      owner. Restore one as a test. A restore raises `epoch`, see
      [decision 0004](../decisions/0004-sync-and-write-path.md).
- [ ] Minimum app version (`app_config`): an app that is too old says so, sends nothing and keeps its data.
- [ ] Before the Cloudflare token is added, because from then on every merge publishes the sites:
  - [ ] script rules (Content-Security-Policy) in a `_headers` file for each site, tested in Chrome. They
        also block fonts from Google, so decide first where the font for emoji comes from. `deploy.yml`
        skips a site without this file.
  - [ ] on the landing page, limit "visible only to the people in your group" to "In the app, …", and
        promise nothing that does not work yet
  - [ ] a short privacy notice for testers, linked from the welcome screen and the landing page
- [ ] Decide how testers get the app: web address, signed Android build, or both. For the Android build,
      do the signing task of Phase 5 now.
- [ ] Before the first iPhone tester: keep the database out of iCloud and computer backups, and clear an old
      saved sign-in after a new installation. Needs a Mac.
- [ ] As soon as the accounts exist: test Google and Apple sign-in by hand on Android and in Chrome, then
      show the buttons. On an iPhone never show Google without Apple.

## Tasks
- [ ] Activity feed per group and overall (`activity_log` has filled itself since phase 1).
- [ ] Comments on expenses (the table exists since phase 1).
- [ ] Simplify-debts switch per group, wired to expense_core.
- [ ] Categories with icons; notes; photo attachments compressed to about 200 KB, private
      storage bucket, upload and download through `core/sync`.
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
