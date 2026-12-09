# Security Policy

## Supported Versions

Security fixes are focused on the latest deployed web release of DompetKu.

| Version | Supported |
| --- | --- |
| Latest release | Yes |
| Older releases | Best effort |

## Security Model

DompetKu is a connected personal finance web app (PWA) using Google sign-in and UID-scoped Firebase Firestore data.

- Google sign-in authenticates access to account financial data through the shared account gate.
- Firestore Security Rules enforce ownership by the authenticated Firebase UID for every account path.
- No ads are included.
- No analytics or tracking is included.
- Account financial data belongs to the shared Firestore dataset; browser caches and queued changes remain isolated by account.
- Account changes dispose the previous account state and listeners. Pending writes must be synchronized or explicitly backed up before a confirmed discard and logout.
- Persistent browser caching requires trusted-device consent. Network use and cache retention are explained in the UI.
- Browser cache is not full database encryption.
- Backup files contain financial data and should be stored safely.
- Legacy browser data is not uploaded or removed silently; migration requires a saved backup, a visible target account, and explicit user action.
- Web bill reminder notifications omit bill names, amounts, and Google credentials, and close on logout or disable.

Do not treat DompetKu as a replacement for device-level security, encrypted storage, or a password manager.

## Reporting a Vulnerability

For non-sensitive bugs, open a GitHub issue.

For sensitive security issues, contact the maintainer privately through the maintainer's GitHub profile before publishing details.

Please include:

- A clear description of the issue
- Steps to reproduce
- Affected app version
- Browser version and OS
- Any relevant logs or screenshots with personal data removed

## Backup Safety

Backup and restore are user-controlled. DompetKu validates backup files before restore, but users should keep backup files in a safe place and avoid sharing them publicly.

DompetKu does not claim to be "100% secure". Security is handled as an ongoing maintenance responsibility.
