# Phase 5 — Launch (weeks 19–21)

Goal: a public release on Google Play, the App Store and the web, with monitoring on.

## Read first
- .github/workflows/deploy.yml and release-mobile.yml, docs/SECURITY_AND_PRIVACY.md

## Tasks
- [ ] App icons, splash screens and store screenshots (in the order of the user diagram).
- [ ] Store listing text; privacy and data-safety forms that match SECURITY_AND_PRIVACY.md.
- [ ] Android signing and Play internal test upload; iOS signing and TestFlight upload
      (complete `release-mobile.yml`, for example with fastlane).
- [ ] Production Supabase project; GitHub secrets (where each one goes is at the top of
      `.github/workflows/deploy.yml`); the `production` environment with you as
      required reviewer; the `web` environment, limited to `main`; a protected environment for the Android signing
      secrets, used by `release-mobile.yml`; branch protection on `main`.
- [ ] On a Mac: add German under Runner > Info > Localizations in Xcode. The App Store shows the
      languages from there.
- [ ] Deploy the user web app, admin web app and landing page to their domains.
- [ ] Landing page: what it is, the free-forever promise, store links, web app link, privacy
      policy, terms.
- [ ] Open-source release: LICENSE, CONTRIBUTING.md, issue templates, README screenshots.
- [ ] Support screen in the app with donation links and no locked features.
- [ ] Budget and usage alerts on every hosting provider; cost monitor thresholds set in admin.

## Gate
Public release with monitoring and cost alerts on.
