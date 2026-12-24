# Phase 2 — Social and polish (weeks 7–10)

Goal: the app feels complete for a real trip with friends.

## Read first
- docs/diagrams/user_diagram.md, docs/ARCHITECTURE.md (sync, web specifics)
- docs/SECURITY_AND_PRIVACY.md (what must be ready before real users)

## First: ready for real users
Ten beta users arrive in this phase, so this comes before the features.

- [ ] Hosted Supabase project with the same strict sign-in settings as `supabase/config.jsonc`. That file
      never reaches the hosted project: set them by hand and check them there. That includes the token hook
      `private.check_access_token`, which refuses sign-in by password, and the code mail as the template for
      all four mails that can hold a link (sign-up, magic link, recovery, change of address). Phone numbers
      must need a confirmation, although nobody signs in by phone. Keep the default rate limits. Also allow
      only encrypted database connections, switch "Allow public access to channels" off in the Realtime settings
      (otherwise anybody with the public key can send messages through the project), and turn the old API keys off.
      Setup of the GitHub environments: top of `.github/workflows/deploy.yml`.
- [ ] A domain and our own mail service. A free hosted project cannot send sign-in codes without one. Test
      with an address outside the team. All sign-in mails share one hourly limit, and one computer can use it
      up. Set it well above normal use, with an alert, and decide about Auth's captcha (the app must then send
      a captcha token with the request for a code).
- [ ] Backups of the hosted database, encrypted with `age` before upload; the private key stays with the
      owner. Restore one as a test. A restore sets `epoch` to a number that was never used before, also not
      by an earlier restore, see [decision 0004](../decisions/0004-sync-and-write-path.md).
      A restore into another project also needs this, because a dump does not contain it. Without it the API can show
      the tables: `alter role authenticator set pgrst.db_schemas = 'api'; notify pgrst, 'reload config';`. Before
      apps use the restored project, check from outside that the API answers PGRST106 for the schema `public`.
      A dump also leaves out everything of ours in the schemas of Supabase. Without it, new accounts get no profile, a
      deleted account keeps its data, nothing is cleaned up and the limits for pictures are gone. So run these parts of
      the migrations again: the three triggers on `auth.users` (`20261223145015`), the policy on `realtime.messages`
      (`20261223200200`), the bucket, the three policies and the trigger on `storage.objects` (`20261223210000`), and the
      four `cron.schedule` lines (`20261223145015` and `20261223210100`). Then this has to answer `3, 1, 3, 1, 1, 4`:

      ```sql
      select
        (select count(*) from pg_trigger where tgrelid = 'auth.users'::regclass and tgname like 'on_auth_user_%'),
        (select count(*) from pg_policies where schemaname = 'realtime' and tablename = 'messages'),
        (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects'),
        (select count(*) from pg_trigger where tgrelid = 'storage.objects'::regclass and tgname = 'check_avatar'),
        (select count(*) from storage.buckets where id = 'avatars' and not public),
        (select count(*) from cron.job);
      ```
- [ ] Minimum app version (`app_config`): an app that is too old says so, sends nothing and keeps its data.
- [ ] Before the Cloudflare token is added, because from then on every merge publishes the sites:
  - [ ] script rules (Content-Security-Policy) in a `_headers` file for each site, tested in Chrome. They
        also block fonts from Google, so decide first where the font for emoji comes from. `deploy.yml`
        skips a site without this file. The landing page has its file.
  - [x] on the landing page, limit "visible only to the people in your group" to "In the app, …", and
        promise nothing that does not work yet
  - [ ] fill the gaps in `apps/landing`, such as `[[APP_URL]]`: `deploy.yml` skips the page until then. It
        describes the finished phase 1, so publish it after the web app
  - [x] a short privacy notice for testers in both languages, linked from the landing page
  - [ ] link the privacy notice from the page where people type in their email address (the law wants it there), and
        do what it promises: "Write audit logs to the database" is off in the hosted project, the "Sent" folder of
        the Gmail account is emptied once a month, and there are written steps for deleting an account that also
        remove what the trigger leaves behind ([User rights](../SECURITY_AND_PRIVACY.md#user-rights))
  - [ ] change the notice in both languages if the test has more than it names: fonts from Google in the web app,
        profile photos, or signing in with Google or Apple
- [ ] Decide how testers get the app: web address, signed Android build, or both. For the Android build,
      do the signing task of Phase 5 now.
- [ ] Before the first iPhone tester: keep the database out of iCloud and computer backups, and clear an old
      saved sign-in after a new installation. Needs a Mac.
- [ ] As soon as the accounts exist: test Google and Apple sign-in by hand on Android and in Chrome, then
      show the buttons. On an iPhone never show Google without Apple.

## Tasks
- [ ] Activity feed per group and overall (`activity_log` has filled itself since phase 1).
- [ ] "Block a person", before comments and invites arrive. It ends the contact at once, whatever the balance is: the
      friendship, new requests, being added to groups by them. It also takes the person out of the groups to which the
      blocked one has added them (`activity_log` knows who did).
- [ ] Comments on expenses (the table exists since phase 1).
- [ ] Simplify-debts switch per group, wired to expense_core.
- [ ] Categories with icons; notes; photo attachments compressed to about 200 KB, private
      storage bucket, upload and download through `core/sync`.
- [ ] Delete the picture files of deleted accounts, through the storage service and never with SQL. How they are found:
      docs/SYNC_CONTRACT.md, "When an account is deleted".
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
