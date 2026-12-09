# Release Checklist

Use this checklist before publishing a DompetKu Web release. Replace `{VERSION}` with the version from `pubspec.yaml`, without the `+build` suffix.

## Before Deploy

- Confirm `pubspec.yaml` has the intended version and build number.
- Run `flutter pub get`.
- Run `flutter analyze`.
- Run `flutter test`.
- Run Firestore rules emulator tests if `firestore.rules` changed:
  ```powershell
  firebase emulators:exec --project demo-dompetku --only 'firestore,auth' 'npm --prefix tools/firestore-tests test'
  ```
- Confirm `FIREBASE_WEB_API_KEY` is configured in Vercel Environment Variables (Production and Preview) and no secrets or `.env.local` are staged in Git.
- Deploy updated `firestore.rules` and `firestore.indexes.json` before releasing web clients that depend on them:
  ```powershell
  firebase deploy --project dompetku-web-f8e4e --only 'firestore:rules,firestore:indexes'
  ```

## Build Verification

Verify the production web bundle builds cleanly locally:

```bash
flutter build web --release --no-web-resources-cdn --dart-define-from-file=.env.local
```

## Deploy & Smoke Test (Vercel)

Vercel runs `bash scripts/vercel-build.sh` and serves `build/web`. After deployment, verify in mobile and desktop browsers:

- Refresh without an active session redirects to `/login`; active session opens account data on `/`.
- Google sign-in popup works on `/login` (check COOP `same-origin-allow-popups` header) and error states are clear.
- Switching accounts isolates data and clears previous account state/listeners.
- Creating transactions, wallets, budgets, bills, and goals synchronizes cleanly.
- Disconnected writes show pending state and sync without duplication on reconnect.
- Backup JSON export/import and CSV export work properly.
- `sqlite3.wasm` is served with MIME `application/wasm` for legacy browser migration.

## Tag & Release Notes

- Push tag `v{VERSION}` when marking a milestone release.
- Create GitHub Release `DompetKu v{VERSION}` with a short, accurate changelog.
