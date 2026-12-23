# Phase 3 — Pro features and the user web app (weeks 11–14)

Goal: every feature other apps sell as a paid upgrade, free in FairNex, and a web app that is as
good as the phone app.

## Read first
- docs/MONEY_LOGIC.md (currencies), docs/ARCHITECTURE.md (web specifics)

## Tasks
- [ ] Multi-currency: scheduled Edge Function fetches daily rates into `fx_rates`; each expense
      stores its rate; manual override; balances convert as in MONEY_LOGIC.md.
- [ ] Search across all history with SQLite full-text search in Drift (works offline).
- [ ] Receipt scan: ML Kit text recognition on mobile, editable line items, assign items to
      people, tax and tip spread in proportion. Web: attach a photo and add items by hand.
- [ ] Charts by category, month and person; per group and overall.
- [ ] CSV and PDF export of a group or all data.
- [ ] Invites: link (`/join/:inviteCode`), QR code, email; contacts picker on mobile only.
- [ ] Linking a placeholder member to an account, together with the invites. The history and all balances
      stay the same.
- [ ] Payment deep links (UPI, PayPal.me, Venmo) that open the user's own app; never handle money.
- [ ] Web polish: every screen laid out for phone width and desktop width; keyboard navigation;
      PWA manifest and icons; tested in Chrome, Safari and Firefox and in phone browsers.
- [ ] Our own small service worker, so the web app opens and reloads without a connection. Flutter no longer
      caches the app itself. Until then only an open tab works offline.
- [ ] Tests: export totals equal on-screen totals; currency conversion keeps nets summing to zero.

## Gate
Export totals match the screens, and the web app works on a laptop and a phone browser.
