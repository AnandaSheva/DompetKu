<p align="center">
  <img src="assets/icons/app_icon.png" width="96" alt="DompetKu logo">
</p>

<h1 align="center">DompetKu</h1>

<p align="center">
  Connected personal finance tracking web app (PWA) with Google account sync.
</p>

<p align="center">
  DompetKu brings income, expenses, wallets, budgets, and financial planning into one account across your browsers and devices.
</p>

<p align="center">
  <a href="https://github.com/AnandaSheva/DompetKu/actions/workflows/flutter-ci.yml"><img alt="Flutter CI" src="https://img.shields.io/github/actions/workflow/status/AnandaSheva/DompetKu/flutter-ci.yml?branch=main&style=flat-square&label=Flutter%20CI"></a>
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white">
  <img alt="Web PWA" src="https://img.shields.io/badge/Platform-Web%20%2F%20PWA-2563EB?style=flat-square">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/License-MIT-blue?style=flat-square"></a>
  <img alt="Connected finance" src="https://img.shields.io/badge/Finance-connected-2563EB?style=flat-square">
</p>

## Product Direction and Implementation Status

DompetKu is developed exclusively as a Flutter Web application (PWA) hosted on Vercel. Financial data is scoped per authenticated Google account using Firebase Authentication and Cloud Firestore, so you can access the same account seamlessly on mobile and desktop browsers.

Browser storage is used only for optional persistent cache (with trusted-device consent), preferences, and explicit migration of legacy local browser databases. See [the Firebase web guide](docs/firebase-web.md) and [ROADMAP.md](ROADMAP.md).

## Branding

The public app name is **DompetKu**, with Dart package `dompet_sheva`.
Historical release notes and screenshots in `docs/` describe earlier releases; they have not been rewritten. Run `scripts/render-brand-icons.ps1` on Windows to render the SVG icon sources for web/PWA icons.

## Features

- Income and expense tracking
- Wallet management (with safe deletion preserving historical logs)
- Transfer between wallets
- Monthly budgets and financial calendar
- Recurring bill schedules with confirmed expense recording and web/PWA notifications
- Savings goals with manual progress and optional deadlines
- Analytics and cashflow summaries
- JSON backup and restore
- CSV transaction export
- Google sign-in and per-account Firestore synchronization

## Tagihan dan Target Tabungan

Buka **Tagihan** atau **Target tabungan** dari Beranda, atau
**Tagihan & Target Tabungan** dari Pengaturan. Jadwal tagihan mendukung
pengulangan mingguan, bulanan, dan tahunan. Pilih **Catat pembayaran** setelah
membayar untuk membuat satu transaksi pengeluaran dan memajukan satu periode.
**Lewati periode** hanya memajukan jadwal; tagihan juga dapat dijeda atau diedit.
Transaksi pengeluaran yang sudah ada dapat dijadikan jadwal untuk periode berikutnya.
Tanggal 29–31 mengikuti hari terakhir bulan pendek dan kembali ke tanggal asal
pada bulan yang mendukungnya.

Target tabungan menyimpan nominal tujuan, tenggat opsional, dan jumlah terkumpul
yang diperbarui manual. Progres tidak memindahkan uang atau mengubah saldo dompet.
Kedua fitur disertakan dalam backup JSON; backup lama tetap bisa dipulihkan.

Di web/PWA, pengingat tagihan bersifat opsional. Rekomendasi awal menyediakan
pilihan **Aktifkan** atau **Nanti saja**. Sakelar **Notifikasi tagihan** di
Pengaturan atau halaman Tagihan dapat diubah kapan saja. Izin browser hanya
diminta saat pengguna memilih aktif. Pengingat H-1 dan hari H diperiksa saat
DompetKu dibuka/aktif dan data akun selesai tersinkron; pengingat tidak berjalan
saat tab/PWA ditutup. Tidak ada pembayaran otomatis.

## Privacy Model

- Google sign-in and financial data scoped to the authenticated Firebase UID
- No ads
- No analytics or tracking
- Account financial data is stored in Google Firebase; browser caches require trusted-device consent and are cleared on logout
- Backup files contain financial data and should be stored safely

Internet access is used for Firebase Authentication and Firestore synchronization, alongside user-triggered downloads, external links, and sharing. Browser caches and backup files are not full database encryption. See [setup and verification](docs/firebase-web.md).

## Run & Build From Source

Requirements:

- Flutter stable (with web enabled)
- Chrome (for local web run/tests)

Configure `.env.local` from `.env.example` with `FIREBASE_WEB_API_KEY`, then run:

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --dart-define-from-file=.env.local
```

Production web build:

```bash
flutter build web --release --no-web-resources-cdn --dart-define-from-file=.env.local
```

For deployment and release steps, see [docs/release-checklist.md](docs/release-checklist.md) and [docs/firebase-web.md](docs/firebase-web.md).

## Tech Stack

- Flutter (Web)
- Dart
- Firebase Authentication
- Cloud Firestore
- Drift (models, legacy browser migration, and tests)
- Riverpod
- fl_chart
- Vercel

## Project Structure

```txt
lib/app       App bootstrap, theme, and providers
lib/core      Constants, enums, formatters, and helpers
lib/data      Cloud store, Drift models, repositories, backup, web notifications
lib/features  Feature-first UI modules
lib/shared    Shared layouts, widgets, and components
test          Unit and widget tests
web           Browser host project, service workers, and PWA manifest
```

## Roadmap

See [ROADMAP.md](ROADMAP.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## AI-Assisted Development

DompetKu includes repository-level instructions for AI-assisted development. AI-generated changes must follow the same standards as human contributions: small scope, no secrets, and passing checks.

- [AGENTS.md](AGENTS.md)
- [AI-assisted development guide](docs/ai-assisted-development.md)

## Automated Checks

The repository uses GitHub Actions for Flutter analyze/test checks, Dependabot for dependency updates, and CodeQL for code scanning.

## Security

See [SECURITY.md](SECURITY.md).

## Support Development

If DompetKu helps you, you can support its ongoing development here:

https://tako.id/shevaanandaa/gift

## License

DompetKu is released under the [MIT License](LICENSE).

Copyright (c) 2026 Sheva.
