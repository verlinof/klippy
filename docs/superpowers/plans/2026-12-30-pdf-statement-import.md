# PDF Statement Import Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an offline Android PDF e-statement import flow (starting with password-protected **BNI / wondr Laporan Mutasi Rekening** PDFs) with full bulk review and 1-to-1 duplicate detection, kept cleanly separated from the existing screenshot OCR flow.

**Architecture:** A dedicated Kotlin MethodChannel plugin (`id.klippy.app/pdf_statement`) wraps Android's `ACTION_OPEN_DOCUMENT` picker and Apache 2.0 `com.tom_roush:pdfbox-android` to unlock encrypted PDFs in memory and extract coordinate-tagged text lines across all pages. A new Flutter feature module (`lib/features/pdf_import/`) parses BNI tables (with summary & running-balance verification plus a generic fallback), runs 1-to-1 duplicate matching, and saves selected rows with `source: 'pdf'` via existing repositories. Existing screenshot files under `lib/features/scan/` remain untouched.

**Tech Stack:** Flutter / Dart (`^3.14.4`), Riverpod (`^3.5.0`), SQLite (`sqflite`), Android Kotlin (`minSdk 21`, JDK 17), `com.tom_roush:pdfbox-android:2.0.27.0`, `material_ui`.

**Spec:** [2026-12-30-pdf-statement-import-design.md](../specs/2026-12-30-pdf-statement-import-design.md)

## Global Constraints

- Do NOT modify any file under `lib/features/scan/` — only import shared types/widgets read-only (`ocr_models.dart`, `ScanRowEditSheet`, `RawOcrSheet`).
- Do NOT add new Dart pub dependencies (document picking uses Android `ACTION_OPEN_DOCUMENT` inside `PdfStatementPlugin.kt`).
- Do NOT revert or include unrelated existing uncommitted edits (`lib/features/transactions/presentation/manual_entry_sheet.dart`, `android/app/proguard-rules.pro`, or unrelated lines in `android/app/build.gradle.kts`).
- Keep strict integer whole-rupiah accounting (`CHECK(amount > 0)`, no floating-point currency math).
- Never save, log, or transmit PDF passwords or raw PDF files off-device; always delete cached temp PDF files on completion, cancel, or unrecoverable error.
- Save imported transactions with `source: 'pdf'` (no DB migration required — `SchemaV1` has no `CHECK` constraint on `source`).
- All user-facing strings must be in Indonesian matching Klippy's tone.

## Review Focus

1. **Pages 2–12 omitting or slightly shifting column headers** — parser carries forward last known column x-boundaries from earlier pages so subsequent pages parse cleanly (tested in Task 2).
2. **Wrong password retry without re-picking file** — `PdfStatementPlugin` keeps the cached temp file on `INVALID_PASSWORD` / `PASSWORD_REQUIRED` and only deletes it on extraction success, cancel, or unrecoverable error (verified in Task 1 & Task 5).
3. **Unchecking duplicates or adding manual drafts does not falsely fail balance check** — `StatementSummary` verification computes solely over PDF-originated rows, reflecting edits to their amount/type while ignoring `selected` state and manually added drafts (tested in Task 4).
4. **Repeat purchases at the same merchant on the same day** — 1 existing DB row flags at most 1 matching PDF row (1-to-1), prioritizing exact timestamp match (tested in Task 3).
5. **Image-only / scanned PDF with no text layer** — empty extracted lines trigger temp file cleanup and a clear Indonesian message pointing the user to **Scan mutasi** screenshot (tested in Task 2 & Task 5).

---

### File Structure

- Create: `android/app/src/main/kotlin/id/klippy/app/PdfStatementPlugin.kt` — MethodChannel `id.klippy.app/pdf_statement` (`pickPdf`, `extractPdfText`, `deleteTempPdf`).
- Modify: `android/app/build.gradle.kts` — add `com.tom_roush:pdfbox-android:2.0.27.0` dependency.
- Modify: `android/app/src/main/kotlin/id/klippy/app/MainActivity.kt` — register `PdfStatementPlugin` and forward `onActivityResult`.
- Create: `lib/features/pdf_import/data/pdf_statement_service.dart` — Dart wrapper and typed models/exceptions around MethodChannel.
- Create: `lib/features/pdf_import/domain/bni_pdf_parser.dart` — pure-Dart BNI/wondr statement parser, summary & per-row running-balance verifier, and generic fallback.
- Create: `lib/features/pdf_import/domain/pdf_duplicate_matcher.dart` — pure-Dart 1-to-1 same-day duplicate matcher.
- Create: `lib/features/pdf_import/presentation/pdf_import_controller.dart` — Riverpod notifier managing parsed state, reactive balance check, duplicate check, bulk selection, and batch save (`source: 'pdf'`).
- Create: `lib/features/pdf_import/presentation/pdf_import_flow.dart` — pick -> extract -> password retry dialog -> image-only guard -> cleanup -> push review screen.
- Create: `lib/features/pdf_import/presentation/pdf_import_review_screen.dart` — bulk review UI with statement summary banner, balance status pill, wallet picker, select-all/clear/skip-duplicates bar, scrollable row list, row editing (`ScanRowEditSheet`), and sticky save button.
- Modify: `lib/app/providers.dart` — add `PdfImportLauncher` typedef and `pdfImportLauncherProvider`.
- Modify: `lib/main.dart` — override `pdfImportLauncherProvider` with `PdfImportFlow.start`.
- Modify: `lib/features/transactions/presentation/widgets/add_action_sheet.dart` — add **Import PDF mutasi** tile alongside existing tiles.
- Test: `test/features/pdf_import/bni_pdf_parser_test.dart`
- Test: `test/features/pdf_import/pdf_duplicate_matcher_test.dart`
- Test: `test/features/pdf_import/pdf_import_review_screen_test.dart`

---

### Task 1: Native Android PDF Picker & `pdfbox-android` Text Extractor + Dart Service Wrapper

**Files:**
- Modify: `android/app/build.gradle.kts`
- Create: `android/app/src/main/kotlin/id/klippy/app/PdfStatementPlugin.kt`
- Modify: `android/app/src/main/kotlin/id/klippy/app/MainActivity.kt`
- Create: `lib/features/pdf_import/data/pdf_statement_service.dart`

**Interfaces:**
- Produces (Kotlin MethodChannel `id.klippy.app/pdf_statement`):
  - `pickPdf` -> `Map<String, String>?` `{ "path": String, "name": String }` or `null` if cancelled.
  - `extractPdfText({ "path": String, "password": String? })` -> `Map<String, Any>` `{ "pageCount": Int, "lines": List<Map<String, Any>>, "rawText": String }` where each line map has `{ "pageIndex": Int, "text": String, "left": Double, "top": Double, "right": Double, "bottom": Double }`. Errors: `PASSWORD_REQUIRED`, `INVALID_PASSWORD`, `PDF_READ_ERROR`.
  - `deleteTempPdf({ "path": String })` -> `Boolean`.
- Produces (Dart `lib/features/pdf_import/data/pdf_statement_service.dart`):
  - `class PdfPickedFile { final String path; final String name; }`
  - `class PdfPageLine { final int pageIndex; final String text; final double left; final double top; final double right; final double bottom; double get width; double get height; double get centerX; double get centerY; }`
  - `class PdfExtractResult { final int pageCount; final List<PdfPageLine> lines; final String rawText; bool get hasText; }`
  - `class PdfPasswordRequiredException implements Exception`
  - `class PdfInvalidPasswordException implements Exception`
  - `class PdfReadException implements Exception { final String message; }`
  - `class PdfStatementService { Future<PdfPickedFile?> pickPdf(); Future<PdfExtractResult> extractPdfText(String path, {String? password}); Future<void> deleteTempPdf(String path); }`

- [ ] **Step 1: Add `pdfbox-android` dependency in `android/app/build.gradle.kts`**

Add a `dependencies` block at the bottom of `android/app/build.gradle.kts` (leaving all existing lines intact):
```kotlin
dependencies {
    implementation("com.tom_roush:pdfbox-android:2.0.27.0")
}
```

- [ ] **Step 2: Create `android/app/src/main/kotlin/id/klippy/app/PdfStatementPlugin.kt`**

Implement `PdfStatementPlugin(private val activity: Activity)` implementing `MethodChannel.MethodCallHandler`:
- Channel constant: `const val CHANNEL = "id.klippy.app/pdf_statement"`.
- Cache subfolder: `File(activity.cacheDir, "pdf_import")`.
- `pickPdf`: reject concurrent pending pick with `result.error("PICK_IN_PROGRESS", ..., null)`. Launch `Intent(Intent.ACTION_OPEN_DOCUMENT)` with `addCategory(Intent.CATEGORY_OPENABLE)` and `type = "application/pdf"`. In `onActivityResult`, resolve display name via `OpenableColumns.DISPLAY_NAME` (fallback `"mutasi.pdf"`), copy `contentResolver.openInputStream(uri)` into a UUID-named `.pdf` file in `pdf_import/`, return `{ "path", "name" }` (or `null` if cancelled).
- `extractPdfText`: execute on a single-thread `ExecutorService`. Lazily call `PDFBoxResourceLoader.init(activity.applicationContext)` once inside a `@Volatile` guard. Load via `PDDocument.load(file)` when password is null/empty or `PDDocument.load(file, password)` otherwise. Catch `InvalidPasswordException` and reply on main thread with `PASSWORD_REQUIRED` (if password was null/empty) or `INVALID_PASSWORD` (if password was non-empty). Catch other exceptions and reply with `PDF_READ_ERROR`. Extract per-page lines using a custom `PDFTextStripper` (`sortByPosition = true`) overriding `writeString(text, textPositions)` to emit line/segment bounds using `xDirAdj`, `yDirAdj - heightDir`, `xDirAdj + widthDirAdj`, `yDirAdj`, splitting segments when horizontal gap exceeds a word-column threshold (~`1.8 * avgCharWidth` or `12f` points) so table columns (`Tanggal`, `Rincian`, `Nominal`, `Saldo`) come back with crisp, separate bounding boxes! Close `PDDocument` in `finally`.
- `deleteTempPdf`: verify canonical path starts with `cacheSubdir.canonicalPath + File.separator` before calling `delete()`.
- Add `dispose()` to shut down the executor cleanly.

- [ ] **Step 3: Wire `PdfStatementPlugin` in `android/app/src/main/kotlin/id/klippy/app/MainActivity.kt`**

Register `PdfStatementPlugin(this)` on `MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PdfStatementPlugin.CHANNEL)`, forward `onActivityResult(requestCode, resultCode, data)`, and call `dispose()` in `onDestroy()`.

- [ ] **Step 4: Create `lib/features/pdf_import/data/pdf_statement_service.dart`**

Implement `PdfPickedFile`, `PdfPageLine`, `PdfExtractResult`, typed exceptions (`PdfPasswordRequiredException`, `PdfInvalidPasswordException`, `PdfReadException`), and `PdfStatementService` using `const MethodChannel('id.klippy.app/pdf_statement')`.

- [ ] **Step 5: Verify Dart analysis passes**

Run: `flutter analyze lib/features/pdf_import/data/pdf_statement_service.dart`
Expected: No issues found!

- [ ] **Step 6: Commit**

```bash
git add android/app/build.gradle.kts android/app/src/main/kotlin/id/klippy/app/PdfStatementPlugin.kt android/app/src/main/kotlin/id/klippy/app/MainActivity.kt lib/features/pdf_import/data/pdf_statement_service.dart
git commit -m "feat(pdf-import): add Android pdfbox extractor and Dart service"
```
*(Wait: check `git diff android/app/build.gradle.kts` first so unrelated pre-existing edits stay unstaged or ask before committing if mixed!)*

---

### Task 2: Pure-Dart BNI / wondr PDF Statement Parser + Balance Verifier

**Files:**
- Create: `lib/features/pdf_import/domain/bni_pdf_parser.dart`
- Test: `test/features/pdf_import/bni_pdf_parser_test.dart`

**Interfaces:**
- Consumes: `PdfExtractResult`, `PdfPageLine` (from `pdf_statement_service.dart`), `ParsedTransaction`, `ConfidenceLevel`, `CategoryKeywordRule` (from `lib/features/scan/domain/ocr_models.dart`).
- Produces:
  - `enum StatementFormat { bni, generic }`
  - `class StatementSummary { final String? periodLabel; final String? accountLabel; final int? openingBalance; final int? totalIncome; final int? totalExpense; final int? closingBalance; final bool? balanceMatchesRows; final int? computedNetDelta; final Set<String> mismatchedRowIds; StatementSummary copyWith(...); }`
  - `class PdfParseResult { final StatementFormat format; final StatementSummary summary; final List<ParsedTransaction> items; final String rawText; final int pageCount; }`
  - `class BniPdfParser`:
    - `static PdfParseResult parse(PdfExtractResult extract, { List<CategoryKeywordRule> keywordRules = const [], DateTime? referenceDate })`
    - `static StatementSummary verifyBalances(StatementSummary summary, List<ParsedTransaction> pdfRows, { Map<String, int> rowBalances = const {} })` — reusable by `PdfImportController` when a user edits a PDF-originated row's amount/type!
    - Also expose `final Map<String, int> rowBalances;` on `PdfParseResult` so Task 4 can re-run `verifyBalances` with row-level running balances intact.

- [ ] **Step 1: Write failing unit tests in `test/features/pdf_import/bni_pdf_parser_test.dart`**

Include tests verifying:
1. `parses BNI multi-page statement reproducing uploaded screenshot layout`:
   - Page 1: header (`BNI`, `Laporan Mutasi Rekening`, `Periode: 1 - 30 November 2026`, `TAPLUS MUDA - 2117559713`), summary banner (`Saldo Awal 2,388,681`, `Total Pemasukan +10,248,142`, `Total Pengeluaran -9,077,535`, `Saldo Akhir 3,559,288`), table headers (`Tanggal & Waktu`, `Rincian Transaksi`, `Nominal (IDR)`, `Saldo (IDR)`), `Saldo Awal` row skipped, 11 exact rows from the screenshot including:
     - `01 Nov 2026` / `09:27:33 WIB` | `Pembayaran Qris` / `WARTEG PUTRA GADING BAHAR - TANGSEL` | `-28,000` | `2,360,681`
     - `01 Nov 2026` / `11:08:36 WIB` | `Transfer` / `BNI - DIN AMALIA SHALIHA` | `+15,000` | `2,211,181`
     - `01 Nov 2026` / `18:49:26 WIB` | `Transfer` / `BNI - DIN AMALIA SHALIHA` | `-15,000` | `2,183,181`
     - `02 Nov 2026` / `18:21:50 WIB` | `Lainnya` / `KARTU 4616994837861923 0760 JL. PUSPITEK SERPTAN G` | `+1,000,000` | `3,152,181`
     - `02 Nov 2026` / `18:54:16 WIB` | `Pembayaran Qris` / `NASI GORENG BABEH, SERPON - TANGSEL` | `-20,000` | `3,132,181`
   - Page 1 footer (`PT Bank Negara Indonesia (Persero) Tbk...`, `1 dari 12`) skipped.
   - Page 2 **without repeated column headers** (Review Focus #1) carrying forward page 1 column x-boundaries parses row on `03 Nov 2026` cleanly.
   - Asserts exact `occurredAt` (`DateTime(2026, 11, 1, 9, 27, 33)` etc.), `title` = merchant detail, `note` = `'Pembayaran Qris'` / `'Transfer'` / `'Lainnya'`, positive integer `amount`, correct `type`, keyword rule match (`warteg` -> `Makanan`), `summary.periodLabel`, `summary.accountLabel`, `summary.openingBalance == 2388681`, `summary.mismatchedRowIds.isEmpty`.
2. `flags mismatched running balance row and sets confidence low`:
   - When row 2's extracted `Saldo (IDR)` disagrees with `prevBalance + delta`, asserts `mismatchedRowIds` contains row 2's id, `summary.balanceMatchesRows == false`, and row 2 has `ConfidenceLevel.low`.
3. `supports Indonesian and English month abbreviations`:
   - `Agu`, `Agt`, `Aug`, `Mei`, `May`, `Okt`, `Oct`, `Des`, `Dec`.
4. `recomputes summary match to true after fixing row amount via verifyBalances`.
5. `falls back to generic parser for non-BNI layout with dates and signed amounts`.
6. `returns empty items for blank / image-only PDF text`.

- [ ] **Step 2: Run tests to verify failure**

Run: `flutter test test/features/pdf_import/bni_pdf_parser_test.dart`
Expected: FAIL (`bni_pdf_parser.dart` not found).

- [ ] **Step 3: Implement `lib/features/pdf_import/domain/bni_pdf_parser.dart`**

Key implementation details:
- Group lines per `pageIndex` by vertical row clustering (`centerY` tolerance based on median line height).
- Detect BNI layout via markers (`laporan mutasi rekening`, `bni`, `taplus`, `tanggal & waktu`, `rincian transaksi`, `nominal (idr)`, `saldo (idr)`).
- Extract summary banner values (`Periode:`, `TAPLUS ...`, `Saldo Awal`, `Total Pemasukan`, `Total Pengeluaran`, `Saldo Akhir`).
- Derive dynamic column x-boundaries from header row (`Tanggal & Waktu`, `Rincian Transaksi`, `Nominal (IDR)`, `Saldo (IDR)`) and **carry those boundaries across subsequent pages** if a page omits the header row.
- Recognize row starts by date pattern (`DD Mon YYYY`), accumulate continuation lines until the next row start / footer / page break:
  - Date column -> parse date + time (`HH:MM:SS` / `HH:MM`, ignore `WIB`/`WITA`/`WIT`).
  - Details column -> first line = `note` (type line like `Pembayaran Qris`, `Transfer`, `Lainnya`), subsequent line(s) = `title` (if no second line, promote first line to `title` and leave `note` empty).
  - Nominal column -> signed integer rupiah (`+` -> `income`, `-`/`−`/`–` -> `expense`). Handle both comma-thousands (`1,000,000`) and dot-thousands (`1.000.000`) plus optional `.00`/`,00` decimals cleanly with integer parsing only.
  - Saldo column -> positive integer rupiah stored in `rowBalances[tx.id]`.
- Skip `Saldo Awal` table row, repeated column headers, footer disclaimer (`PT Bank Negara Indonesia`, `Otoritas Jasa Keuangan`, `Lembaga Penjamin Simpanan`), and page number lines (`^\d+\s+dari\s+\d+$`).
- Run `verifyBalances(...)`:
  - Checks row-by-row running balance (starting from `openingBalance` when present, otherwise chaining from first row's balance) across oldest-first PDF rows.
  - Checks aggregate summary balance (`openingBalance + totalIncome - totalExpense == closingBalance`) when summary values exist.
  - Sets `balanceMatchesRows = (mismatchedRowIds.isEmpty) && aggregateMatches` (or `null` when neither summary nor row balances exist).
- Generic fallback: iterate lines ordered by `(pageIndex, y, x)`, pair date + explicit signed rupiah amount (`+`/`-`, `DB`/`CR`), preserve exact parsed `occurredAt`.

- [ ] **Step 4: Run tests to verify pass**

Run: `flutter test test/features/pdf_import/bni_pdf_parser_test.dart`
Expected: PASS (all tests green).

- [ ] **Step 5: Commit**

```bash
git add lib/features/pdf_import/domain/bni_pdf_parser.dart test/features/pdf_import/bni_pdf_parser_test.dart
git commit -m "feat(pdf-import): add BNI PDF statement parser and balance verifier"
```

---

### Task 3: 1-to-1 PDF Duplicate Matcher

**Files:**
- Create: `lib/features/pdf_import/domain/pdf_duplicate_matcher.dart`
- Test: `test/features/pdf_import/pdf_duplicate_matcher_test.dart`

**Interfaces:**
- Consumes: `ParsedTransaction`, `ExistingTransactionRef` (from `lib/features/scan/domain/ocr_models.dart`).
- Produces:
  - `class PdfDuplicateMatcher { static List<ParsedTransaction> markDuplicates(List<ParsedTransaction> items, List<ExistingTransactionRef> existing, { required String targetWalletId }); }`

- [ ] **Step 1: Write failing unit tests in `test/features/pdf_import/pdf_duplicate_matcher_test.dart`**

Tests:
1. `marks exact same-day match as duplicate and unselects it`.
2. `does not match across different calendar days` (PDF row `01 Nov`, DB row `02 Nov` -> both stay selected, not duplicate).
3. `does not cross-flag same-day opposite-direction transfers` (`+15,000` vs `-15,000` on `01 Nov` with same title).
4. `enforces 1-to-1 matching for repeat purchases at same merchant` (Review Focus #4: 2 identical `WARTEG` `-13,000` rows on `01 Nov` vs 1 existing DB row -> exactly 1 marked duplicate & unselected, the one with closer/exact timestamp).
5. `handles existing transfer rows for both outbound and inbound wallet sides`.

- [ ] **Step 2: Run tests to verify failure**

Run: `flutter test test/features/pdf_import/pdf_duplicate_matcher_test.dart`
Expected: FAIL (`pdf_duplicate_matcher.dart` not found).

- [ ] **Step 3: Implement `lib/features/pdf_import/domain/pdf_duplicate_matcher.dart`**

Algorithm:
- Filter `existing` scoped to `targetWalletId` with effective direction (`transfer` outbound -> `expense`, inbound -> `income`).
- Build candidate pairs `(itemIndex, existingIndex)` where:
  - `amount` matches exactly
  - effective direction matches
  - same calendar day (`year`, `month`, `day`)
  - normalized title similarity holds (exact match, substring for shorter length >= 4, or token Jaccard >= 0.5)
- Rank candidate pairs by:
  1. exact timestamp match (when both sides have non-midnight time, `diff.inSeconds == 0`)
  2. smallest timestamp delta (`diff.inSeconds.abs()`)
  3. exact normalized title match
- Greedily assign pairs so each `itemIndex` and each `existingIndex` is used **at most once**.
- Matched items get `isDuplicate: true, duplicateOfId: ref.id, selected: false`; unmatched items get `isDuplicate: false, clearDuplicateOfId: true, selected: true`.

- [ ] **Step 4: Run tests to verify pass**

Run: `flutter test test/features/pdf_import/pdf_duplicate_matcher_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/features/pdf_import/domain/pdf_duplicate_matcher.dart test/features/pdf_import/pdf_duplicate_matcher_test.dart
git commit -m "feat(pdf-import): add 1-to-1 same-day duplicate matcher"
```

---

### Task 4: PDF Import Riverpod Controller

**Files:**
- Create: `lib/features/pdf_import/presentation/pdf_import_controller.dart`

**Interfaces:**
- Consumes: `PdfExtractResult`, `BniPdfParser`, `PdfDuplicateMatcher`, `TransactionRepository`, `CategoryRepository`, `PreferencesStore`, `dataVersionProvider`, `TransactionDraft`, `ParsedTransaction`.
- Produces:
  - `class PdfImportState` (`fileName`, `pageCount`, `format`, `summary`, `rawText`, `selectedWalletId`, `items`, `pdfItemIds`, `rowBalances`, `isLoading`, `isSaving`, `error`, getters `selectedCount`, `duplicateCount`, `canSave`).
  - `class PdfImportSaveResult` (`success`, `savedCount`, `errorMessage`, `invalidTransferItemId`).
  - `final pdfStatementServiceProvider = Provider<PdfStatementService>(...)`.
  - `final pdfImportControllerProvider = NotifierProvider<PdfImportController, PdfImportState>(...)`.
  - Methods: `reset()`, `loadFromExtractResult(PdfExtractResult result, { required String fileName, DateTime? referenceDate })`, `selectTargetWallet(String walletId)`, `toggleItem(String id)`, `selectAll()`, `deselectAll()`, `deselectDuplicates()`, `updateItem(ParsedTransaction updated)`, `addManualDraft(TransactionDraft draft, { String? categoryName })`, `saveSelected()`.

- [ ] **Step 1: Implement `lib/features/pdf_import/presentation/pdf_import_controller.dart`**

Key details:
- Track `pdfItemIds` (Set<String> of IDs parsed from the PDF) and `rowBalances` (`Map<String, int>`).
- In `updateItem(updated)`: replace row in `items`, then recompute `summary = BniPdfParser.verifyBalances(state.summary, pdfRowsOnly, rowBalances: state.rowBalances)` so edits to PDF rows immediately update balance verification while ignoring `selected` state and manually added drafts (Review Focus #3).
- In `addManualDraft`: append item with `selected: true` WITHOUT adding its ID to `pdfItemIds`, so it never breaks the PDF balance check.
- In `saveSelected()`: validate `selectedWalletId`, `selectedCount > 0`, and valid transfer destinations; insert with **`source: 'pdf'`** and a fresh `importBatchId` UUID; persist `AppPreferenceKeys.lastWalletId`; increment `dataVersionProvider`.

- [ ] **Step 2: Verify analysis passes**

Run: `flutter analyze lib/features/pdf_import/presentation/pdf_import_controller.dart`
Expected: No issues found!

- [ ] **Step 3: Commit**

```bash
git add lib/features/pdf_import/presentation/pdf_import_controller.dart
git commit -m "feat(pdf-import): add Riverpod controller with bulk controls"
```

---

### Task 5: PDF Import Flow, Password Dialog & Bulk Review Screen + Tests

**Files:**
- Create: `lib/features/pdf_import/presentation/pdf_import_flow.dart`
- Create: `lib/features/pdf_import/presentation/pdf_import_review_screen.dart`
- Test: `test/features/pdf_import/pdf_import_review_screen_test.dart`

**Interfaces:**
- Consumes: `pdfStatementServiceProvider`, `pdfImportControllerProvider`, `activeWalletsProvider`, `categoriesProvider`, `RawOcrSheet.show`, `ScanRowEditSheet.show`, `ManualEntrySheet.show`, `WalletFormSheet`, `AmountText`, `CategoryIcon`, `EmptyState`, `DateFormatter`.
- Produces:
  - `class PdfImportFlow { static Future<void> start(BuildContext context, { PdfStatementService? service }); static Future<({String fileName, PdfExtractResult result})?> pickAndExtract(BuildContext context, { PdfStatementService? service }); }`
  - `class PdfImportReviewScreen extends ConsumerStatefulWidget` taking `{ required String fileName, required PdfExtractResult extractResult, DateTime? referenceDate, Future<({String fileName, PdfExtractResult result})?> Function(BuildContext)? onPickAnotherPdf }`.

- [ ] **Step 1: Write `lib/features/pdf_import/presentation/pdf_import_flow.dart`**

Implement:
- `pickAndExtract(context, service:)`:
  1. Call `svc.pickPdf()`. Return `null` if cancelled.
  2. Inside `try / finally`, call `svc.extractPdfText(picked.path)`.
  3. On `PdfPasswordRequiredException` or `PdfInvalidPasswordException`, loop showing `_PdfPasswordDialog` (file name, masked input with visibility toggle, inline error text on wrong password, privacy note `"Diproses lokal di perangkat — password tidak pernah disimpan."`, gentle hint `"Biasanya tanggal lahir (DDMMYYYY) atau sesuai email bank."`). Keep cached temp file alive during retries; delete immediately on cancel (Review Focus #2).
  4. If `!result.hasText`, show snackbar `"PDF ini tidak berisi teks (kemungkinan hasil scan gambar). Gunakan fitur Scan mutasi screenshot."` and return `null` (Review Focus #5).
  5. Always call `svc.deleteTempPdf(picked.path)` in `finally` before returning `(fileName: picked.name, result: result)`.
- `start(context, service:)`: calls `pickAndExtract`, then pushes `PdfImportReviewScreen`.
- Guard `context.mounted` cleanly across async gaps and show loading overlay/indicator while extracting multi-page PDF text.

- [ ] **Step 2: Write `lib/features/pdf_import/presentation/pdf_import_review_screen.dart`**

Design consistent with Klippy's Graphite theme:
- AppBar: title `"Review PDF mutasi"`, subtitle with file name + page count, action icon to view raw text (`RawOcrSheet.show(context, rawText: state.rawText)`), action icon to pick another PDF.
- `ListView.builder` (or `CustomScrollView` with `SliverList`) so 100–500 rows scroll smoothly without building all widgets upfront.
- Statement Summary Card (when `summary` has totals/period): displays `Periode`, `Saldo Awal`, `Pemasukan`, `Pengeluaran`, `Saldo Akhir`, and status pill:
  - `balanceMatchesRows == true`: green `"Saldo cocok"`
  - `balanceMatchesRows == false`: amber/red `"Periksa baris — ada selisih saldo"` (showing count of `mismatchedRowIds` if any)
- Target wallet selector chips (plus `+ Dompet baru` chip opening `WalletFormSheet`).
- Bulk action bar: `"X dipilih"` + duplicate count pill + quick buttons: `Pilih semua`, `Kosongkan`, `Lewati duplikat` (shown when `duplicateCount > 0`).
- Transaction row card: checkbox, `CategoryIcon`, `title` (merchant detail), `note` badge (`Pembayaran Qris`, `Transfer`, etc.), formatted date & time (`dd MMM yyyy · HH:mm`), duplicate badge (`Duplikat`), balance mismatch badge (`Cek saldo`) when in `summary.mismatchedRowIds`, category pill, and `AmountText`. Tapping row opens `ScanRowEditSheet.show(context, item: item, sourceWalletId: state.selectedWalletId)`.
- Sticky bottom CTA: `"Simpan X transaksi"` (disabled when no wallet chosen or `selectedCount == 0`) plus subtle hint `"Pilih dompet tujuan dulu untuk menyimpan"` when wallet is unselected.

- [ ] **Step 3: Write widget & SQLite integration test in `test/features/pdf_import/pdf_import_review_screen_test.dart`**

Using `sqflite_common_ffi` in-memory DB (matching existing test style in `test/features/scan/scan_review_screen_test.dart`):
1. `renders BNI summary card, wallet selection runs 1-to-1 duplicate check and leaves duplicate unselected`.
2. `bulk actions select all, clear all, and skip duplicates work`.
3. `editing a mismatched row updates balance verification status without affecting unchecked duplicates` (Review Focus #3).
4. `saving persists selected rows with source pdf and exact parsed occurredAt timestamps`.

- [ ] **Step 4: Run tests and analyze**

Run: `flutter test test/features/pdf_import/pdf_import_review_screen_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/features/pdf_import/presentation/pdf_import_flow.dart lib/features/pdf_import/presentation/pdf_import_review_screen.dart test/features/pdf_import/pdf_import_review_screen_test.dart
git commit -m "feat(pdf-import): add password prompt flow and bulk review screen"
```

---

### Task 6: Wire Entry Point into App Shell & Full Verification

**Files:**
- Modify: `lib/app/providers.dart`
- Modify: `lib/main.dart`
- Modify: `lib/features/transactions/presentation/widgets/add_action_sheet.dart`

**Interfaces:**
- Consumes: `PdfImportFlow.start`.
- Produces: `typedef PdfImportLauncher = Future<void> Function(BuildContext context);` and `pdfImportLauncherProvider`.

- [ ] **Step 1: Add `pdfImportLauncherProvider` in `lib/app/providers.dart`**

Right next to `scanLauncherProvider`, add:
```dart
/// Optional callback used by the UI shell to launch the PDF statement import
/// flow without coupling core screens directly to `lib/features/pdf_import/*`.
typedef PdfImportLauncher = Future<void> Function(BuildContext context);

final pdfImportLauncherProvider = Provider<PdfImportLauncher?>((ref) => null);
```

- [ ] **Step 2: Override `pdfImportLauncherProvider` in `lib/main.dart`**

Import `features/pdf_import/presentation/pdf_import_flow.dart` and add:
```dart
pdfImportLauncherProvider.overrideWithValue(
  (context) => PdfImportFlow.start(context),
),
```

- [ ] **Step 3: Add `Import PDF mutasi` tile in `lib/features/transactions/presentation/widgets/add_action_sheet.dart`**

Keep `Scan mutasi` and `Input manual` untouched. Insert one new `_ActionTile` between them:
- Icon: `Icons.picture_as_pdf_outlined`
- Title: `'Import PDF mutasi'`
- Subtitle: `'Baca file PDF laporan mutasi (termasuk yang ber-password)'`
- Calls `pdfImportLauncher` (or shows `'Fitur import PDF sedang disiapkan'` snackbar if `null`).

- [ ] **Step 4: Run full static analysis, test suite, and Android debug build**

Run:
```powershell
flutter analyze
flutter test
flutter build apk --debug
```
Expected: `flutter analyze` zero issues, all tests (including existing `scan` tests) PASS, `flutter build apk --debug` succeeds cleanly compiling `PdfStatementPlugin.kt` and `pdfbox-android`.

- [ ] **Step 5: Verify screenshot flow untouched & commit**

Run: `git status -sb; git diff --stat lib/features/scan/`
Expected: zero changes inside `lib/features/scan/`.
Commit Task 6 files:
```bash
git add lib/app/providers.dart lib/main.dart lib/features/transactions/presentation/widgets/add_action_sheet.dart
git commit -m "feat(pdf-import): wire Import PDF mutasi entry point"
```
