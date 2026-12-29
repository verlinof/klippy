# Klippy

Offline-first Android Money Manager built with Flutter, featuring local Google ML Kit OCR scanning for Indonesian bank mutation screenshots (such as **wondr by BNI**, **Livin' by Mandiri**, and **GoPay**) alongside fast manual transaction entry.

## Features

- **100% offline local storage** using SQLite (`sqflite`) with versioned migrations and strict integer whole-rupiah accounting (`CHECK(amount > 0)`).
- **Local OCR mutation scanner** powered by bundled `google_mlkit_text_recognition` (Latin script) — reads text and amounts only (no cloud server, no MCP, no large LLM download).
- **Review-before-save flow** with explicit target wallet selection, duplicate detection (`±1 day`, exact amount, effective direction including transfers, and title similarity), editable rows, raw OCR viewer, and transfer conversion.
- **First-class manual entry** for `Pengeluaran`, `Pemasukan`, and `Transfer` between unlimited custom wallets (`Bank`, `E-Wallet`, `Tunai`, `Lainnya`).
- **Custom categories & keywords** manageable from **Dompet → Kategori & kata kunci** or inline via **Kategori baru** chips.
- **Reports & CSV export** with monthly category spending breakdown (excluding internal transfers) and RFC-4180 export (`Bulan ini` or `Semua transaksi`).

## Getting Started

```powershell
flutter pub get
flutter test
flutter analyze
flutter run
```

## Architecture

Feature-first layered structure under `lib/`:

- `lib/app/` — app shell, bottom navigation, Riverpod providers
- `lib/core/` — Graphite dark theme tokens, SQLite schema/database, formatters, CSV exporter, shared widgets
- `lib/features/wallets/` — wallets domain, repository, first-run wallet setup, wallet management UI
- `lib/features/categories/` — categories, keyword rules, and inline category form dialog
- `lib/features/transactions/` — ledger, filters, manual entry sheet, home & history screens
- `lib/features/reports/` — monthly cashflow summary and CSV export
- `lib/features/scan/` — pure-Dart mutation parser, duplicate detector, ML Kit OCR wrapper, and review UI
