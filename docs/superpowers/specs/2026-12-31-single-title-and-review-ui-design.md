# Single Title Input, Combined Mutation Titles & Cleaner Review UI

Date: 2026-12-31
Status: Draft (awaiting user approval)

## Intent & Why

1. Entering transactions feels slower than necessary because forms ask for both **Judul / merchant** and **Catatan (opsional)** even though the main ledger (`TransactionRow` on Beranda and Riwayat) only displays `title`.
2. Bank mutations (e.g. wondr by BNI / Livin' by Mandiri / PDF statements) split each item into a short type label (`Pembayaran QRIS`, `E-Wallet`, `Biaya`, `Transfer`) and a long merchant/description line (`WR. NASI KHAS SUNDA, PGDA - TANGE...`, `TOP UP GOPAY 6285733841588`). The meaningful merchant name is in the first 3–4 words.
3. On **Periksa hasil scan** (`ScanReviewScreen`), each row is visually crowded (2-line title + 2-line note + bordered pills everywhere) and has no visible edit button, so users don't realize rows can be edited. The same edit-discoverability issue exists on `PdfImportReviewScreen`.

## Goals, Non-Goals & Anti-Goals

### Goals
- Remove the **Catatan (opsional)** input field from `ManualEntrySheet` and `ScanRowEditSheet`, leaving a single **Judul** input (keeping `existing.note` preserved only when editing legacy records, or empty `''` for new entries).
- Share one pure-Dart title combiner (`lib/core/utils/mutation_title_formatter.dart`) used by both `MutationParser` (OCR) and `BniPdfParser` (PDF):
  - Combines `<label> - <3–4 kata pertama deskripsi>` into `title` and leaves `note` empty (`''`).
  - Strips trailing location/branch clauses after `,` or ` - ` (e.g., `, PGDA - TANGE...`, ` - TANGSEL`) and removes long numeric IDs / phone numbers (e.g., `6285733841588`, long account/ref digits).
  - Caps the extracted description segment at 4 words.
  - When the primary label is generic (`Lainnya`, `Other`) or empty, uses the shortened description directly without prefixing `Lainnya -`.
  - When there is no subtitle/description line, keeps the primary label as-is.
  - Still runs category keyword matching against the **full** original text (label + full description) so auto-categorization accuracy isn't lost.
- Declutter `ScanReviewScreen` rows and summary containers to align with Klippy's calm Obsidian aesthetic (removing heavy bordered pills, removing the `note` subtext, keeping metadata compact on a single clean line with subtle tags only for exceptions like `Duplikat`, `Perlu dicek`, or invalid transfer).
- Add an explicit, accessible **edit icon button** (`Icons.edit_outlined`, tooltip `'Edit transaksi'`) on every row in **both** `ScanReviewScreen` and `PdfImportReviewScreen` (while keeping whole-row tap working too).

### Non-Goals
- Dropping the `transactions.note` SQLite column or introducing schema v2 migration.
- Changing `BackupService` JSON format or `CsvExporter` columns.
- Altering duplicate detection logic, running-balance verification, or Android native PDF/OCR extraction.

### Anti-Goals
- Losing existing `note` data for previously saved transactions in SQLite or breaking v1 JSON backups.
- Losing auto-categorization matches when a keyword appears after the 4th word of the raw description.
- Making the edit button look disabled or shrinking tap targets below comfortable touch size.

## Constraints
- Preserve SQLite schema v1 (`transactions.note TEXT NOT NULL DEFAULT ''`).
- Preserve `ManualEntrySheet`'s `returnDraftOnly` flow and `ScanRowEditSheet`'s return contract.
- Keep all user-facing copy in Indonesian consistent with Klippy.
- Note: `pdf_import_review_screen.dart` already has uncommitted UI polish in the working tree; build strictly on top of it without reverting those changes.

## Approaches Considered

1. **Pendekatan A — Hide `note` in UI & parsers, keep DB schema v1 intact (Chosen)**
   - Removes `Catatan (opsional)` from both edit/entry sheets, introduces a shared `mutation_title_formatter.dart` used by OCR and PDF parsers, declutters `ScanReviewScreen`, and adds an explicit edit button to both `ScanReviewScreen` and `PdfImportReviewScreen`.
   - *Trade-off*: `note` column remains in SQLite/backup/CSV (unused by new entries), avoiding migration risk and preserving full backward compatibility.
2. **Pendekatan B — Drop `note` across SQLite schema v2, backup, and CSV**
   - Same UI and parser changes plus table-rebuild migration v1→v2 and removing `note` from all models/exports.
   - *Trade-off*: cleaner schema on paper, but higher regression risk and breaks v1 backup/CSV compatibility.

**Decision:** User chose **Pendekatan A**, applied consistently to both OCR scan and PDF statement import.

## Title Formatting Examples

| Label | Raw description | Resulting `title` | `note` |
|---|---|---|---|
| `Pembayaran QRIS` | `WR. NASI KHAS SUNDA, PGDA - TANGE...` | `Pembayaran QRIS - WR. NASI KHAS SUNDA` | `''` |
| `Pembayaran QRIS` | `BUBUR AYAM JUNA, SAMARA V - TANG...` | `Pembayaran QRIS - BUBUR AYAM JUNA` | `''` |
| `Pembayaran QRIS` | `KOPI DOMU BSD QR - TANGSEL` | `Pembayaran QRIS - KOPI DOMU BSD QR` | `''` |
| `E-Wallet` | `TOP UP GOPAY 6285733841588` | `E-Wallet - TOP UP GOPAY` | `''` |
| `Biaya` | `EWALLET TOP UP GOPAY` | `Biaya - EWALLET TOP UP GOPAY` | `''` |
| `Pembayaran QRIS` | `SOTO SEMARANG BU DIYAH - TANGSEL` | `Pembayaran QRIS - SOTO SEMARANG BU DIYAH` | `''` |
| `Lainnya` | `Pengkreditan gaji` | `Pengkreditan gaji` | `''` |
| `Transfer` | *(empty)* | `Transfer` | `''` |

## Files to Create / Modify

- **Create**: `lib/core/utils/mutation_title_formatter.dart` — pure-Dart helper for shortening descriptions and combining label + short description.
- **Modify**: `lib/features/scan/domain/mutation_parser.dart` — use `MutationTitleFormatter` when attaching subtitle lines; keep `note: ''` and match keywords against full label + subtitle.
- **Modify**: `lib/features/pdf_import/domain/bni_pdf_parser.dart` — use `MutationTitleFormatter` in `_finalizeBniDraft`; keep `note: ''` and match keywords against full label + detail lines.
- **Modify**: `lib/features/transactions/presentation/manual_entry_sheet.dart` — remove `Catatan (opsional)` field and controller; preserve `existing?.note ?? ''` when editing legacy records.
- **Modify**: `lib/features/scan/presentation/scan_row_edit_sheet.dart` — remove `Catatan (opsional)` field and controller; preserve `widget.item.note` on save.
- **Modify**: `lib/features/scan/presentation/scan_review_screen.dart` — declutter `_SummaryStrip`, `_TargetWalletSelectorCard`, and `_ParsedTransactionRow` (single-line calm metadata, no `note` line, lighter border usage) and add a visible trailing `Icons.edit_outlined` edit button (`tooltip: 'Edit transaksi'`).
- **Modify**: `lib/features/pdf_import/presentation/pdf_import_review_screen.dart` — remove `item.note` from row metadata and add a visible trailing `Icons.edit_outlined` edit button (`tooltip: 'Edit transaksi'`).
- **Tests**:
  - **Create**: `test/core/mutation_title_formatter_test.dart`
  - **Update**: `test/features/scan/mutation_parser_test.dart`
  - **Update**: `test/features/pdf_import/bni_pdf_parser_test.dart`
  - **Update**: `test/features/scan/scan_review_screen_test.dart`
  - **Update**: `test/features/pdf_import/pdf_import_review_screen_test.dart`

## Builder Details (Left to Builder)
- Exact separator/token-stripping regex edge cases in `MutationTitleFormatter` (e.g., preserving `WR.`, `PT.`, avoiding trailing punctuation/conjunctions, handling `·` bullets like `DANA · 628821` cleanly).
- Exact spacing, icon sizing, and alignment between amount and edit button in both review rows so amounts stay legible on narrow screens.

## Verification
- `flutter test` — all unit & widget tests pass.
- `flutter analyze` — zero new issues.
