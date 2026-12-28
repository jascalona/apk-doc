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

  test(
    'ExportService restores a deleted module from its ZIP backup with icon and files intact',
    () async {
      final DocModule original = await storageService.createModule(
        name: 'Instalación Flutter',
        iconKey: 'phone_android',
      );
      await storageService.createOrUpdateTextDocument(
        module: original,
        fileName: 'pasos_sdk.txt',
        content: 'flutter doctor -v',
      );
      await storageService.importDocumentBytes(
        module: original,
        fileName: 'guia_oficial.pdf',
        bytes: Uint8List.fromList('%PDF-1.4\n%flutter\n'.codeUnits),
      );

      // 1. Respaldar en .zip
      final ExportResult backup = await exportService.exportModuleToZip(
        original,
      );

      // 2. Simular borrado accidental del módulo
      await storageService.deleteModule(original);
      expect(Directory(original.directoryPath).existsSync(), isFalse);

      // 3. Restaurar desde el archivo .zip
      final ImportBackupResult restored = await exportService
          .importZipBackupFromFile(backup.zipFilePath);

      expect(restored.restoredModulesCount, 1);
      expect(restored.restoredModuleNames, contains('Instalación Flutter'));
      expect(restored.restoredFilesCount, 2);

      // 4. Confirmar que el módulo, su ícono y sus 2 archivos volvieron a disco
      final List<DocModule> modules = await storageService.loadModules();
      final DocModule recovered = modules.firstWhere(
        (m) => m.folderName == original.folderName,
      );
      expect(recovered.name, 'Instalación Flutter');
      expect(recovered.iconKey, 'phone_android');
      expect(recovered.fileCount, 2);
    },
  );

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
    await pumpUntilFound(tester, find.text('Guía de Uso'));

    expect(find.text('ApkDoc'), findsOneWidget);
    expect(find.text('Guía de Uso'), findsWidgets);

    // Abrir Sidebar deslizable en móvil
    await tester.tap(find.byTooltip('Abrir menú lateral'));
    await tester.pumpAndSettle();
    expect(find.text('Exportar datos (.zip)'), findsOneWidget);
    expect(find.text('Mis módulos'), findsOneWidget);

    // Desplegar el dropdown de accesos rápidos en el Sidebar
    await tester.tap(find.text('Mis módulos'));
    await tester.pumpAndSettle();

    // Cerrar Sidebar tocando inicio
    await tester.tap(find.text('Módulos de conocimiento'));
    await tester.pumpAndSettle();

    // Entrar al módulo inicial "Guía de Uso" y verificar el PDF paso a paso
    await tester.tap(find.text('Guía de Uso').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpUntilFound(tester, find.text('Manual_de_Uso_ApkDoc.pdf'));
    await tester.pumpAndSettle();

    expect(find.text('Manual_de_Uso_ApkDoc.pdf'), findsOneWidget);

    // Cambiar de vista Canvas a vista Lista
    await tester.tap(find.byTooltip('Vista Lista'));
    await tester.pumpAndSettle();
    expect(find.text('Manual_de_Uso_ApkDoc.pdf'), findsOneWidget);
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
      await pumpUntilFound(tester, find.text('Guía de Uso'));

      // En tablet horizontal, el Sidebar inicia visible y el botón hamburguesa permite ocultarlo/mostrarlo
      expect(find.text('Exportar datos (.zip)'), findsOneWidget);
      expect(find.byTooltip('Ocultar menú lateral'), findsOneWidget);
      expect(find.text('Panel de Módulos'), findsOneWidget);
      expect(find.text('Mis módulos'), findsOneWidget);

      // Ocultar Sidebar con el menú hamburguesa estilo web
      await tester.tap(find.byTooltip('Ocultar menú lateral'));
      await tester.pumpAndSettle();
      expect(find.text('Exportar datos (.zip)'), findsNothing);
      expect(find.byTooltip('Mostrar menú lateral'), findsOneWidget);

      // Volver a mostrar Sidebar con el menú hamburguesa
      await tester.tap(find.byTooltip('Mostrar menú lateral'));
      await tester.pumpAndSettle();
      expect(find.text('Exportar datos (.zip)'), findsOneWidget);

      // Desplegar el dropdown "Mis módulos" y abrir "Guía de Uso"
      await tester.tap(find.text('Mis módulos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guía de Uso').first);
      await tester.pump();
      await pumpUntilFound(tester, find.text('Manual_de_Uso_ApkDoc.pdf'));
      await tester.pumpAndSettle();

      expect(find.text('Manual_de_Uso_ApkDoc.pdf'), findsOneWidget);
      // El Sidebar sigue visible al lado izquierdo
      expect(find.text('Exportar datos (.zip)'), findsOneWidget);

      // Crear una nueva nota .TXT desde el diálogo (regresión TextEditingController)
      await tester.tap(find.text('Nota .TXT'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'presiones_gas');
      await tester.enterText(find.byType(TextField).at(1), 'R410A: 115 PSI');
      await tester.tap(find.text('Guardar .TXT'));
      await tester.pump();
      await pumpUntilFound(tester, find.text('presiones_gas.txt'));
      await tester.pumpAndSettle();
      expect(find.text('presiones_gas.txt'), findsOneWidget);

      // Eliminar archivo usando la doble confirmación (Paso 1 -> Paso 2 + Checkbox)
      await tester.tap(find.byTooltip('Eliminar archivo').first);
      await tester.pumpAndSettle();
      expect(find.text('Paso 1 de 2'), findsOneWidget);

      await tester.tap(find.text('Sí, continuar'));
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 2'), findsOneWidget);

      // Sin marcar la casilla, el botón final no debe eliminar todavía
      await tester.tap(find.text('Eliminar definitivamente'));
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 2'), findsOneWidget);

      // Marcando la casilla obligatoria, se habilita y elimina el archivo
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar definitivamente'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 2'), findsNothing);

      // Crear un módulo nuevo desde el Sidebar (regresión TextEditingController)
      await tester.tap(find.text('Crear nuevo módulo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Armado de Motor');
      await tester.tap(find.text('Crear carpeta'));
      await tester.pump();
      await pumpUntilFound(tester, find.text('Armado de Motor'));
      await tester.pumpAndSettle();
      expect(find.text('Armado de Motor'), findsWidgets);

      // Rotar la Xiaomi Pad 2 a VERTICAL (1600 × 2560 a 2.75 DPR ≈ 581 × 930 dp):
      // debe seguir dentro del módulo abierto sin perder estado y ocultar el Sidebar fijo.
      tester.view.physicalSize = const Size(1600, 2560);
      tester.view.devicePixelRatio = 2.75;
      await tester.pumpAndSettle();
      expect(find.text('Guía de Uso'), findsOneWidget);
      expect(find.text('Exportar datos (.zip)'), findsNothing);

      // Volver a HORIZONTAL (2560 × 1600): el Sidebar fijo reaparece junto al mismo módulo.
      tester.view.physicalSize = const Size(2560, 1600);
      tester.view.devicePixelRatio = 2.0;
      await tester.pumpAndSettle();
      expect(find.text('Exportar datos (.zip)'), findsOneWidget);
      expect(find.text('Guía de Uso'), findsWidgets);
    },
  );
}
