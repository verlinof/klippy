# Klippy — Design Document

**Date:** 2026-12-29
**Status:** Ready for user approval (builder check complete)
**Repository:** `c:\Users\marim\Documents\Project dan Belajar\flutter-app` (evolving the existing `catatan_singkat` starter project into **Klippy**)

## 1. Intent & Why

User wants a personal **Money Manager Android app** that works **100% offline without any server or MCP dependency**, with a fast, low-effort way to record transactions by importing **bank statement mutation screenshots** (multi-transaction lists, such as mobile banking history screens), while still keeping **quick manual transaction entry** first-class.

The app should look modern, calm, and intentional (**Graphite — Dark Precision**) without typical "AI slop" visual tropes (no neon purple gradients, no glassmorphism clutter, no oversized glowing cards, no generic SaaS chrome), and the Flutter codebase must follow **maintainable, testable best practices**.

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- Transform the existing Flutter starter project in `flutter-app` into **Klippy** (Android-first, package/app label updated to `Klippy`).
- **Offline multi-transaction screenshot scanning (v1 targets: BNI, Mandiri, GoPay):** pick an image from gallery or camera, run on-device Google ML Kit OCR (`google_mlkit_text_recognition`), reconstruct table/list rows using bounding boxes, parse dates/descriptions/amounts/direction (`income` vs `expense`) tailored to **BNI (BNI Mobile / wondr)**, **Mandiri (Livin')**, and **GoPay** history layouts (plus general fallback heuristics), ignore per-row running balances and non-transaction headers, sample text-region color near amounts as a secondary debit/credit hint (handling both light and dark screenshots), detect likely duplicates against stored transactions, and auto-suggest categories from keyword rules.
- **Review-before-save safety:** always show detected transactions in an interactive review screen where users choose the target wallet, toggle checkboxes (duplicates default to unchecked), convert any row to a `transfer` (with destination wallet), inspect raw OCR text if needed, edit amount/title/date/direction/category, and commit selected rows in one batch transaction.
- **First-class manual input:** dedicated, fast manual transaction bottom sheet/screen supporting **Expense**, **Income**, and **Transfer** (between two wallets), reachable in one tap from the main UI (`+ Manual` / quick action inside the `+` add flow).
- **Core money manager workflows:**
  - **Beranda (Home):** total balance across active wallets (hide/show privacy toggle persisted locally; note if archived wallets hold nonzero balance), monthly inflow/outflow summary, horizontal wallet strip, recent transactions grouped by date.
  - **Riwayat (History):** searchable, filterable transaction ledger (month, wallet, type, category) including historical transactions from archived wallets, with edit and delete + undo snackbar.
  - **Laporan (Reports):** clean monthly summary with spending breakdown by category (simple crisp horizontal bars / minimal chart) covering all historical transactions (excluding internal transfers), and local CSV export sheet with `Bulan ini` or `Semua transaksi` (including transfers with source & destination wallet columns).
  - **Dompet (Wallets & Settings):** manage wallets/accounts (create, edit, archive with confirmation warning if balance ≠ 0, adjust opening balance). First install pre-seeds starter wallets (`BNI`, `Mandiri`, `GoPay`, `Tunai` at `Rp 0`) so users can start immediately without an onboarding gate. Links to **Kelola Kategori & Kata Kunci** and **Preferensi** (toggle sembunyikan saldo default, info aplikasi & OCR offline).
- **Maintainable Flutter architecture:** strict feature-first separation (`core/`, `features/` with `data/`, `domain/`, `presentation/`), repository abstractions over SQLite, immutable value models, pure-Dart OCR parser & duplicate matcher covered by unit tests, and widget tests for key flows.

### Non-Goals (v1)
- No cloud backend, user accounts, login, or remote sync.
- No MCP server or desktop companion integration.
- No bundled/downloadable LLM or VLM weights (intentionally excluded after user chose Approach 3).
- No automatic background scraping of bank notifications or accessibility services.
- No multi-currency FX conversion (default currency is Indonesian Rupiah `IDR`, stored as integer minor/whole rupiah `int` — zero floating-point rounding bugs).
- No recurring bills scheduler, split-bill engine, or budgeting alerts in v1 (can be added cleanly later due to schema & modular architecture).

### Anti-Goals (would count as failure even if technically working)
- Silent auto-saving OCR transactions without user review/confirmation.
- Using `double` for money amounts or storing formatted strings like `"Rp 50.000"` as the canonical value.
- Putting OCR regex logic, SQL queries, or business rules inside Flutter widgets.
- Visual clutter: neon gradients, excessive elevation shadows, ALL-CAPS eyebrows, middot metadata spam, or misaligned non-tabular rupiah numbers.
- Breaking when an unfamiliar bank screenshot layout is scanned (parser must fail gracefully, show raw OCR lines, and allow manual correction or manual entry).

## 3. Constraints

- **Target platform:** Android first (project already contains `android/`, `web/`, and `lib/`). No iOS-specific work required in v1.
- **Current repo toolchain (verified):**
  - Dart SDK `^3.14.4`
  - Existing dependency: `material_ui: ^1.1.0` (must be checked for compatibility or retained cleanly with Material 3 components; builder should verify `pubspec.yaml` resolution on this SDK).
  - Android Gradle Plugin `9.3.1`, Kotlin `2.4.20`, Java 17 target, `compileSdk`/`minSdk`/`targetSdk` driven by Flutter Gradle plugin (`minSdk` must be ≥ 21 for ML Kit).
- **Offline-only runtime:** all database reads/writes, OCR inference, parsing, categorization, and duplicate matching execute on device. (Note: ML Kit Latin unbundled model may fetch once via Google Play Services if using unbundled artifact, OR use bundled `com.google.mlkit:text-recognition` artifact in Gradle for true zero-network first scan — **Decision: bundle the Latin text-recognition model or document clearly; prefer bundled model in Android config so first scan works offline**.)
- **Repo hygiene:** add `.superpowers/` to `.gitignore` so brainstorming artifacts stay local and untracked.
- **Build-safety note:** this repo uses very new AGP (`9.3.1`) / Kotlin (`2.4.20`) / Dart (`^3.14.4`). Builder must validate plugin compatibility (`google_mlkit_text_recognition`, `image_picker`, `sqflite`, `flutter_riverpod`, `share_plus` / file export, `image` for pixel sampling) early via `flutter pub get` and Android build check.

## 4. Approaches Considered

| Approach | How it works | Trade-offs | Outcome |
| --- | --- | --- | --- |
| **1. Hybrid: ML Kit OCR + Local Text LLM** | ML Kit extracts text + coordinates, then a 1.5B–3B quantized local LLM (`llama_cpp_dart` / `flutter_gemma`) parses messy layouts to structured JSON. | High flexibility on novel layouts and strong digit accuracy, but adds 1–2 GB model download, two-stage latency, and higher RAM/build complexity. | Not chosen |
| **2. Full On-Device VLM** | Pass screenshot directly to a multimodal local model (`flutter_gemma` / `llama.cpp` vision). | Understands colors/icons natively, but large (~2–4 GB), slower, higher RAM/OOM risk, and small VLMs risk misreading digits in dense mutation lists. | Not chosen |
| **3. Local OCR (`google_mlkit_text_recognition`) + Smart Heuristic Parser** | ML Kit reads text lines and bounding boxes locally; a pure-Dart parser reconstructs rows, parses Indonesian bank mutation formats, samples nominal pixel colors for inflow/outflow hints, flags duplicates, and suggests categories. | Lightweight, instant (<1 s), zero large model download, exact numeric recognition, lowest build risk on AGP 9.3.1 / Kotlin 2.4.20. Less flexible on exotic layouts, mitigated by an editable review screen + raw OCR inspector + manual input. | **Chosen by user** |

## 5. Product & Visual Design (Decided)

### Brand
- **App Name:** `Klippy`
- **Language:** Bahasa Indonesia for all UI copy (clear, concise, sentence case, active verbs like `Simpan 4 transaksi`, `Tambah manual`, `Scan mutasi`).

### Design System — Graphite (Dark Precision)
Defined centrally as typed theme tokens in `lib/core/theme/`:
- **Canvas background:** `#121418`
- **Surface (grouped containers, nav, sheets):** `#1A1D24`
- **Elevated surface (inputs, chips, icon badges):** `#242832`
- **Hairline divider / subtle border:** `#2C313D` (1px borders, no heavy drop shadows)
- **Primary text:** `#F2F4F7`
- **Secondary / muted text:** `#98A0AE`
- **Primary accent:** `#5294FF` (restrained cobalt blue — used for primary CTA, active indicators, selected states)
- **Inflow / positive money:** `#38C18D` (calm green; outflows stay `#F2F4F7` so lists stay serene instead of screaming red)
- **Warning / duplicate tag:** `#F0AD52` with soft tinted background `rgba(240, 173, 82, 0.14)`
- **Destructive action / validation error:** `#EF6B6B` (only for delete actions and form errors)
- **Typography:** clean geometric sans (`Instrument Sans` or `Inter` / `DM Sans` bundled via assets or `google_fonts` fallback to system sans so offline works identically — **Decision: bundle font files or use clean system sans fallback with guaranteed offline rendering; never rely on runtime font fetching**). Mandatory `FontFeature.tabularFigures()` on all monetary amounts and dates in lists.
- **Radius hierarchy:** bottom sheets `20`, grouped ledger containers `14`, inputs/buttons/account tiles `10`, pills/tags `999`.
- **Spacing rhythm:** 4 / 8 / 12 / 16 / 20 / 24 px; generous whitespace around balance hero.
- **Motion:** crisp, restrained Material/platform transitions on user actions (sheet slide, checkbox toggle, undo snackbar, subtle privacy-blur/mask transition). No decorative loops or staggered fade-in spam.

### Navigation & Key Screens
4 primary tabs + prominent center `+` / action control:
1. **Beranda** — header (`Klippy` + month selector pill), balance card (total saldo with eye toggle, pemasukan & pengeluaran bulan aktif), horizontal wallet chips (`BCA`, `Mandiri`, `GoPay`, etc.), section `Hari ini` / recent transactions grouped by date, tap transaction to edit.
2. **Riwayat** — month switcher, search bar, filter chips (Semua / Keluar / Masuk / Transfer, plus wallet & category filter sheet), date-grouped ledger with daily subtotal, swipe or menu delete with Undo snackbar.
3. **Aksi `+` (center button in bottom bar)** — tapping `+` opens a crisp two-option quick action sheet (or direct split):
   - **Scan mutasi** (pick from gallery or take photo -> OCR -> Review screen)
   - **Input manual** (fast manual transaction entry sheet)
   *(Decision: builder may also expose a direct secondary `+ Manual` icon button in the Beranda/Riwayat top bar so manual entry is literally 1 tap away as well.)*
4. **Laporan** — month selector, net cashflow summary, category spending breakdown (clean horizontal progress bars with percentage & rupiah total), tap category to jump to filtered Riwayat, and `Ekspor CSV` action.
5. **Dompet** — wallet list (total balance per wallet, tap to add/edit/archive, seed realistic empty-state or starter wallets on first install), links to **Kelola Kategori & Kata Kunci** and **Preferensi** (toggle sembunyikan saldo default, info aplikasi & OCR offline).

### Scan Mutasi & Review Flow
1. User taps **Scan mutasi** → chooses **Galeri** or **Kamera** (optional: pick default target wallet right on the review screen, pre-filled with the most recently used wallet).
2. App runs ML Kit Text Recognition on the image file (in background isolate only where needed; ML Kit itself runs natively off main thread) and passes `RecognizedText` blocks/lines with bounding boxes + optional decoded image pixels (via `package:image` or platform bitmap byte sampling) into the pure-Dart `MutationParser`.
3. **Parsing pipeline (pure Dart, unit-testable) — tuned for BNI, Mandiri, and GoPay:**
   - **Image pre-processing (tall/scroll captures & color sampling):** pass full-resolution or sensibly bounded image to ML Kit for crisp digit OCR; for `color_hint_sampler`, decode a downscaled copy (e.g., max width `1080px` using `package:image`) so memory stays bounded even on long scroll captures. Detect local background brightness around each amount box so green/red text hints work accurately on both light-mode and dark-mode screenshots.
   - **Row clustering:** group `OcrLine` items whose vertical midpoints overlap within a dynamic tolerance (e.g., `0.55 * medianLineHeight`) and sort items left-to-right within each row. Handle two-line transaction entries (description on line N, date/amount on line N+1, or date header line like `28 Des 2026` / `Desember 2026` applying to subsequent rows until the next date header).
   - **Bank-specific layout hints (auto-detected via header/vocabulary markers, with generic fallback):**
     - *BNI (BNI Mobile / wondr):* handles `DB` / `CR` suffixes or labels, multi-line transfer descriptions (`Transfer Ke`, `Transfer Dari`, `Pembayaran QRIS`), and ignores `Saldo Akhir` / `Total` / per-row running balance lines (when two rupiah numbers appear in the same row, select the delta/transaction amount tagged with `DB`/`CR`/`+`/`-` rather than the trailing balance column).
     - *Mandiri (Livin' by Mandiri):* handles date headers (`DD MMM YYYY`), outflow/inflow prefixes (`-Rp`, `+Rp`), merchant + payment method subtitles, and skips summary banners (`Pemasukan`, `Pengeluaran`, `Selisih`).
     - *GoPay (Gojek / GoPay):* handles merchant title + timestamp (`28 Des, 14:32`), right-aligned `-Rp` / `+Rp` amounts, green/dark color cues, and status badges (`Berhasil`, `Selesai`, `Diproses`) stripped from descriptions; skips non-settled/failed rows (`Gagal`, `Dibatalkan`) or leaves them unchecked with a note.
   - **Indonesian date recognition:** supports `DD/MM/YYYY`, `DD/MM/YY`, `DD/MM`, `DD MMM YYYY`, `DD MMM` (Indonesian & English month names: `Jan`, `Feb`, `Mar`, `Apr`, `Mei`/`May`, `Jun`, `Jul`, `Agu`/`Aug`, `Sep`, `Okt`/`Oct`, `Nov`, `Des`/`Dec`, `Hari ini`, `Kemarin`). Missing year defaults to the selected month/year or current year (clamping future dates back one year if month > current month).
   - **Amount recognition:** matches Indonesian formats (`Rp 50.000`, `Rp50.000,00`, `50.000,00`, `1.250.000`, `-28.000`, `+145.000`, `28,000.00`). Ignores obvious non-amount noise (timestamps `09:41`, account numbers, reference IDs, phone numbers, percentage strings, balance summary headers like `Saldo`/`Saldo Awal`/`Saldo Akhir`, and trailing running-balance amounts when a signed transaction amount is present). Normalizes to integer rupiah (`int amount`, always positive; direction stored separately).
   - **Direction (`expense` vs `income`) resolution priority:**
     1. Explicit sign/keyword (`+`, `CR`, `Kredit`, `Masuk`, `Terima`, `Gaji`, `Refund`, `Cashback`, `Top Up Masuk` → `income`; `-`, `DB`, `Debit`, `Keluar`, `Bayar`, `Beli`, `Pembayaran`, `Biaya` → `expense`).
     2. Pixel color hint sampled from the amount bounding box foreground relative to local background luminance (dominant green hue → `income`; dominant red/orange hue → `expense`; neutral black/white/gray → no override).
     3. Default fallback: `expense` (marked with lower confidence indicator so user verifies during review).
   - **Description cleanup:** removes extracted date/amount/DB/CR/status/noise tokens, collapses extra whitespace, preserves meaningful merchant/counterparty name.
   - **Auto-categorization:** matches lowercase description against stored `category_keywords` table (e.g., `kopi`, `warung`, `gofood`, `indomaret`, `pln`, `gaji`, `grab`, `tokopedia`), falling back to `Lainnya`.
   - **Duplicate detection (builder-settled defaults):** scoped to the **currently selected target wallet** (and **re-run immediately whenever the target wallet dropdown changes** in Scan Review). Compares each parsed row against existing `expense`, `income`, and both outbound/inbound sides of `transfer` rows in that wallet matching:
     - exact `amount` and effective `direction` (`transfer` matches `expense` on `wallet_id` and `income` on `to_wallet_id`)
     - within `±1 day` of `occurred_at`
     - normalized title similarity (lowercased punctuation-stripped token overlap ≥ 0.5 or substring match) — avoiding false positives on two distinct same-day purchases of the same amount.
     Flagged items show an amber `Duplikat` pill and start **unchecked** by default.
   - **Review screen (`Periksa hasil scan`):**
     - Summary strip showing source thumbnail (tap to zoom preview), detected layout/count, duplicate count, and target wallet dropdown chip (auto-preselected if OCR header matches `BNI`, `Mandiri`, or `GoPay`, else last-used wallet).
     - Checklist of parsed transactions (each editable via modal sheet: title, amount, type **`expense` / `income` / `transfer` + destination wallet picker**, date, category, note).
     - Toggle to view **Teks OCR mentah** (for debugging or manually copying missed entries) and button **Tambah manual** right in the review screen if the parser missed one row.
     - Sticky bottom CTA: `Simpan N transaksi` (disabled if `0` checked). Shows confirmation snackbar with total saved.
4. **Error & empty handling:** if OCR finds 0 transactions, show clear non-apologetic guidance ("Tidak ada baris transaksi yang terbaca. Pastikan screenshot menampilkan tanggal dan nominal dengan jelas."), preview the raw OCR text, and offer buttons for **Pilih gambar lain** or **Input manual**.

## 6. Architecture & Data Model

### Folder Structure (Feature-First, Clean Layered)
```text
lib/
  main.dart                     # Bootstrap, ProviderScope, KlippyApp
  app/
    router.dart                 # Clean navigation shell (4 tabs + pushed routes)
    klippy_app.dart             # MaterialApp, theme, locale (id_ID)
  core/
    theme/
      app_colors.dart           # Graphite palette tokens
      app_typography.dart       # Typography scale + tabular numerals helper
      app_theme.dart            # ThemeData assembly
    database/
      app_database.dart         # SQLite open, PRAGMA foreign_keys, versioned migrations
      schema_v1.dart            # DDL + seed categories, keywords, starter wallets
    utils/
      currency_formatter.dart   # IDR formatting/parsing (int rupiah)
      date_formatter.dart       # Indonesian date labels & grouping keys
      csv_exporter.dart         # RFC-4180 CSV serializer + share trigger
    widgets/
      amount_text.dart          # Consistent tabular rupiah display
      empty_state.dart          # Clean empty state component
      section_header.dart
  features/
    wallets/
      domain/wallet.dart
      data/wallet_repository.dart
      presentation/wallets_screen.dart
      presentation/wallet_form_sheet.dart
    categories/
      domain/category.dart
      data/category_repository.dart
      presentation/categories_screen.dart
    transactions/
      domain/transaction_item.dart
      domain/transaction_filter.dart
      data/transaction_repository.dart
      presentation/home_screen.dart
      presentation/history_screen.dart
      presentation/manual_entry_sheet.dart
      presentation/widgets/transaction_row.dart
    reports/
      domain/report_summary.dart
      presentation/reports_screen.dart
    scan/
      domain/ocr_models.dart           # Pure Dart OcrLine, OcrBox, ParsedTransaction
      domain/mutation_parser.dart      # Pure Dart row clustering, regex, direction, cleanup
      domain/duplicate_detector.dart   # Pure Dart duplicate matcher
      domain/color_hint_sampler.dart   # Pure Dart RGB->hue nominal color classifier
      data/mlkit_ocr_service.dart      # Wrapper around google_mlkit_text_recognition
      data/image_picker_service.dart   # Gallery/camera wrapper
      presentation/scan_controller.dart
      presentation/scan_review_screen.dart
      presentation/raw_ocr_sheet.dart
test/
  core/currency_formatter_test.dart
  features/scan/mutation_parser_test.dart
  features/scan/duplicate_detector_test.dart
  features/scan/color_hint_sampler_test.dart
  features/transactions/transaction_repository_test.dart
  features/transactions/manual_entry_sheet_test.dart
```

### Database Schema (SQLite v1)
- `wallets`
  - `id` `TEXT PRIMARY KEY` (UUID)
  - `name` `TEXT NOT NULL` (e.g., `BCA`, `Mandiri`, `GoPay`, `Tunai`)
  - `kind` `TEXT NOT NULL` (`bank`, `ewallet`, `cash`, `other`)
  - `initial_balance` `INTEGER NOT NULL DEFAULT 0` (whole rupiah)
  - `is_archived` `INTEGER NOT NULL DEFAULT 0`
  - `sort_order` `INTEGER NOT NULL DEFAULT 0`
  - `created_at` `INTEGER NOT NULL` (epoch ms)
- `categories`
  - `id` `TEXT PRIMARY KEY`
  - `name` `TEXT NOT NULL`
  - `type` `TEXT NOT NULL` (`expense` | `income`)
  - `icon_key` `TEXT NOT NULL` (string key mapped in UI, avoids storing raw codePoints)
  - `is_default` `INTEGER NOT NULL DEFAULT 0`
  - `sort_order` `INTEGER NOT NULL DEFAULT 0`
- `category_keywords`
  - `id` `TEXT PRIMARY KEY`
  - `category_id` `TEXT NOT NULL REFERENCES categories(id) ON DELETE CASCADE`
  - `keyword` `TEXT NOT NULL` (lowercased substring)
- `transactions`
  - `id` `TEXT PRIMARY KEY`
  - `wallet_id` `TEXT NOT NULL REFERENCES wallets(id)`
  - `to_wallet_id` `TEXT NULL REFERENCES wallets(id)` (non-null only when `type = 'transfer'`)
  - `category_id` `TEXT NULL REFERENCES categories(id) ON DELETE SET NULL` (nullable for transfers)
  - `type` `TEXT NOT NULL` (`expense` | `income` | `transfer`)
  - `amount` `INTEGER NOT NULL CHECK(amount > 0)` (whole rupiah)
  - `title` `TEXT NOT NULL`
  - `note` `TEXT NOT NULL DEFAULT ''`
  - `occurred_at` `INTEGER NOT NULL` (epoch ms, date/time of transaction)
  - `source` `TEXT NOT NULL` (`manual` | `ocr`)
  - `import_batch_id` `TEXT NULL` (groups rows saved from one scan)
  - `created_at` `INTEGER NOT NULL`
  - `updated_at` `INTEGER NOT NULL`
  - Indexes on `occurred_at DESC`, `wallet_id`, `category_id`, `(amount, type, occurred_at)`
- `preferences`
  - `key` `TEXT PRIMARY KEY`
  - `value` `TEXT NOT NULL` (stores `hide_balance`, `last_wallet_id`)

### Balance, Archival & Cashflow Accounting Rules
- **Wallet balance** = `initial_balance` + sum(`income` to wallet) − sum(`expense` from wallet) − sum(`transfer` where `wallet_id = W`) + sum(`transfer` where `to_wallet_id = W`).
- **Active vs archived wallets:** archiving hides a wallet from active pickers and Beranda wallet chips (showing a confirmation warning if balance ≠ 0). All historical transactions from archived wallets remain visible in Riwayat, Laporan, and CSV export. Beranda total balance sums active wallets, and if any archived wallet holds a non-zero balance, shows a subtle secondary caption indicating it.
- **Monthly Pemasukan / Pengeluaran** (on Beranda & Laporan) counts only `income` and `expense`; **`transfer` between own wallets is excluded** from income/expense totals so internal top-ups (e.g., Mandiri → GoPay) don't double-count spending.
- **CSV Export** exports RFC-4180 CSV with columns `date,type,wallet,to_wallet,category,title,amount,source,note` covering either `Bulan ini` or `Semua transaksi` (user chooses in export sheet), including `transfer` rows.
- Batch insert from OCR review executes inside a single SQLite database transaction (`db.transaction(...)`).

### Android Configuration
- Update `android:label="Klippy"` in `android/app/src/main/AndroidManifest.xml`.
- Rename Android `applicationId` and `namespace` to `id.klippy.app` (moving `MainActivity.kt` directory accordingly) and Dart package name in `pubspec.yaml` to `klippy`.
- Add camera/gallery permissions cleanly (Android 13+ photo picker via `image_picker` requires no broad storage permission; include `CAMERA` only if launching camera capture).
- Use bundled ML Kit Latin model dependency if compatible with AGP 9.3.1 / Kotlin 2.4.20; otherwise document clearly.

### Verification & Testing Strategy
- **Unit tests (pure Dart, fast):**
  - `mutation_parser_test.dart`: realistic multi-row fixtures for **BNI** (`DB`/`CR`, multi-line transfer, running balance filtering), **Mandiri Livin'** (date headers, `-Rp`/`+Rp`, summary banner skipping), **GoPay** (timestamps, status badges, failed row handling), noise filtering, and empty/garbled input.
  - `duplicate_detector_test.dart`: exact matches, `±1 day` window, same amount different title (no false positive), transfer outbound/inbound matching, target-wallet re-evaluation.
  - `color_hint_sampler_test.dart`: green inflow text and red outflow text on both light and dark backgrounds, plus neutral gray/black/white text.
  - `currency_formatter_test.dart`: Rupiah formatting and user text parsing (`50000`, `50.000`, `Rp 1.250.000`).
  - `csv_exporter_test.dart`: RFC-4180 escaping, month vs all filter, transfer rows.
  - `transaction_repository_test.dart`: wallet balance math including transfers, archived wallet queries, batch OCR import, edit/delete, monthly report exclusion of transfers (via `sqflite_common_ffi` in unit tests).
- **Widget tests:** manual entry validation & save flow, Beranda balance toggle, Scan Review checkbox/duplicate/transfer-edit/save flow.
- **Static analysis:** `flutter analyze` clean with zero errors/warnings under `flutter_lints`.
- **Android build check:** run `flutter build apk --debug` (or note any Windows sandbox restriction and run outside sandbox only when required).

## 7. Left to the Builder

- Exact package versions compatible with Dart `^3.14.4` (`flutter_riverpod`, `sqflite`, `sqflite_common_ffi`, `path_provider`, `path`, `google_mlkit_text_recognition`, `image_picker`, `image`, `uuid`, `intl`, `share_plus`).
- Whether to keep `material_ui: ^1.1.0` or use standard `package:flutter/material.dart` (check actual `material_ui` exports/compatibility in this repo first; prefer standard Flutter Material 3 APIs if `material_ui` conflicts with Riverpod/plugins).
- Exact bundled font choice (e.g., bundled `DM Sans` / `Instrument Sans` or crisp system Roboto/sans with `FontFeature.tabularFigures()`; must render identically offline).
- Exact seed list of Indonesian default categories (e.g., Makanan, Belanja, Transport, Tagihan, Hiburan, Kesehatan, Pendidikan, Lainnya; Pemasukan: Gaji, Bonus, Refund, Transfer Masuk, Lainnya) and sensible Indonesian keyword seeds.
- Exact micro-interaction durations and icon mapping inside `lib/core/widgets/`.
- Cleanly remove unused starter `NotesHomePage` / `CatatanSingkatApp` code and update `test/widget_test.dart`.

## 8. Calls Made During Design (for quick review)

- Pre-seed starter wallets `BNI`, `Mandiri`, `GoPay`, and `Tunai` at `Rp 0` on first install (skips onboarding gate so manual entry and scan work right away).
- Support converting OCR rows to `transfer` inside Scan Review, and match both sides of existing transfers during duplicate detection.
- Default duplicate detection to the currently selected target wallet (re-running when changed) and require title similarity alongside exact amount + `±1 day` window so two distinct same-day purchases of identical amount aren't falsely unchecked.
- Keep historical transactions from archived wallets in Riwayat, Laporan, and CSV export; warn on archiving when balance ≠ 0.
- Offer `Bulan ini` or `Semua transaksi` (including transfers) when exporting CSV.
- Rename Android `applicationId`/`namespace` to `id.klippy.app` and Dart package name to `klippy`.
