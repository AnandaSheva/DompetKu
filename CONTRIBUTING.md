# Contributing to DompetKu

Thanks for your interest in improving DompetKu.

DompetKu is a connected personal finance web app (PWA). Contributions should preserve clean account data isolation, consistent financial rules, a lightweight mobile/desktop web experience, and user privacy.

See [the Firebase web guide](docs/firebase-web.md) for local setup and emulator testing.

## Local Setup

Copy `.env.example` to `.env.local` and set `FIREBASE_WEB_API_KEY`, then run:

```bash
flutter pub get
flutter analyze
flutter test
```

To build the production web bundle locally:

```bash
flutter build web --release --no-web-resources-cdn --dart-define-from-file=.env.local
```

## Branch Naming

Use short, descriptive names:

```txt
feat/budget-filter
fix/wallet-balance
docs/readme-polish
refactor/settings-sheet
```

## Commit Style

Use clear commit messages:

```txt
feat: add budget reset flow
fix: prevent transfer to same wallet
docs: update release checklist
test: cover bill reminder timing
```

## Development Principles

- Keep authentication and data aligned around Google sign-in and UID-scoped Firestore datasets.
- Avoid unnecessary dependencies.
- Use existing Firebase services for authentication and synchronization; do not add custom backend services, ads, analytics, or tracking.
- Preserve existing legacy browser data and require a saved backup and explicit migration to the selected account.
- Verify account isolation, interrupted connections, pending writes, and synchronization with Firebase emulators; never use production financial data for tests.
- Keep Bahasa Indonesia for app UI.
- Keep public documentation clear and direct.
- Do not commit secrets, local config, backups, or exported financial data.

## UI and UX

- Follow the existing design system.
- Keep controls readable and comfortable to tap/click on mobile and desktop browsers.
- Avoid heavy blur, excessive shadows, and expensive animations.
- Use simple, beginner-friendly wording in the app.

## AI-Assisted Contributions

AI-assisted pull requests are welcome when they are reviewed, scoped, and tested. Contributors are responsible for everything they submit.

- Do not submit unreviewed AI output.
- Mention AI assistance in the pull request if it materially affected the change.
- Do not use AI output to add secrets, tracking, or undocumented behavior.
- Follow [AGENTS.md](AGENTS.md) and [docs/ai-assisted-development.md](docs/ai-assisted-development.md).
- Run the required checks before opening a pull request.

## Before Opening a Pull Request

Run:

```bash
flutter analyze
flutter test
```

Update documentation when behavior, deployment process, or security assumptions change.
