# PDF Statement Import Design (BNI / e-Statement)

Date: 2026-12-30
Status: Draft (awaiting user approval)

## Intent & Why

Users can export multi-page digital **Laporan Mutasi Rekening** PDFs from mobile banking (starting with **BNI / wondr**). Unlike screenshots, PDF statements contain exact digital text across 10+ pages (`Tanggal & Waktu`, `Rincian Transaksi`, `Nominal (IDR)`, `Saldo (IDR)`, and summary totals). Importing them directly lets users bulk-record an entire month accurately and fast without taking dozens of screenshots or dealing with OCR mistakes.

Real bank PDF statements are typically **password-protected**. Users should be able to unlock them **offline directly inside Klippy** without installing another app or uploading sensitive banking PDFs to external web tools.

## Goals, Non-Goals & Anti-Goals

### Goals
- Add a new **Import PDF mutasi** entry point in the `+` quick action sheet (`AddActionSheet`).
- Keep the existing **screenshot OCR flow completely untouched** and separate in its own feature directory and Android file.
- Support opening **password-protected PDFs offline on-device** using `com.tom_roush:pdfbox-android` behind a dedicated Kotlin MethodChannel (`id.klippy.app/pdf_statement`), with a clean password prompt and retry flow.
- Parse **BNI / wondr Laporan Mutasi Rekening** multi-page PDF tables accurately:
  - Actual transaction **date and time** (`occurredAt`, preserving `WIB`/`WITA`/`WIT` local wall time)
  - Meaningful **title** (merchant/counterparty detail line) and **note** (category line such as `Pembayaran Qris`, `Transfer`, `Lainnya`)
  - Exact integer whole-rupiah `amount` (`> 0`) and `type` (`income` for `+`, `expense` for `-`)
  - Statement metadata & summary (`Periode`, `Saldo Awal`, `Total Pemasukan`, `Total Pengeluaran`, `Saldo Akhir`, account label)
  - Running-balance consistency check against extracted rows
- Provide a generic fallback parser for multi-page PDF statements that have dates and signed amounts if the PDF does not match the exact BNI header/column structure.
- Reuse Klippy's existing shared domain/data infrastructure:
  - `ParsedTransaction`, `ConfidenceLevel`, `CategoryKeywordRule` (from `ocr_models.dart`)
  - `CategoryRepository.getKeywordRules()`
  - `TransactionRepository.getExistingRefsRaw()` and `TransactionRepository.insertBatch()` (saving with `source: 'pdf'`)
  - `PreferencesStore` (`lastWalletId`) and `dataVersionProvider`
  - Existing Graphite theme, `AmountText`, `CategoryIcon`, `EmptyState`, `ManualEntrySheet` (draft mode), `WalletFormSheet`, `ScanRowEditSheet`, and `RawOcrSheet`
- Use a dedicated 1-to-1 duplicate matcher inside `lib/features/pdf_import/` (`pdf_duplicate_matcher.dart`) so multi-page monthly statements with repeat merchants don't over-flag legitimate purchases against a single existing DB transaction (leaving `lib/features/scan/domain/duplicate_detector.dart` untouched).
- Clean up any temporary cached copy of the picked PDF when the flow completes or is cancelled, and never persist or log the PDF password.

### Non-Goals
- Modifying the existing screenshot OCR flow (`lib/features/scan/*` except importing shared types/helpers read-only).
- Supporting scanned image-only PDFs (PDFs with no embedded text layer); show a clear Indonesian message guiding the user to use **Scan mutasi** screenshot instead.
- Auto-importing without review (users must always select the target wallet and review before saving).
- Adding new Dart pub dependencies (document picking uses Android's built-in `ACTION_OPEN_DOCUMENT` via the same MethodChannel).
- Supporting iOS/web PDF extraction in this change (Klippy currently targets Android).
- Saving bank PDF passwords for future reuse.

### Anti-Goals
- Never break, refactor, or alter behavior of `ScanFlow`, `ScanController`, `ScanReviewScreen`, `MlkitOcrService`, or `MutationParser`.
- Never send PDF bytes, extracted text, or passwords off-device.
- Never silently drop transactions without telling the user, or save rows with wrong dates (e.g. defaulting to today's date when the PDF has explicit dates).
- Never leave decrypted or copied bank statement PDFs sitting indefinitely in app cache.

## Constraints
- Android-only native plugin (`minSdk = 21`, `compileSdk = flutter.compileSdkVersion`, JDK 17).
- Must work cleanly with R8/ProGuard release builds (add any needed `-dontwarn` rules for `pdfbox-android` in `android/app/proguard-rules.pro` only if release build flags them).
- Must preserve Klippy's strict integer rupiah accounting (`CHECK(amount > 0)`, no floating-point currency math).
- All user-facing text in Indonesian matching the rest of Klippy.
- File separation: all new Dart code lives under `lib/features/pdf_import/`, and all new Android code lives in `android/app/src/main/kotlin/id/klippy/app/PdfStatementPlugin.kt`.

## Approaches Considered

1. **Native Android `pdfbox-android` via MethodChannel (Chosen)**
   - Open-source (Apache 2.0), zero license key registration, 100% offline.
   - `PDDocument.load(file, password)` handles encrypted PDFs directly in memory.
   - Custom `PDFTextStripper` captures `(x, y, width, height)` coordinates per text element across all pages, ideal for structured table column parsing.
   - Uses Android `ACTION_OPEN_DOCUMENT` for picking PDFs without adding any Flutter pub dependency or storage permissions.
   - *Trade-off*: small amount of Kotlin code in `android/`, Android-only.

2. **`syncfusion_flutter_pdf` (pure Dart)**
   - Pure Dart API supporting passwords and `extractTextLines()` coordinates.
   - *Trade-off*: commercial package requiring Syncfusion Community License registration in `main()` and carrying commercial usage limits.

3. **Ask user to unlock PDF externally**
   - Require user to strip password in another app or online converter before importing.
   - *Trade-off*: poor UX and serious privacy/security risk for sensitive bank statements.

**Decision:** User chose **Approach 1 (`pdfbox-android`)** with strict separation from the existing screenshot flow.

## Architecture & File Layout

### Existing files with minimal additive wiring only
- `android/app/build.gradle.kts` — add dependency `implementation("com.tom_roush:pdfbox-android:2.0.27.0")`.
- `android/app/src/main/kotlin/id/klippy/app/MainActivity.kt` — register `PdfStatementPlugin` in `configureFlutterEngine` and forward `onActivityResult`.
- `lib/app/providers.dart` — add `PdfImportLauncher` typedef and `pdfImportLauncherProvider` (mirrors `scanLauncherProvider`).
- `lib/main.dart` — override `pdfImportLauncherProvider` with `PdfImportFlow.start`.
- `lib/features/transactions/presentation/widgets/add_action_sheet.dart` — add **Import PDF mutasi** tile alongside existing **Scan mutasi** and **Input manual** tiles.

### New Android file
- `android/app/src/main/kotlin/id/klippy/app/PdfStatementPlugin.kt`
  - Channel name: `id.klippy.app/pdf_statement`
  - Initializes `PDFBoxResourceLoader.init(context)` lazily on first extraction call (off UI thread).
  - Methods:
    - `pickPdf`: launches `Intent(Intent.ACTION_OPEN_DOCUMENT)` with `type = "application/pdf"` and `CATEGORY_OPENABLE`. Copies selected content stream to a unique temp file inside `context.cacheDir/pdf_import/`, returning `{ "path": String, "name": String }` (or `null` if cancelled).
    - `extractPdfText`: accepts `{ "path": String, "password": String? }`. Runs on background executor (`Executors.newSingleThreadExecutor()`).
      - Loads `PDDocument.load(file, password)` (or without password if null/empty).
      - On `InvalidPasswordException`: returns `PlatformException` with code `PASSWORD_REQUIRED` (if no password was supplied) or `INVALID_PASSWORD` (if a password was supplied).
      - On file/parse error: returns `PDF_READ_ERROR`.
      - Extracts text lines per page using a `PDFTextStripper` subclass that groups `TextPosition` runs into line segments (`pageIndex`, `text`, `left`, `top`, `right`, `bottom`) using top-left coordinates (`yDirAdj`, `xDirAdj`, `widthDirAdj`, `heightDir`).
      - Returns `{ "pageCount": Int, "lines": List<Map<String, Any>>, "rawText": String }`.
      - Always closes `PDDocument` in `finally`.
    - `deleteTempPdf`: accepts `{ "path": String }`; deletes the file only if its canonical path resides inside `context.cacheDir/pdf_import/`.
  - Note: Keep `PdfStatementPlugin` rejecting concurrent `pickPdf` requests safely if one is already pending.

### New Flutter module (`lib/features/pdf_import/`)
- `data/pdf_statement_service.dart`
  - Typed models: `PdfPickedFile`, `PdfPageLine`, `PdfExtractResult`.
  - Typed exceptions: `PdfPasswordRequiredException`, `PdfInvalidPasswordException`, `PdfReadException`.
  - Methods: `pickPdf()`, `extractPdfText(path, {password})`, `deleteTempPdf(path)`.
- `domain/bni_pdf_parser.dart`
  - Pure Dart (fully unit-testable without Android).
  - Models:
    - `StatementSummary` (`periodLabel`, `accountLabel`, `openingBalance`, `totalIncome`, `totalExpense`, `closingBalance`, `balanceMatchesRows`, `computedNetDelta`, `mismatchedRowIds`)
    - `PdfParseResult` (`format`, `summary`, `items`, `rawText`, `pageCount`)
  - **BNI / wondr layout facts (verified from uploaded sample `Laporan Mutasi Rekening`, 1 of 12 pages)**:
    - Title & meta: `Laporan Mutasi Rekening`, `Periode: 1 - 30 November 2026`, account label `TAPLUS MUDA - 2117559713`.
    - Summary banner: `Saldo Awal` (`2,388,681`), `Total Pemasukan` (`+10,248,142`), `Total Pengeluaran` (`-9,077,535`), `Saldo Akhir` (`3,559,288`).
    - Column headers: `Tanggal & Waktu`, `Rincian Transaksi`, `Nominal (IDR)`, `Saldo (IDR)`.
    - First table row is `Saldo Awal` with balance value only (skip as a transaction).
    - Row ordering is **oldest-first** (`01 Nov 2026 09:27:33 WIB` ... `02 Nov 2026 18:54:16 WIB`).
    - Date/time spans 2 lines (`DD Mon YYYY` over `HH:MM:SS WIB`).
    - `Rincian Transaksi` spans 2+ lines: line 1 (bold) = type (`Pembayaran Qris`, `Transfer`, `Lainnya`), line 2+ (grey) = merchant/detail (`WARTEG PUTRA GADING BAHAR - TANGSEL`, `BNI - DIN AMALIA SHALIHA`, `KARTU 4616994837861923 0760 JL. PUSPITEK SERPTAN G`).
    - Number format uses comma thousands separators with no decimals (`2,388,681`, `-28,000`, `+24,000`, `+1,000,000`); parser also tolerates dot thousands separators and optional `.00`/`,00` decimals defensively.
    - Footer disclaimer (`PT Bank Negara Indonesia (Persero) Tbk. berizin dan diawasi oleh Otoritas Jasa Keuangan (OJK)...`) and page number (`1 dari 12`) appear at bottom of each page and are skipped.
  - **BNI / wondr parsing rules**:
    - Detects BNI statement via header/content markers (`BNI`, `Laporan Mutasi Rekening`, `TAPLUS`, `Tanggal & Waktu`, `Rincian Transaksi`, `Nominal (IDR)`, `Saldo (IDR)`).
    - Uses `(x, y)` coordinates per page to assign elements to the 4 columns (Date/Time, Details, Nominal, Running Balance), deriving column boundaries dynamically from header labels so slight margin shifts on subsequent pages still parse cleanly.
    - Parses Indonesian & English month abbreviations (`Jan`, `Feb`, `Mar`, `Apr`, `Mei`/`May`, `Jun`, `Jul`, `Agu`/`Agt`/`Aug`, `Sep`, `Okt`/`Oct`, `Nov`, `Des`/`Dec`) and time (`HH:MM:SS` / `HH:MM`, stripping `WIB`/`WITA`/`WIT`).
    - Builds each `ParsedTransaction`:
      - `title`: detail/merchant line(s) joined cleanly; falls back to the type line if detail is empty.
      - `note`: transaction type line (e.g., `Pembayaran Qris`, `Transfer`, `Lainnya`) when detail line is used as title.
      - `amount`: positive integer rupiah.
      - `type`: `'income'` for `+`, `'expense'` for `-`.
      - `occurredAt`: parsed local `DateTime(year, month, day, hour, minute, second)`.
      - `confidence`: `ConfidenceLevel.high` when date, signed amount, and running balance check succeed; `ConfidenceLevel.low` if row-level running balance disagrees with previous balance + signed delta; `ConfidenceLevel.medium` otherwise.
      - `categoryId` / `categoryName`: matched via `keywordRules` against `"$title $note"`.
    - **Balance verification (decision — marked as our call)**:
      - Runs **both** aggregate summary check (`openingBalance + sum(income) - sum(expense) == closingBalance`) and **row-by-row running balance check** (when `Saldo (IDR)` is extracted on consecutive oldest-first rows).
      - Recomputes against **all rows parsed from the PDF** (reflecting user edits to amount/type, while ignoring checkbox selection state and manually added drafts) so unchecking duplicates never triggers a false mismatch warning, while fixing a misparsed row clears the warning.
  - **Generic fallback**:
    - When PDF isn't BNI format, extracts lines per page ordered by `(pageIndex, y, x)` and parses rows containing a date + explicit signed rupiah amount (`+`/`-`, `DB`/`CR`), keeping `occurredAt` accurate when a date is parsed.
- `domain/pdf_duplicate_matcher.dart` **(decision — marked as our call)**
  - Pure Dart 1-to-1 duplicate matcher tailored for multi-page monthly statements (keeps `lib/features/scan/domain/duplicate_detector.dart` untouched):
    - Matches on exact `amount`, effective direction (`income` / `expense`, handling both sides of existing `transfer` rows for the chosen wallet), and normalized title similarity (exact match, substring for length >= 4, or token Jaccard >= 0.5).
    - Requires **same calendar day** when comparing PDF rows with exact dates (or exact timestamp priority within the same day when both sides carry non-midnight times), instead of loose `±1 day`.
    - Enforces **1-to-1 matching**: each existing DB transaction can flag at most **one** imported PDF row, prioritizing exact timestamp matches first, then exact title matches — preventing one saved `WARTEG` transaction from auto-unchecking multiple legitimate purchases at the same merchant.
- `presentation/pdf_import_flow.dart`
  - Static `start(BuildContext context)` entry point:
    1. Calls `service.pickPdf()`. If null (cancelled), return.
    2. Attempts `extractPdfText(file.path)` without password.
    3. If `PdfPasswordRequiredException` or `PdfInvalidPasswordException`, opens `_PdfPasswordDialog`:
       - Shows file name, masked password field with show/hide toggle, inline error message on wrong password, subtle privacy reassurance ("Diproses lokal di perangkat — password tidak disimpan"), and optional gentle hint for bank PDFs (e.g., tanggal lahir `DDMMYYYY` atau kode dari email bank).
       - Allows retry until success or cancel.
    4. If extracted `rawText` is blank / no text lines, deletes temp file and shows a snackbar advising the user to use **Scan mutasi** screenshot for image-only PDFs.
    5. Deletes temp file immediately once text is extracted into memory (no need to keep the raw PDF around on disk!).
    6. Pushes `PdfImportReviewScreen` with the extracted `PdfExtractResult` and file name.
  - Uses `try/finally` so the temp PDF is always deleted on cancel or error too.
- `presentation/pdf_import_controller.dart`
  - `PdfImportState` & `PdfImportController` (Riverpod `NotifierProvider`):
    - Loads `PdfExtractResult`, fetches keyword rules, runs `BniPdfParser.parse(...)`.
    - `selectTargetWallet(walletId)`: sets wallet, queries `getExistingRefsRaw(walletId: walletId)`, marks duplicates via `PdfDuplicateMatcher.markDuplicates(...)` (duplicates default to unselected).
    - Keeps parsed running-balance verification reactive to edits on PDF-originated rows (ignoring `selected` state and manually added drafts).
    - Bulk helpers suited for 100+ rows across 12 pages:
      - `selectAll()` / `deselectAll()`
      - `deselectDuplicates()`
      - `toggleItem(id)`
      - `updateItem(updated)`
      - `addManualDraft(draft, {categoryName})`
    - `saveSelected()`: validates wallet selected, at least one item selected, valid transfer targets if user converted any row to `transfer`, calls `transactionRepositoryProvider.insertBatch(drafts, importBatchId: uuid)` with **`source: 'pdf'`**, updates `lastWalletId`, bumps `dataVersionProvider`.
- `presentation/pdf_import_review_screen.dart`
  - Follows Klippy's Graphite dark theme and mirrors the comfortable structure of `ScanReviewScreen` without modifying it:
    - Top bar with file name/page count + action to inspect raw extracted text (`RawOcrSheet` reused as-is if public, or simple dialog/sheet).
    - Statement summary card (when `summary` has totals/period): shows `Periode`, `Saldo Awal`, `Pemasukan`, `Pengeluaran`, `Saldo Akhir`, and a verification pill (`Saldo cocok` vs `Periksa baris — selisih Rp...`).
    - Explicit target wallet selector chip row (with option to create a new wallet via `WalletFormSheet`).
    - Bulk action bar showing selected count, duplicate count, quick **Pilih semua / Kosongkan / Lewati duplikat** actions.
    - Transaction list grouped visually or scrollable smoothly with `ListView.builder` (handles 100–500 rows efficiently), showing date & time, title, note badge, category chip, duplicate badge, checkbox, and amount.
    - Tapping a row opens the existing `ScanRowEditSheet` (read-only reuse!) to adjust title, amount, type, transfer target wallet, category, date, or note.
    - Sticky bottom save CTA: `Simpan X transaksi`.
    - Supports importing another PDF right from the screen if desired.

## Builder Details (Left to Builder)
- Exact column x-coordinate clustering thresholds in `bni_pdf_parser.dart` (derived dynamically from header label bounds or relative page width so slightly different PDF margins/zoom still parse cleanly).
- Exact visual spacing and widget decomposition inside `pdf_import_review_screen.dart` consistent with `AppColors` and `AppTypography`.
- Handling edge cases in `PDFTextStripper` such as multi-word spacing vs adjacent characters and page-rotation transforms (`xDirAdj`/`yDirAdj`).
- Exact password dialog copy and layout.
- Any ProGuard `-dontwarn` rules required by `pdfbox-android` during release shrink/build.

## Testing Strategy
- Pure-Dart unit tests:
  - `test/features/pdf_import/bni_pdf_parser_test.dart`:
    - Multi-page BNI statement sample reproducing the uploaded screenshot structure (summary banner, `Pembayaran Qris`, `Transfer`, `Lainnya`, `+`/`-` amounts, same-day opposite-direction `15,000` transfers, running balance, repeated page headers, footers, page numbers).
    - Verifies exact `occurredAt` (date + time), `title`, `note`, `amount`, `type`, keyword auto-categorization, summary totals, aggregate balance match/mismatch, and per-row running-balance mismatch flagging.
    - Indonesian and English month names (`Agu`/`Agt`/`Aug`, `Mei`/`May`, `Okt`/`Oct`, `Des`/`Dec`).
    - Generic fallback parser test for non-BNI PDF layout.
    - Empty/image-only text handling.
  - `test/features/pdf_import/pdf_duplicate_matcher_test.dart`:
    - Same-day exact match marks duplicate and leaves unselected.
    - Same-day opposite-direction transfers do not cross-flag each other.
    - Repeat purchases at the same merchant: 1 existing DB transaction flags at most 1 matching PDF row (1-to-1 matching), preferring exact timestamp match.
    - Transfer rows stored in SQLite match both outbound (`wallet_id`) and inbound (`to_wallet_id`) sides properly.
- Widget / controller tests (`test/features/pdf_import/pdf_import_review_screen_test.dart`):
  - Wallet selection triggers duplicate check & skips duplicates by default.
  - Bulk select all / deselect all / deselect duplicates actions.
  - Batch save writes transactions with `source == 'pdf'` and exact parsed `occurredAt` into SQLite.
- Android verification:
  - `flutter analyze` and `flutter test` pass.
  - `flutter build apk --debug` (and `assembleRelease` if R8 check is needed) compiles Kotlin + `pdfbox-android` cleanly.
