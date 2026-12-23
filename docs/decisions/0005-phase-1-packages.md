# 0005 — Phase 1: packages, sign-in by code, and what is encrypted

Date: 2026-12-23 · Status: accepted · Adds to: 0001, 0002

## Context
Phase 1 adds the first packages that talk to a server, store data and use native code. Every package
costs build time, updates and trust, and some contact other companies without being asked. The same
phase decides how people sign in and which data gets encryption of its own.

## Decision

### Packages
Each one is added in the slice that first uses it. `pubspec.lock` holds the exact versions.

| Package (user_app) | Why |
| --- | --- |
| `supabase_flutter` 2.18.6 | Sign-in, data, storage and live signals of our backend |
| `flutter_secure_storage` 11.2.0 | Encrypts the saved sign-in on phones, nothing else |
| `shared_preferences` 2.5.6 | Small notes, such as whose database is open on this device |
| `drift` 2.36.0, `drift_flutter` 0.3.1, dev `drift_dev` 2.36.0 | The local database of 0001. `drift_flutter` opens it on every platform |
| `path_provider` 2.1.7 | Puts the database in the app's private support folder, not among the user's documents |
| `uuid` 4.7.0 | Ids made on the device, so everything can be created offline |
| `freezed_annotation` 3.1.0, dev `freezed` 4.0.3 | Immutable state with many fields, such as the expense form |
| `image_picker` 1.2.4 | Choosing a profile photo |
| `image` 4.14.0 | Saves the photo again as a small JPEG. The picker alone keeps a PNG as it is and keeps the location inside the photo |
| `http`, `web` | Our own code uses them directly: network errors, and the browser's online signal and storage |
| dev `fake_async`, `integration_test` | Time in tests, and end-to-end tests |

- **Icons:** the official Lucide font as a file in `packages/app_ui`, with its licence (ISC). The designs
  are drawn in this style. No icon package: those we looked at come from single maintainers, and one
  would add about 3 MB to the web app.
- **SQLite** comes with Drift. The first build downloads it from GitHub and checks its hash.

### Sign-in
- **A code by email instead of a password:** 8 digits, valid for 10 minutes, usable once. Nobody can
  forget, reuse or leak a password we never ask for. The mail holds no link, because mail scanners open
  links and use them up, and a link can open in the wrong browser.
- **Google and Apple** use Supabase's browser flow. The buttons stay hidden until the accounts exist.
- Supabase's address for passwords cannot be switched off alone. So the server refuses every sign-in by
  password. End-to-end tests sign in with a code from the local mailbox.

### Encryption
- **The saved sign-in on phones** is encrypted, because a copy of it lets someone act as the user. If it
  cannot be read, the app asks for a new sign-in and never deletes data.
- **The phone's database gets no second encryption.** The phone already encrypts its storage. Our key
  would lie on the same phone, and a lost key would mean lost expenses that were never sent. One
  function opens the database, so encryption can be added later.
- **No end-to-end encryption.** A lost key would mean lost expenses, and the server could no longer check
  that shares add up. The honest consequence: whoever runs the Supabase project, and the hosting
  provider, can technically read expenses. Public texts must never say otherwise.

The full list is in [SECURITY_AND_PRIVACY.md](../SECURITY_AND_PRIVACY.md).

## Alternatives considered
- **`google_sign_in`**: its web part loads a script from Google at every start, also for people who
  never use Google. That breaks 0003. CI searches both web builds for that script.
- **`sign_in_with_apple`**: cannot be tested without a Mac and a paid Apple account. Look again before
  the first iPhone release.
- **`connectivity_plus`**: tells us about a network, not about a reachable server. The app has to try
  again after a failed request anyway.
- **`json_serializable`**, named in 0002: not needed yet. Drift's row classes read and write JSON.
- **Mock packages** (`mocktail`, `mockito`): one handwritten fake server can also lose, delay and repeat
  messages.
- **Magic links**: need a domain and app links.

## Consequences
- Without a mail service nobody can sign in. The local Supabase catches all mail. The hosted project
  needs its own mail service before the first testers ([phase 2](../phases/phase-2-social.md)).
- The first build needs a network, and Android builds now compile native code (CMake).
- Someone who holds an unlocked phone can open the app and see its data.
- Before adding a package, check what it contacts at the start of the web app, and whether its widgets
  import `flutter/material.dart` (0002).
