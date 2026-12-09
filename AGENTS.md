# AGENTS.md

This file is the primary guide for AI coding agents working on DompetKu.

## Project Overview

DompetKu is a connected personal finance web app (PWA) built with Flutter for Web, using Google sign-in and Firebase Firestore synchronization across browsers and devices.

Android / APK support has been retired; development focuses exclusively on the web application.

## Tech Stack

- Flutter (Web)
- Dart
- Firebase Authentication
- Cloud Firestore
- Drift (data models, legacy browser OPFS migration, and unit test database)
- Riverpod
- fl_chart
- Vercel (web hosting)

## Architecture Map

- `lib/app` for app bootstrap, theme, and global providers
- `lib/data` for database/models, cloud store, repositories, auth, and web bill notifications
- `lib/features` for feature-first UI and flows
- `lib/shared` for reusable UI components
- `lib/core` for constants, enums, formatters, and helpers
- `test` for unit and widget tests
- `web` for browser platform configuration, service workers, and PWA manifest

Keep database and platform logic out of UI widgets. Use repositories and providers for app state and data access.

## Commands

Run these checks before reporting completion:

```bash
flutter pub get
flutter analyze
flutter test
```

For production web builds:

```bash
flutter build web --release --no-web-resources-cdn --dart-define-from-file=.env.local
```

## Coding Rules

- Develop exclusively for web (mobile and desktop browsers, including installed PWAs).
- Use Google sign-in and per-account Firebase Firestore. Keep financial data and business rules consistent across devices using the same account.
- Treat browser storage as cache, device preferences, or a legacy migration source; account financial data belongs to the shared Firestore dataset.
- Keep user-facing app name as `DompetKu`.
- Use `dompet_sheva` for the Dart package and `dompet-sheva` for export filenames.
- Keep UI text in Bahasa Indonesia.
- Prefer small, reviewable changes.
- Use existing repositories, providers, theme tokens, and shared components.
- Do not rewrite working systems without a clear reason.
- Do not add unnecessary dependencies.
- Use the existing Firebase services for authentication and data synchronization. Do not add a custom backend, ads, tracking, or analytics.
- Do not commit generated junk, local exports, backups, or temporary reports.

## UI and UX Rules

- Keep the visual direction Apple-like/iOS modern, but lightweight.
- Use existing design tokens and reusable components.
- Keep touch targets comfortable on mobile web and layouts usable on desktop browsers.
- Use consistent account, loading, synchronization, retry, and error states.
- Maintain contrast and readability.
- Keep interactions fast and subtle.
- Avoid excessive blur, glass effects, shadows, gradients, or animation.
- Avoid generic Material defaults when an existing premium component exists.
- Keep copy clear, short, beginner-friendly, and professional.

## Security Rules

- Backup files contain financial data.
- Treat backup/import flows as security-sensitive.
- Browser cache is not full database encryption.
- Keep security and privacy claims accurate.

## Privacy Rules

- Require Google sign-in for account financial data.
- Synchronize financial data only within the authenticated Firebase UID.
- No ads.
- No analytics or tracking.
- No hidden network activity. Explain Google sign-in, Firestore synchronization, and browser caching in privacy copy.
- Internet access supports account authentication and financial data synchronization, plus user-triggered downloads, external links, or sharing where supported.

## Data Rules

- Use integer values for Rupiah.
- Keep Drift queries in repositories or DAOs, not directly in UI.
- Validate imports before destructive restore.
- Transfers must not count as income or expense.
- Preserve migration safety for existing legacy browser data.
- Show pending, synchronized, and failed states accurately. Cached data and queued changes must not be presented as confirmed server data.

## Firebase Rules for Web

- Gate account repositories behind completed auth-state initialization.
- Scope every cloud path to the Firebase UID and enforce ownership in Firestore Security Rules.
- Keep one shared subscription per account collection; never create a listener per widget.
- Ask for trusted-device consent before persistent browser caching.
- Preserve pending writes and block logout until synchronization succeeds.
- Legacy browser-data migration needs a saved backup, visible target account, and explicit user action; never upload or discard existing data silently.
- Stage destructive imports before atomically activating the replacement dataset.
- Use Firebase emulators for account isolation, rules, interrupted connections, pending writes, retries, and synchronization tests; never test on production financial data.
- Do not add Firebase Analytics or upload Google credentials to Firestore.

## Release Rules

- Deploy web builds intentionally (e.g. via Vercel with `FIREBASE_WEB_API_KEY` set in environment variables).
- Deploy required Firestore rules and indexes before releasing clients that depend on them.
- Keep release notes concise and accurate.

## Do Not Do

- Do not add custom backend services alongside Firebase.
- Use Firestore on the Spark plan; never enable billing automatically.
- Do not add ads, analytics, or tracking.
- Do not add chatbot or AI features to the app.
- Do not fabricate features in documentation.

## Report Format

When an AI agent changes code or repository files, report:

- Summary
- Changed files
- Tests run
- Build result
- New dependencies
- Permissions changed
- Known limitations
