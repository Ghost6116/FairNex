# Hosted test: your steps

This guide takes the hosted Supabase project and the app "FairNex Beta" to a free test with 25 to 50 people.
**Never write a password, a token, a secret key (`sb_secret_...`) or a signing key into this file, the repo or a
chat.**

- `<project-ref>` and `<publishable key>` stand for your two public values. This repo is public, so the real ones
  are not in here.
- Local development does not change: it stays on the local Supabase and `config/dev.json`.
- Tables and functions in the hosted database change only through `deploy.yml`. In the dashboard you change
  settings, never tables.
- Each part says what was **tried**. Everything else was only read, in official documentation or source code
  (December 2026). A menu can have a slightly different name. If a page looks different, stop and ask Claude.

| Part | What | When |
| --- | --- | --- |
| [A](#a-now) | Sign-ups off, GitHub protection, access token, Google account for the mails | **Now** |
| [B](#b-app-and-signing-key) | Signing key and its backup | Now or later, before the registration |
| [B](#b-app-and-signing-key) | Registration with Google | You decide before the first beta APK. Until then pay and register nothing |
| [B](#b-app-and-signing-key) | Build and check the APK (B6, B7) | After phase 1 is merged **and** the app is registered |
| [C](#c-dashboard-settings) | Mail server, mail text, code length, limits, token hook | After phase 1 is **deployed** |
| [D](#d-test-before-you-invite-anybody) | Test by yourself | Right after C, with the beta APK from B |
| [E](#e-web-apps-on-cloudflare-pages) | Web apps on Cloudflare Pages | After phase 1 and the script rules are merged |
| [F](#f-backup) | Backup and one full restore | After phase 1, before the first tester |
| [G](#g-google-sign-in) | Google sign-in | Later, together with the work in the app |
| [H](#h-when-something-goes-wrong) | When something goes wrong | When you need it |
| [I](#i-before-the-first-tester) | Checklist | Before the first tester |
| [B8](#b8-hand-it-out) | Hand out the APK | Last of all, when every box in part I is ticked |

## A. Now

*Tried on 23 December 2026: a deploy from GitHub reaches the hosted database (Deploy runs 6 and 7). Not tried: the
small access token in A5.*

### A1. Switch new sign-ups off
1. Supabase: **Authentication > Sign In / Providers**.
2. **Allow new users to sign up**: off. **Save changes**.

They stay off until the test starts, with one short exception in D2. Until part C is done, nothing refuses a sign-in
by password.

**Check:** load the page again. The switch is still off. (Done on 23 December 2026 and checked from outside.)

### A2. Protect `main`
1. GitHub, in the repo: **Settings > Branches > Add classic branch protection rule**.
2. **Branch name pattern**: `main`
3. **Require a pull request before merging**: on. **Require approvals**: off, because you cannot approve your own
   pull request.
4. **Require status checks to pass before merging**: on. Search and add these two:
   - `Format, analyze, test, web builds`
   - `Migrations, RLS and privacy tests`
5. **Do not allow bypassing the above settings**: on. **Allow force pushes** and **Allow deletions**: off. **Create**.

After phase 1 is merged, edit the rule and add `Backend tests` and `Android debug build`. Not earlier: other pull
requests do not have these checks yet and would wait for them forever.

**Check:** the page **Branches** lists the rule for `main`.

### A3. Environment `production`
1. GitHub: **Settings > Environments > production**.
2. **Required reviewers**: on, with you as reviewer. **Prevent self-review**: off.
3. **Allow administrators to bypass configured protection rules**: off. **Save protection rules**.
4. **Deployment branches and tags**: **Selected branches and tags**, with `main` as the only entry.

### A4. Environment `web`
1. GitHub: **Settings > Environments > web**. The first deploy created it, open to every branch.
2. **Deployment branches and tags**: choose **Selected branches and tags**, then **Add deployment branch or tag
   rule**, type `main`, **Add rule**.
3. No reviewer, and no secret yet (part E).

**Check A3 and A4:** load both pages again. Each one lists only `main`.

### A5. Access token for the deploy
Skip this if your token already looks like step 2. If the list shows it as **Legacy**, replace it: it reaches every
project of your account.

1. Open [Supabase > Account > Access Tokens](https://supabase.com/dashboard/account/tokens) and generate a new token.
2. Name: `fairnex-deploy`. Project: only FairNex. Permission: **Connection pooling** = **Read only**, nothing else.
   Expiry: a date after the test, at most one year away.
3. Copy the token straight into the GitHub secret `SUPABASE_ACCESS_TOKEN` (A6): it is shown only once. Write the
   expiry date into your calendar.
4. **Check:** GitHub: **Actions > Deploy > Run workflow**, branch `main`, then approve it (A7). The log says
   `Remote database is up to date.` Now delete the old token in Supabase.

If the log speaks of IPv6 instead, make another token that also has **Project settings** = **Read only**.
More: [Supabase on access tokens](https://supabase.com/docs/guides/platform/personal-access-tokens).

### A6. Where each secret belongs
| Name | Value | Where in GitHub | When |
| --- | --- | --- | --- |
| `SUPABASE_ACCESS_TOKEN` | the token from A5 | Environments > production > **Environment secrets** | is there |
| `SUPABASE_DB_PASSWORD` | the database password, without a space or line break at the end | the same place | is there |
| `SUPABASE_PROJECT_REF` | `<project-ref>` (20 letters) | the same place | is there |
| `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` | from part E | Environments > web > **Environment secrets** | part E |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | your two public values | Secrets and variables > Actions > tab **Secrets** > **Repository secrets** | is there |

Never add the first five under **Secrets and variables > Actions**: every branch can read those.

### A7. Read and approve a deploy
Every merge to `main` starts a deploy, even if only a text changed. A run that waits holds up the next ones, so
approve or reject each one soon.

1. GitHub: **Actions > Deploy**, open the waiting run.
2. Read **Database migrations** on this page. The job "List what the approval will change" writes it. The first list
   shows what this merge changed:
   - `A` is a new file. It must be one from the pull request you just merged.
   - `M` or `D` means that an old file was edited or deleted. **Reject** the run and ask Claude, unless the pull
     request says that it corrects a migration that failed before.
   - No `A` does not mean that nothing changes. Files from a run that was rejected, cancelled or failed are still new
     for the database, and a run started by hand cannot tell. The second list shows all files.
3. **Review deployments**, tick `production`, then **Approve and deploy** or **Reject**.
4. **Check:** open the job "Database migrations and Edge Functions", step **Apply migrations**. Good is
   `Finished supabase db push.` or `Remote database is up to date.`

**`IPv6 is not supported on your current network`** is misleading. It means that the access token is missing, expired
or too small, or that the project ref is wrong. Go to A5. Do not buy the IPv4 add-on.

### A8. A Google account only for the mails
Google can limit a new account, so create it early.

1. Create a new personal Google account. Not your private one: the password from C2 opens the whole mailbox. A work or
   school account does not work.
2. Turn on **2-Step Verification** with a phone or an authenticator app, not only with a security key.
3. Save the password and the backup codes in your password manager.
4. Send a few normal mails to yourself and answer them.

**Check:** the mails arrive, and Google shows no warning in the account.

### A9. Look up two facts
1. Supabase: **Connect** (top of the page) **> Direct**, **Connection Method**: **Session pooler**. The name after
   `aws-0-` or `aws-1-` is the region, for example `eu-central-1`. It belongs in the privacy notice. Another region
   means a new project. That is easy now and hard later, so tell Claude now if you want one.
2. **SQL Editor**: run `show server_version;`. Expected: `17.` and a number. If not, tell Claude before phase 1 is
   deployed.

## B. App and signing key

*Tried: the commands for the key, the fingerprint and the check of an APK, with a throw-away key. Not tried: a beta
with your key, the registration, and an installation on a phone.*

FairNex Beta is an app of its own (`com.fairnex.app.beta`) next to the later store app (`com.fairnex.app`).
**The order matters: key, backup, registration, build, first installation.** Do not put a beta on any phone before the
registration, not even on yours: the free account accepts only app names that Android has never seen.

### B1. Create the key
1. In your password manager, make a password with 24 or more letters and digits, without `\`.
2. In **PowerShell**. Type the password only when it asks:
   ```powershell
   New-Item -ItemType Directory -Force D:\FairNex-keys
   & "D:\AndroidStudio\jbr\bin\keytool.exe" -genkeypair -keystore D:\FairNex-keys\fairnex-beta.jks -storetype PKCS12 -alias fairnex-beta -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=FairNex Beta"
   ```
3. Read the fingerprint, the line **SHA256**:
   ```powershell
   & "D:\AndroidStudio\jbr\bin\keytool.exe" -list -v -keystore D:\FairNex-keys\fairnex-beta.jks -alias fairnex-beta
   ```

**Check:** the output shows `CN=FairNex Beta` and the line `SHA256`. The fingerprint is not secret.

### B2. Back up the key
Without this key there are no more updates: every tester would have to uninstall the app and lose what was not sent.

1. Password manager: the password, the alias `fairnex-beta`, the fingerprint, and the file `fairnex-beta.jks`.
2. USB stick: only the file, **without** the password.
3. **Check, now and again before the test starts:** copy the file from the stick into a new folder, and the one from
   the password manager into another. Run the command from B1.3 on each copy, with the password from the password
   manager. Both show the same `SHA256`. Then delete the copies.

### B3. Create `key.properties`
Create the file `apps/user_app/android/key.properties` in the main folder of the repo. Git ignores it. Use `/` in the
path, not `\`:
```properties
beta.storeFile=D:/FairNex-keys/fairnex-beta.jks
beta.storePassword=<password from B1>
beta.keyAlias=fairnex-beta
beta.keyPassword=<the same password>
```

**Check:** `git status` does not list the file.

### B4. Create `config/prod.json`
Git ignores this file too. The key is in Supabase under **Settings > API Keys**, part **Publishable key**. The
address is always `https://<project-ref>.supabase.co`, and **Connect** at the top of the page shows it too. Do not copy
it from the Data API page: that one ends with `/rest/v1/`, and with it nobody can sign in.
```json
{
  "APP_ENV": "prod",
  "SUPABASE_URL": "https://<project-ref>.supabase.co",
  "SUPABASE_ANON_KEY": "<publishable key>"
}
```

**Check:** the address ends with `.supabase.co` and nothing after it. The key begins with `sb_publishable_`, never
with `sb_secret_`.

### B5. Register the app with Google
Google is starting to check who is behind an app, also outside its store.

- **Since 30 September 2026** in Brazil, Indonesia, Singapore and Thailand. Google's
  [FAQ](https://developer.android.com/developer-verification/guides/faq) says that an APK you share directly is not
  affected yet. If a tester lives there, try one phone first.
- **From January 2027** [in all
  countries](https://developer.android.com/blog/posts/android-developer-verification-2027), step by step over several
  months: first seven app stores, then every way to install. Google gives no date per country.
- Once the check reaches a phone, it neither installs **nor updates** an app that is not registered, except through a
  setting for experts ("advanced flow") with a waiting time of one day. This can happen in the middle of the test.

| | Free: limited distribution | Play Console |
| --- | --- | --- |
| Cost | nothing | $25 once |
| Phones | 50 at a time. A second phone counts too | no limit |
| Work per tester | you send a link, they send back a code, you type it in, within 7 days | none |
| Who can install the APK | only these phones, at the latest when the check reaches them | everybody who has the file |
| What others see | testers see your developer name | after the launch, Google Play shows your [legal name, country and an email address](https://support.google.com/googleplay/android-developer/answer/13628312) |
| Identity check | no ID. A Google payments profile with your legal name and address | yes. Google can ask for an ID and a credit card, and does not refund the $25 if they do not match |
| For the launch in Google Play | you still need the Play Console | the same account. A new personal account also needs a test with 12 people for 14 days |
| Changing later | to a full account in the same console: yes, with [a new account for $25 and a transfer of the app name](https://support.google.com/android-developer-console/answer/16640817). Google does not say whether a transfer to the Play Console works | not possible back to the free way |
| Google's pages | [Limited distribution](https://support.google.com/android-developer-console/answer/17131204) | [Account](https://support.google.com/googleplay/android-developer/answer/6112435), [registration](https://support.google.com/googleplay/android-developer/answer/16761053), [12 testers](https://support.google.com/googleplay/android-developer/answer/14151465) |

**Free way**
1. Turn on 2-Step Verification for your Google account.
2. Open the [Android Developer Console](https://android.google.com/developerconsole) and choose **Limited
   distribution**. Testers see your developer name: `FairNex` is a good one.
3. **Package names > Register package name**: `com.fairnex.app.beta`, **Next**, **Add key**: the SHA-256 fingerprint
   from B1.
4. For each phone: **Devices**, add a device with a name, send the link to the tester, type in the code they send
   back, **Add device**.

**Play Console**
1. [Sign up](https://play.google.com/console/signup) with a personal account, pay, and finish the identity check.
2. **Android developer verification > Package names > Register package name**: `com.fairnex.app.beta`, **Next**,
   **Add key**: the SHA-256 fingerprint from B1.

Do not register `com.fairnex.app`: Google Play does it when you create the store app.

**Check:** the list **Package names** shows `com.fairnex.app.beta` as **Registered**.

### B6. Build
Only after phase 1 is merged. Before that, `main` holds an app without a sign-in.

1. Every beta needs a higher number after the `+` in `apps/user_app/pubspec.yaml`, for example `0.1.0+2`, then
   `0.1.0+3`. Ask Claude for a pull request that raises it, and merge it. Android refuses a lower number.
2. In **Git Bash**, in the main folder of the repo:
   ```bash
   git switch main && git pull
   cd apps/user_app
   flutter build apk --flavor beta --dart-define-from-file=../../config/prod.json
   ```

If the build stops with "FairNex Beta cannot be signed", go to B3.

**Check:** the last line names `app-beta-release.apk`.

### B7. Check the APK before it goes out
In Git Bash, in the main folder of the repo:
```bash
APK=apps/user_app/build/app/outputs/flutter-apk/app-beta-release.apk
TOOLS=/d/Android/Sdk/build-tools/36.0.0
export JAVA_HOME='D:\AndroidStudio\jbr'
"$TOOLS/aapt2.exe" dump badging "$APK" | grep -E '^(package|application-label):'
"$TOOLS/apksigner.bat" verify --print-certs "$APK"
echo '<SHA256 from B1>' | tr -d ':' | tr 'A-F' 'a-f'
```
All of this must be true:
- `name='com.fairnex.app.beta'`, and `versionCode` is your new number
- `application-label:'FairNex Beta'`
- `CN=FairNex Beta`, never `CN=Android Debug`
- the line `SHA-256 digest` is the same as the last line

Then open the file on your own phone and install it. The welcome page must appear. You sign in for the first time in
D2: before part C no code can arrive. Never use `flutter run` or `flutter install` for the beta: they can remove the
app with its data.

### B8. Hand it out
**Only when the checklist in [part I](#i-before-the-first-tester) is complete.** Then send a private link, for
example from Google Drive. Gmail [blocks APK files](https://support.google.com/mail/answer/6590). Do not use a public
page: strangers could then sign up too. Tell the testers:

1. **Samsung:** first switch off **Settings > Security and privacy > Auto Blocker**. Many newer phones have it on, and
   then neither the installation nor an update works
   ([Samsung](https://www.samsung.com/in/support/mobile-devices/protect-your-galaxy-device-with-the-new-auto-blocker-feature/)).
   Switch it on again afterwards.
2. Open the link, load the file, and allow **Install unknown apps** for the browser once.
3. **Updates:** install the new file over the old app. Never uninstall it: what is not sent yet would be lost.

## C. Dashboard settings

*Not tried. The names come from Supabase's documentation and the source code of its dashboard.*

Keep this order, because each step needs the one before. All values are in the [table](#all-settings) below. Press
**Save changes** on every page.

### C1. Is phase 1 really deployed?
In Supabase's **SQL Editor** run:
```sql
select to_regprocedure('private.check_access_token(jsonb)');
```

**Check:** the answer is `private.check_access_token(jsonb)`. If it is empty, stop: the token hook (C5) would lock
everybody out.

### C1b. Does the API show only our functions?
In the **SQL Editor** run:
```sql
select rolconfig from pg_roles where rolname = 'authenticator';
```
**Check:** the answer contains `pgrst.db_schemas=api`. If not, stop and tell Claude. Never run `alter role
authenticator reset pgrst.db_schemas`, even if a help page suggests it: the dashboard value would count again.

Then open **Integrations > Data API > Settings** and set **Exposed schemas** to `api` only.

### C2. Mail server
1. Sign in to the Google account from A8, open [App passwords](https://myaccount.google.com/apppasswords) and create
   one with the name `FairNex Supabase`. It is shown once. Save it in your password manager.
2. Supabase: **Authentication > Emails > SMTP**. Fill in the fields. The warning about Gmail is normal.

From now on **never switch Enable custom SMTP off**, not even for a moment. That resets all mail texts and the mail
limit. Also, do not change the password of this Google account: it deletes the app password.

**Check:** load the page again. The switch is on, the password field is empty (it is never shown again).

### C3. Mail texts
A free project can change them only after C2.

1. Open the file `supabase/templates/sign_in_code.html` in the repo (it comes with phase 1) and copy all of it.
2. **Authentication > Emails > Templates**. Put the same subject and the same text into these five: **Confirm sign
   up**, **Magic link or OTP**, **Change email address**, **Reset password**, **Invite user**. A new address gets the
   first one, a known address the second.

**Check:** open each of the five again. Each contains `{{ .Token }}`, and none contains `{{ .ConfirmationURL }}`: the
app cannot use links.

### C4. The other settings
Go through the [table](#all-settings) from **Sign In / Providers** to **Enforce SSL**. Leave out the token hook (C5).

- **Email OTP length** must be `8`. With any other length nobody can sign in, because the app waits for 8 digits.
- **Sending emails**: C2 has set it to 30 per hour. Set `60`. On the day of the invitation you can use `100`, then go
  back. Leave the other limits as they are: they protect the codes against guessing.
- **Site URL** stays as it is until part E gives you the real address. The code mails do not need it.

**Check:** open **Sign In / Providers > Email** again. **Email OTP length** is `8`, **Email OTP expiration** is `600`.

### C5. Token hook
It refuses every sign-in by password.

1. **Authentication > Auth Hooks > Add hook > Customize Access Token (JWT) Claims hook**.
2. **Hook type**: Postgres. **Postgres Schema**: `private` (the page suggests `public`). **Postgres function**:
   `check_access_token`. The switch at the top is on. The page shows a few lines of SQL that it will run. That is
   expected: they give the same rights as our migration. Save.
3. **Check:** load the page again. The hook shows **Enabled**, the schema `private` and the function
   `check_access_token`.
4. Go on with part D at once.

**If nobody can sign in now:** open the hook again, switch **Enable Customize Access Token (JWT) Claims hook** off,
save, and tell Claude. Never use **Delete hook**: it changes rights in the database. While the hook is off, keep the
sign-ups off too.

### C6. Old keys
1. **Settings > API Keys**: disable the legacy keys `anon` and `service_role`, if there are any. FairNex uses only the
   publishable key.
2. **Settings > JWT Keys**, tab **JWT Signing Keys**: if you see **Migrate JWT secret**, click it, then **Rotate
   keys**. After two hours choose **Revoke key** for the old one
   ([Supabase on signing keys](https://supabase.com/docs/guides/auth/signing-keys)).

### All settings
Compare this table once a month and after every change to the mail server. Most of them cannot be tested from outside.

| Page | Setting | Value |
| --- | --- | --- |
| Emails > SMTP | Enable custom SMTP | on |
| | Sender email address, Username | the full Gmail address from A8 |
| | Sender name | `FairNex` |
| | Host, Port number | `smtp.gmail.com`, `465` |
| | Password | the app password, without spaces |
| Emails > Templates | Subject, in all five | `Your FairNex code / Dein FairNex-Code` |
| | Body, in all five | the whole file `supabase/templates/sign_in_code.html` |
| Sign In / Providers | Allow new users to sign up | **off** until the test starts (part I) |
| | Allow manual linking, Allow anonymous sign-ins | off |
| | Confirm email | on |
| Sign In / Providers > Email | Enable email provider | on |
| | Secure email change, Secure password change | on |
| | Minimum password length | `15` |
| | Password requirements | No required characters |
| | Enable magic links and email OTP | on |
| | **Email OTP expiration** | `600` |
| | **Email OTP length** | `8` |
| Sign In / Providers | Phone and all others | off |
| Rate Limits | Sending emails | `60` per hour |
| | Sign-ups, sign-ins (OTP, magic link) and so on | `30` in 5 minutes |
| | Sign-ins (PKCE and so on) and token refreshes | `150` in 5 minutes |
| | Token verifications | `30` in 5 minutes |
| | Minimum interval per user | `60` seconds |
| URL Configuration | Site URL | the address of the user app, after part E |
| | Redirect URLs | `com.fairnex.app.beta://auth-callback` and `com.fairnex.app://auth-callback`, after part E also `https://<address of the user app>/**`. No `localhost` |
| Auth Hooks | Customize Access Token (JWT) Claims hook | on, Postgres, `private`, `check_access_token` |
| Sessions | Access token expiry time | `3600` |
| | Detect and revoke potentially compromised refresh tokens | on |
| | Refresh token reuse interval | `10` |
| Multi-Factor | TOTP (App Authenticator) | Disabled, until the admin app needs it |
| Attack Protection | Enable Captcha protection | off: the app cannot do it yet |
| Audit Logs | Write audit logs to the database | off. Otherwise email addresses stay there after an account is deleted |
| Integrations > Data API > Settings | Exposed schemas | `api`, nothing else. A migration sets the same in the database, and that wins over this field. Keep both equal, so that nobody is misled |
| | Extra search path | `public`, `extensions` |
| | Max rows | `1000` |
| | Automatically expose new tables | off |
| | **Exposed tables, Exposed functions** | never touch, even if they show a warning: a change can give everybody rights on a table, or lock the app out. If it happened, tell Claude: D1 tries only one table and one function |
| Realtime > Settings | Allow public access to channels | off. Otherwise anybody with the public key can send messages through the project |
| Database > Settings > SSL Configuration | Enforce SSL on incoming connections | on |
| Settings > API Keys | Legacy `anon` and `service_role` keys | disabled |

All pages without another name are under **Authentication**. More: [mail
server](https://supabase.com/docs/guides/auth/auth-smtp), [mail
texts](https://supabase.com/docs/guides/auth/auth-email-templates),
[limits](https://supabase.com/docs/guides/auth/rate-limits),
[addresses](https://supabase.com/docs/guides/auth/redirect-urls), [token
hook](https://supabase.com/docs/guides/auth/auth-hooks/custom-access-token-hook),
[SSL](https://supabase.com/docs/guides/platform/ssl-enforcement).

## D. Test before you invite anybody

*Tried: the commands in D1 on the local Supabase with the code of phase 1. All answers were as expected. Not tried:
the hosted project and D2.*

### D1. Is everything closed?
These commands only read. In Git Bash, with your two public values:
```bash
U='https://<project-ref>.supabase.co'
K='<publishable key>'
get() { curl -sS -w ' -> %{http_code}\n' "$@"; }

curl -sS "$U/auth/v1/settings" -H "apikey: $K" | jq '{disable_signup, mailer_autoconfirm, phone_autoconfirm,
  saml_enabled, passkeys_enabled, on: [.external | to_entries[] | select(.value) | .key]}'
get "$U/auth/v1/health" -H "apikey: $K"
get "$U/rest/v1/profiles?select=id&limit=1" -H "apikey: $K"
get "$U/rest/v1/rpc/sync_overview" -H "apikey: $K"
get "$U/rest/v1/client_ops?limit=1" -H "apikey: $K" -H 'Accept-Profile: private'
get "$U/rest/v1/profiles?select=id&limit=1" -H "apikey: $K" -H 'Accept-Profile: public'
get "$U/auth/v1/admin/users" -H "apikey: $K"
get "$U/rest/v1/profiles?select=id"
```
| Answer | Expected | It proves |
| --- | --- | --- |
| Settings | `disable_signup` is `true`, the next four are `false`, `on` holds only `email` | only sign-in by mail is on |
| 1 | `200` | the key works |
| 2 | `404` and `PGRST205` | the API shows no table |
| 3 | `401` and `42501` | nobody calls a function without a sign-in |
| 4 | `406` and `PGRST106` | the internal tables are not reachable |
| 5 | `406` and `PGRST106` | the schema with the tables is not reachable |
| 6 | `401` or `403`, never a list | the list of users is closed |
| 7 | `401` | nothing works without a key |

If 2 or 5 answers anything else, also `401` or an empty list `[]`, the API shows the tables: stop and tell Claude.
The same if 3 answers `200`. If only `phone_autoconfirm` is `true`, open **Sign In /
Providers > Phone** and switch **Enable phone confirmations** on, but not the provider. If that cannot be saved, tell
Claude: it matters only when sign-in by phone is on.

Then open **Advisors > Security Advisor** in Supabase: it must show no errors.

### D2. Sign in on a real phone
Use the beta APK and mobile data, not your Wi-Fi.

**An exception to your rule that sign-ups stay off:** the first mail to a new address cannot be tested otherwise. So
switch them on only for steps 1 to 4, only for your own two test addresses, and only when the hook is **Enabled** (C5).

1. Switch **Allow new users to sign up** on.
2. Use an address that is **not** a member of your Supabase team. The mail arrives within a minute, comes from your
   FairNex Gmail address, has 8 digits and no link, and is not in the spam folder. Sign in.
3. Do the same with an address at another provider, for example Outlook. This time do not type the first code: wait a
   minute and ask for a second one. Only the second one works.
4. Switch the sign-ups **off** again. **Check:** load the page again. The switch is off.
5. Sign out and ask for a code for the same address. This mail is another text in Supabase, so check again: 8 digits,
   no link.
6. Type a wrong code: the app says so. Then the right one works. A code older than 10 minutes does not.
7. You are still signed in after more than an hour, after you closed the app fully, and after a restart of the phone.
8. Install the next beta over this one. You are still signed in, and everything is still there.

Do steps 7 and 8 on a Samsung phone too, if a tester has one.

## E. Web apps on Cloudflare Pages

*Not tried.*

**Not before phase 1 is merged.** With the Cloudflare token in GitHub, every approved deploy publishes the web apps.
Today they are empty and have no script rules. These rules (one file `_headers` per site), the corrected landing page
and the privacy notice come in a later pull request. Merge that one first.

1. Create a Cloudflare account only for FairNex.
2. **Manage account > Settings > Access management > Account API tokens > Create token**. Name:
   `fairnex-github-pages`. Permission: **Account > Cloudflare Pages > Edit**, nothing else. Expiry: one year. Save it
   in your password manager.
3. Copy the account ID: **Workers & Pages > Account Details**.
4. Create the three projects in Git Bash. It asks for the token, so the token is not in the command:
   ```bash
   read -rsp "Cloudflare token: " CF_TOKEN; echo
   read -rp "Account ID: " CF_ACCOUNT
   for name in fairnex-app fairnex-admin fairnex; do
     curl -sS "https://api.cloudflare.com/client/v4/accounts/$CF_ACCOUNT/pages/projects" \
       -H "Authorization: Bearer $CF_TOKEN" -H "Content-Type: application/json" \
       --data "{\"name\":\"$name\",\"production_branch\":\"main\"}" |
       jq '{ok: .success, address: .result.subdomain, errors: .errors}'
   done
   unset CF_TOKEN
   ```
   **Check:** three times `"ok": true`. Write down the three addresses. If a name is taken, the address gets a few
   extra letters. That is fine: the project name stays the same.
5. GitHub: check A4 again. Then add the two Cloudflare secrets (A6). `SUPABASE_URL`, which is there already, must have
   no `/` at the end.
6. Start **Actions > Deploy** by hand and approve it.
7. Supabase: set **Site URL** and the third **Redirect URL** (table in part C).

**Check:** open the address of the user app in a private window and sign in. The admin app stays offline until
phase 4.

Testers with an iPhone use the web app. They must first add it to the Home Screen and sign in there. Otherwise Safari
[deletes its data](https://webkit.org/tracking-prevention/) after 7 days without use.

## F. Backup

*Not built yet. You see the plan before anything is built, and the exact steps come with it.*

A free project has [no automatic backup](https://supabase.com/docs/guides/platform/backups). **No tester before one
full restore has worked.**

What it will do:
- A job in a private GitHub repo copies the data on a schedule and encrypts it with `age`, so that only your private
  key opens it. Photos are not in it.
- Its own database login can only read. It sees all rows despite Row Level Security, also the sign-in accounts.
- The restore test loads a backup into the **local** Supabase. Accounts, groups and balances must be the same as before.

After every restore into another project, run this in its SQL Editor before anybody uses its address, because a backup
does not contain it. Then repeat C1b and D1.
```sql
alter role authenticator set pgrst.db_schemas = 'api';
notify pgrst, 'reload config';
```

What you will prepare then:
1. The key pair for `age`. The private key goes into your password manager and on paper, never to GitHub and never onto
   the USB stick that holds the backups.
2. The private GitHub repo.
3. The password of the new login. You set it by hand, because it cannot be in a public repo. That is a change to the
   database outside `deploy.yml`, so it needs your OK.

**Once testers have data,** start a backup by hand before you approve a deploy with a new migration.

**Pause:** Supabase [pauses a free project](https://supabase.com/docs/guides/platform/free-project-pausing) after
about 7 quiet days and sends a mail about a week before. The backup alone may not prevent that. In a quiet week, open
the project in the dashboard.

## G. Google sign-in

*Not tried. Later: the app has no Google button yet, so these steps change nothing today.*

1. [Google Cloud console](https://console.cloud.google.com/auth/overview): create a project. Under **Branding** enter
   `FairNex` and a support address.
2. **Audience**: **External**. This cannot be undone if you choose Personal by mistake.
3. **Data Access**: only `openid`, `userinfo.email` and `userinfo.profile`.
4. **Clients > Create client > Web application**. **Authorized JavaScript origins**: the address of the user app.
   **Authorized redirect URIs**: `https://<project-ref>.supabase.co/auth/v1/callback`
5. Copy the client ID and the client secret straight into Supabase: **Sign In / Providers > Google**. The secret is
   shown only once.

The beta needs no client of its own. **Check:** sign in with Google in Chrome and on an Android phone. Until Google
has verified the brand, its page shows the Supabase address instead of the name FairNex.
More: [Supabase on Google sign-in](https://supabase.com/docs/guides/auth/social-login/auth-google).

## H. When something goes wrong

### Codes do not arrive
People who are signed in stay signed in. Look in this order:

1. The spam folder. Ask the tester to mark the mail as "not spam".
2. **Allow new users to sign up**. If it is off, a new address gets no code, and the app shows only a general error.
3. The logs in Supabase, for **Auth**. `over_email_send_rate_limit` means that the hourly limit is used up: wait, or
   raise it (C4). All testers share it.
4. The Gmail account. Is there a security warning? Gmail sends about
   [500 mails in 24 hours](https://support.google.com/mail/answer/22839), then it stops for up to a day. Was the
   Google password changed? Then create a new app password (C2) and type it into the SMTP page.
5. The second way: a second Google account, prepared like A8. Replace address, username and password on the SMTP page
   and save.

**Never switch Enable custom SMTP off and on.** Afterwards compare the table in part C.

### Other problems
| What happened | What to do |
| --- | --- |
| Many people on one Wi-Fi cannot sign in | After 30 requests only about one every 10 seconds gets through. Wait a few minutes. Invite at most 25 people at a time in one place |
| Codes arrive, but nobody can sign in, or everybody is signed out | **Email OTP length** must be `8` (C4). If it is, switch the token hook off (C5) |
| A deploy failed in **Apply migrations** | The failed file changed nothing, files before it stay. Claude fixes it in a new pull request |
| The log says that the password is wrong | Correct `SUPABASE_DB_PASSWORD` first, then start again. Several wrong tries can block the connection for a while |
| A migration worked but was wrong | Claude writes a new migration that corrects it. Never edit the old file, never repair tables in the dashboard. If data is gone, only a backup helps |
| The project is paused | Dashboard: open the project, **Resume project**. Possible for up to a year, but do not wait that long. Then compare the table in part C |
| The signing key or its password is lost | Use the backup (B2). Without one, tell the testers to open the app online first, so that everything is sent. Then they uninstall it and get a new app |

### A password, token or key leaked
Do this at once, then tell Claude **what** leaked, never the value.

| What | What to do |
| --- | --- |
| Supabase access token | Account > Access Tokens: delete it, then A5 |
| Database password | **Database > Settings**: **Reset database password**. Then change the secret `SUPABASE_DB_PASSWORD` and start a deploy by hand |
| Secret key (`sb_secret_...`) | **Settings > API Keys**: [replace it](https://supabase.com/docs/guides/security/rotate-leaked-api-keys) |
| Gmail app password | [App passwords](https://myaccount.google.com/apppasswords): remove it, create a new one, type it into the SMTP page |
| Cloudflare token | **Account API tokens**: delete it, create a new one, change the secret in `web` |
| Signing key **and** its password | Somebody else can now make updates of FairNex Beta. Warn the testers. The beta needs a new key and a new app |
| Project ref, publishable key, fingerprint | Nothing. They are public |

After a leaked database password or secret key, somebody may have read the testers' data. Then tell the testers too.

## I. Before the first tester
- [ ] Phase 1 is merged and deployed. The two extra checks are required for `main` (A2).
- [ ] The table in part C was compared line by line.
- [ ] Every step of part D worked with the beta APK.
- [ ] One full restore has worked (F), and the backup runs by itself.
- [ ] The app knows its minimum version: an app that is too old stops sending and says so. Without this, old apps
      cannot be stopped later.
- [ ] The privacy notice is online and linked in the app. It names the email addresses, the Gmail account, the region
      of the database (A9) and the backups.
- [ ] There are written steps for deleting a tester's account by hand. The app cannot do it before phase 4.
- [ ] You decided how the beta is registered (B5), and it is **Registered**.
- [ ] You know who has a Samsung phone, who has an iPhone, and in which countries the testers live.
- [ ] The backup of the signing key was checked again (B2).
- [ ] A second Google account for the mails is ready (H).
- [ ] **Last step:** switch **Allow new users to sign up** on. Then hand out the APK (B8), to at most 25 people at a
      time.
