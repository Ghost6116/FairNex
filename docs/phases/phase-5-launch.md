# Phase 5 — Launch (weeks 19–21)

Goal: a public release on Google Play, the App Store and the web, with monitoring on.

## Read first
- .github/workflows/deploy.yml and release-mobile.yml, docs/SECURITY_AND_PRIVACY.md

## Tasks
- [ ] App icons, splash screens and store screenshots (in the order of the user diagram).
- [ ] Store listing text; privacy and data-safety forms that match SECURITY_AND_PRIVACY.md.
- [ ] Android signing and Play internal test upload, with the signing secrets in a protected GitHub
      environment (unless done for the testers in Phase 2); iOS signing and TestFlight upload (complete
      `release-mobile.yml`, for example with fastlane).
- [ ] Check the hosted project, the backups and the GitHub environments from Phase 2 once more. Raise the
      limit for mails per hour. Give the store reviewers a way to sign in without our mailbox.
- [ ] On a Mac: add German under Runner > Info > Localizations in Xcode. The App Store shows the
      languages from there.
- [ ] Deploy the user web app, admin web app and landing page to their domains.
- [ ] Landing page, from the test version to the public one, in both languages:
  - [ ] replace the notes about the test and the invitation, "How to take part" and "What comes next" with what
        works by then, and keep the sentence that expenses are not end-to-end encrypted
  - [ ] store links with the official badges; privacy policy, terms and, for Germany, an imprint in the footer
  - [ ] take `X-Robots-Tag: noindex` out of `apps/landing/_headers`, and write the `hreflang` addresses in full
        (search engines want them with the domain)
  - [ ] with our own domain on Cloudflare, switch "Email Address Obfuscation" off: it adds a script, which the
        script rules block, and the email links would stop working
- [ ] Open-source release: LICENSE, CONTRIBUTING.md, issue templates, README screenshots.
- [ ] Support screen in the app with donation links and no locked features.
- [ ] Budget and usage alerts on every hosting provider; cost monitor thresholds set in admin.

## Gate
Public release with monitoring and cost alerts on.
