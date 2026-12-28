import 'dart:io';
import 'dart:typed_data';

import 'package:apk_doc/main.dart';
import 'package:apk_doc/models/document_file_model.dart';
import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/services/export_service.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Ejecuta ciclos cortos de reloj real + frames hasta que el widget esperado
/// aparezca tras las operaciones reales de disco (`dart:io`) dentro de `FakeAsync`.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxAttempts = 80,
}) async {
  for (int i = 0; i < maxAttempts; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

void main() {
  late Directory tempDir;
  late StorageService storageService;
  late ExportService exportService;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('apk_doc_test_');
    storageService = StorageService(baseDirOverride: tempDir);
    exportService = ExportService(storageService: storageService);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('StorageService creates real module folder and stores PDF/TXT', () async {
    final DocModule created = await storageService.createModule(
      name: 'Armado de Motor',
      iconKey: 'directions_car',
    );

    expect(Directory(created.directoryPath).existsSync(), isTrue);
    expect(created.folderName, 'armado_de_motor');

    final DocumentFile txtDoc = await storageService.createOrUpdateTextDocument(
      module: created,
      fileName: 'torques_culata',
      content: 'Paso 1: 45 Nm\nPaso 2: 90 grados',
    );
    expect(txtDoc.isTxt, isTrue);
    expect(File(txtDoc.path).existsSync(), isTrue);

    final DocumentFile pdfDoc = await storageService.importDocumentBytes(
      module: created,
      fileName: 'manual_pistones.pdf',
      bytes: Uint8List.fromList('%PDF-1.4\n%test\n'.codeUnits),
    );
    expect(pdfDoc.isPdf, isTrue);

    final List<DocumentFile> docs = await storageService.loadDocuments(created);
    expect(docs.length, 2);
  });

  test('ExportService compresses a module into a valid ZIP archive', () async {
    final DocModule module = await storageService.createModule(
      name: 'Aire Acondicionado',
      iconKey: 'ac_unit',
    );
    await storageService.createOrUpdateTextDocument(
      module: module,
      fileName: 'presiones.txt',
      content: 'R410A: 115 PSI en baja.',
    );

    final ExportResult result = await exportService.exportModuleToZip(module);
    final File zipFile = File(result.zipFilePath);
    expect(zipFile.existsSync(), isTrue);
    expect(result.fileCount, greaterThanOrEqualTo(2));

    final Archive decoded = ZipDecoder().decodeBytes(zipFile.readAsBytesSync());
    final List<String> names = decoded.files.map((f) => f.name).toList();
    expect(names, contains('aire_acondicionado/presiones.txt'));
    expect(names, contains('aire_acondicionado/module.json'));
  });

  testWidgets('Mobile layout opens Drawer sidebar and navigates to module', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() => storageService.ensureInitialized());

    await tester.pumpWidget(
      ApkDoc(
        storageService: storageService,
        exportService: exportService,
      ),
    );
    await pumpUntilFound(tester, find.text('Aire Acondicionado'));

    expect(find.text('ApkDoc'), findsOneWidget);
    expect(find.text('Aire Acondicionado'), findsWidgets);

    // Abrir Sidebar deslizable en móvil
    await tester.tap(find.byTooltip('Abrir menú lateral'));
    await tester.pumpAndSettle();
    expect(find.text('Exportar datos (.zip)'), findsOneWidget);

    // Cerrar Sidebar tocando inicio
    await tester.tap(find.text('Módulos de conocimiento'));
    await tester.pumpAndSettle();

    // Entrar al módulo "Aire Acondicionado"
    await tester.tap(find.text('Aire Acondicionado').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpUntilFound(tester, find.text('checklist_mantenimiento.txt'));
    await tester.pumpAndSettle();

    expect(find.text('checklist_mantenimiento.txt'), findsOneWidget);

    // Cambiar de vista Canvas a vista Lista
    await tester.tap(find.byTooltip('Vista Lista'));
    await tester.pumpAndSettle();
    expect(find.text('checklist_mantenimiento.txt'), findsOneWidget);
  });

  testWidgets(
    'Xiaomi Pad 2 11-inch 2.5K landscape docks sidebar permanently and renders detail inline',
    (WidgetTester tester) async {
      // 2560 × 1600 a ~2.0 DPR (1280 × 800 dp lógicos, relación 16:10 exacta de Xiaomi Pad 2)
      tester.view.physicalSize = const Size(2560, 1600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() => storageService.ensureInitialized());

      await tester.pumpWidget(
        ApkDoc(
          storageService: storageService,
          exportService: exportService,
        ),
      );
      await pumpUntilFound(tester, find.text('Aire Acondicionado'));

      // En tablet horizontal, el Sidebar ya está visible permanentemente sin botón hamburguesa
      expect(find.text('Exportar datos (.zip)'), findsOneWidget);
      expect(find.byTooltip('Abrir menú lateral'), findsNothing);
      expect(find.text('Panel de Módulos'), findsOneWidget);

      // Al tocar un módulo en el Sidebar, abre sus archivos en el panel derecho
      await tester.tap(find.text('Aire Acondicionado').first);
      await tester.pump();
      await pumpUntilFound(tester, find.text('checklist_mantenimiento.txt'));

      expect(find.text('checklist_mantenimiento.txt'), findsOneWidget);
      // El Sidebar sigue visible al lado izquierdo
      expect(find.text('Exportar datos (.zip)'), findsOneWidget);
    },
  );
}
