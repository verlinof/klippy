import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/klippy_app.dart';
import 'app/providers.dart';
import 'core/database/app_database.dart';
import 'features/pdf_import/presentation/pdf_import_flow.dart';
import 'features/scan/presentation/scan_flow.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await AppDatabase.open();

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        scanLauncherProvider.overrideWithValue(
          (context, {initialSource}) =>
              ScanFlow.start(context, initialSource: initialSource),
        ),
        pdfImportLauncherProvider.overrideWithValue(
          (context) => PdfImportFlow.start(context),
        ),
      ],
      child: const KlippyApp(),
    ),
  );
}
