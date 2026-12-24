# Roadmap

About 21 weeks for one person. The order matters more than the dates. Do not start a phase until
the gate above it passes. Each phase has a file in `docs/phases/` with its tasks; run it with
`/start-phase <n>`.

| Phase | Weeks | Delivers | Gate to pass |
| --- | --- | --- | --- |
| 0. Setup | 1 | Flutter workspace, both apps and both packages created, local Supabase, theme, CI green | CI is green; both Flutter apps build for the web; user_app also builds for Android (admin_web is web only) |
| 1. Core money loop | 2–6 | Sign-in by email code, friends, groups, every split type, balances, settle up, offline sync (in the browser: in an open tab) | Two devices edit offline, sync, and agree on every balance; expense_core at 100% coverage |
| 2. Social and polish | 7–10 | Hosted backend, mail service and backups for the first testers; activity, comments, simplify debts, categories, photos, recurring, push, dark mode, languages | Ten beta users finish a real trip with no data loss |
| 3. Pro features and user web | 11–14 | Multi-currency, search, receipt scan, charts, export, invites, payment links, responsive web, web app that opens offline | Export totals match the screens; the web app works on a laptop and a phone |
| 4. Admin web and hardening | 15–18 | Admin web app, admin tables and functions, privacy tests, crash reports, accessibility, account deletion | No test can read another group's data, or any expense as an admin |
| 5. Launch | 19–21 | Store listings and signing, web deploys, landing page, privacy policy, open-source release, donations | Public release with monitoring and cost alerts on |
