import 'package:apk_doc/pages/modules_page.dart';
import 'package:apk_doc/services/export_service.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ApkDoc());
}

class ApkDoc extends StatelessWidget {
  final StorageService? storageService;
  final ExportService? exportService;

  const ApkDoc({
    super.key,
    this.storageService,
    this.exportService,
  });

  @override
  Widget build(BuildContext context) {
    final StorageService storage = storageService ?? StorageService();
    final ExportService exporter =
        exportService ?? ExportService(storageService: storage);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ApkDoc - Gestor Documental',
      theme: AppTheme.buildTheme(),
      home: ModulesPage(
        storageService: storage,
        exportService: exporter,
      ),
    );
  }
}
