# Single Title Input, Combined Mutation Titles & Cleaner Review UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Simplify transaction entry to a single `Judul` input, combine OCR/PDF mutation label + first 3–4 words of description into `title`, declutter `ScanReviewScreen`, and add an explicit edit button to both `ScanReviewScreen` and `PdfImportReviewScreen`.

**Architecture:** Extract a pure-Dart `MutationTitleFormatter` under `lib/core/utils/` shared by `MutationParser` and `BniPdfParser`. Remove the `Catatan (opsional)` input widget/controller from `ManualEntrySheet` and `ScanRowEditSheet` while preserving SQLite schema v1 (`transactions.note`) untouched for backward compatibility. Update both review screens to omit `note`, lighten `ScanReviewScreen` borders/pills, and expose a trailing `Icons.edit_outlined` button on every row.

**Tech Stack:** Flutter, Dart `^3.14.4`, `material_ui`, Riverpod 3, `sqflite`, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-31-single-title-and-review-ui-design.md`

## Global Constraints
- Keep SQLite schema v1 (`transactions.note TEXT NOT NULL DEFAULT ''`) untouched — no migration.
- Do not modify `BackupService` JSON format or `CsvExporter` columns.
- Preserve existing `note` values on legacy transactions when editing via `ManualEntrySheet` or `ScanRowEditSheet`.
- Category keyword matching must run against the full original label + description text (not the shortened title).
- Build strictly on top of existing uncommitted changes in `lib/features/pdf_import/presentation/pdf_import_review_screen.dart`.
- All user-facing text in Indonesian.

## Review Focus
- `BNI - DIN AMALIA SHALIHA` (single short prefix word before ` - `): must keep recipient name (`Transfer - BNI DIN AMALIA SHALIHA`), not cut to `Transfer - BNI`.
- Trailing city/branch suffixes (`WR. NASI KHAS SUNDA, PGDA - TANGE...`, `KOPI DOMU BSD QR - TANGSEL`): must strip suffix after `,` or ` - ` when prefix has >= 2 words and cap at 4 words.
- Long numeric IDs / phone numbers (`TOP UP GOPAY 6285733841588`, `DANA · 628821`, `BNI TABUNGAN - 9988776655`): must strip tokens with >= 5 digits.
- Multi-line subtitles in `MutationParser` (Livin' `Tarik Tunai` with 2 subtitle lines): must never double-prefix the label and must still match keywords from later lines.
- Edit icon button on both `ScanReviewScreen` and `PdfImportReviewScreen`: must remain clearly visible and tappable (`tooltip: 'Edit transaksi'`) without cramping the amount on narrow screens.

---

### Task 1: Create `MutationTitleFormatter` and unit tests
**Files:**
- Create: `lib/core/utils/mutation_title_formatter.dart`
- Test: `test/core/mutation_title_formatter_test.dart`
- [ ] Implement `MutationTitleFormatter.combine({required String label, required String description, int maxWords = 4})` and `shortenDescription(String raw, {int maxWords = 4})`.
- [ ] Verify all screenshot examples, `BNI - DIN AMALIA SHALIHA`, `DANA · 628821`, `Lainnya` generic promotion, empty description, and ellipsis handling pass unit tests.

### Task 2: Integrate formatter into `MutationParser` and `BniPdfParser`
**Files:**
- Modify: `lib/features/scan/domain/mutation_parser.dart`
- Modify: `lib/features/pdf_import/domain/bni_pdf_parser.dart`
- Modify: `test/features/scan/mutation_parser_test.dart`
- Modify: `test/features/pdf_import/bni_pdf_parser_test.dart`
- [ ] Track raw labels & subtitles separately in `MutationParser.parse` so multi-line subtitles combine cleanly into `title` with `note: ''` and keyword matching still uses the full text.
- [ ] Update `BniPdfParser._finalizeBniDraft` to combine `cleanedDetails.first` (label) and `cleanedDetails.skip(1).join(' ')` (description) with `note: ''` and keyword matching on the full text.
- [ ] Update parser tests to verify combined titles, empty notes, and preserved keyword matching.

### Task 3: Remove `Catatan (opsional)` input from `ManualEntrySheet` and `ScanRowEditSheet`
**Files:**
- Modify: `lib/features/transactions/presentation/manual_entry_sheet.dart`
- Modify: `lib/features/scan/presentation/scan_row_edit_sheet.dart`
- [ ] Remove `_noteController` and `Catatan (opsional)` field from both sheets; preserve `widget.existing?.note ?? ''` / `widget.item.note` on save.

### Task 4: Declutter `ScanReviewScreen` and add explicit edit button to both review screens
**Files:**
- Modify: `lib/features/scan/presentation/scan_review_screen.dart`
- Modify: `lib/features/pdf_import/presentation/pdf_import_review_screen.dart`
- Modify: `test/features/scan/scan_review_screen_test.dart`
- Modify: `test/features/pdf_import/pdf_import_review_screen_test.dart`
- [ ] `ScanReviewScreen`: remove `note` line, remove heavy card/pill borders in `_SummaryStrip`, `_TargetWalletSelectorCard`, and `_ParsedTransactionRow`, present clean single-line metadata with subtle exception-only tags (`Duplikat`, `Perlu dicek`, `Transfer → ...`), add trailing `IconButton(icon: Icons.edit_outlined, tooltip: 'Edit transaksi')`.
- [ ] `PdfImportReviewScreen`: remove `item.note` from row metadata and add matching trailing `IconButton(icon: Icons.edit_outlined, tooltip: 'Edit transaksi')`.
- [ ] Update review screen tests (including checking edit button visibility & tap flow, and updated PDF saved title/empty note expectation).

### Task 5: Full verification
- [ ] Run `flutter test` and `flutter analyze` and fix any issues.
