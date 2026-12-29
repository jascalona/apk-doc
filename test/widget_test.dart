import 'dart:io';
import 'dart:typed_data';

import 'package:apk_doc/main.dart';
import 'package:apk_doc/models/document_file_model.dart';
import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/services/export_service.dart';
import 'package:apk_doc/services/office_codec_service.dart';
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

  test(
    'StorageService creates real module folder and stores PDF, Excel, Word, Images, and TXT',
    () async {
      final DocModule created = await storageService.createModule(
        name: 'Armado de Motor',
        iconKey: 'directions_car',
      );

      expect(Directory(created.directoryPath).existsSync(), isTrue);
      expect(created.folderName, 'armado_de_motor');

      await storageService.createOrUpdateTextDocument(
        module: created,
        fileName: 'torques_culata',
        content: 'Paso 1: 45 Nm\nPaso 2: 90 grados',
      );
      await storageService.importDocumentBytes(
        module: created,
        fileName: 'manual_pistones.pdf',
        bytes: Uint8List.fromList('%PDF-1.4\n%test\n'.codeUnits),
      );
      await storageService.importDocumentBytes(
        module: created,
        fileName: 'diagrama_bloque.png',
        bytes: Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]),
      );
      await storageService.importDocumentBytes(
        module: created,
        fileName: 'foto_motor.jpg',
        bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
      );
      await storageService.importDocumentBytes(
        module: created,
        fileName: 'presupuesto.xlsx',
        bytes: OfficeCodecService.encodeXlsx(
          SpreadsheetWorkbook.createDefault(),
        ),
      );
      await storageService.importDocumentBytes(
        module: created,
        fileName: 'informe.docx',
        bytes: OfficeCodecService.encodeDocx(
          WordDocumentData.createDefault(title: 'Informe'),
        ),
      );

      final List<DocumentFile> docs = await storageService.loadDocuments(
        created,
      );
      expect(docs.length, 6);
      expect(docs.where((d) => d.isPdf).length, 1);
      expect(docs.where((d) => d.isTxt).length, 1);
      expect(docs.where((d) => d.isImage).length, 2);
      expect(docs.where((d) => d.isExcel).length, 1);
      expect(docs.where((d) => d.isWord).length, 1);
    },
  );

  test(
    'OfficeCodecService encodes, decodes, and evaluates Excel .xlsx formulas cleanly',
    () {
      final SpreadsheetSheet sheet = SpreadsheetSheet(name: 'Repuestos');
      sheet.setCell(0, 0, rawValue: 'Pieza', bold: true);
      sheet.setCell(0, 1, rawValue: 'Cant', bold: true);
      sheet.setCell(0, 2, rawValue: 'Precio', bold: true);
      sheet.setCell(0, 3, rawValue: 'Total', bold: true);

      sheet.setCell(1, 0, rawValue: 'Capacitor');
      sheet.setCell(1, 1, rawValue: '2');
      sheet.setCell(1, 2, rawValue: '15');
      sheet.setCell(1, 3, rawValue: '=B2*C2');

      sheet.setCell(2, 0, rawValue: 'Relay');
      sheet.setCell(2, 1, rawValue: '5');
      sheet.setCell(2, 2, rawValue: '10');
      sheet.setCell(2, 3, rawValue: '=B3*C3');

      sheet.setCell(3, 3, rawValue: '=SUMA(D2:D3)', bold: true);

      final Uint8List xlsxBytes = OfficeCodecService.encodeXlsx(
        SpreadsheetWorkbook(sheets: [sheet]),
      );
      final SpreadsheetWorkbook decoded = OfficeCodecService.decodeXlsx(
        xlsxBytes,
      );

      expect(decoded.sheets.length, 1);
      expect(decoded.sheets.first.name, 'Repuestos');
      expect(decoded.sheets.first.getCell(0, 0).bold, isTrue);
      expect(decoded.sheets.first.displayValue(1, 3), '30');
      expect(decoded.sheets.first.displayValue(2, 3), '50');
      expect(decoded.sheets.first.displayValue(3, 3), '80');
    },
  );

  test(
    'OfficeCodecService encodes and decodes Word .docx preserving blocks and styles',
    () {
      final WordDocumentData original = WordDocumentData(
        blocks: [
          WordBlock(
            text: 'Guía de Reparación',
            type: WordBlockType.heading1,
            bold: true,
            align: WordTextAlign.center,
            fontSize: 22,
          ),
          WordBlock(
            text: 'Revisar continuidad antes de energizar.',
            type: WordBlockType.paragraph,
            italic: true,
            underline: true,
            fontSize: 14,
          ),
          WordBlock(
            text: 'Desconectar breaker principal',
            type: WordBlockType.bullet,
            fontSize: 14,
          ),
        ],
      );

      final Uint8List docxBytes = OfficeCodecService.encodeDocx(original);
      final WordDocumentData decoded = OfficeCodecService.decodeDocx(docxBytes);

      expect(decoded.blocks.length, 3);
      expect(decoded.blocks[0].type, WordBlockType.heading1);
      expect(decoded.blocks[0].align, WordTextAlign.center);
      expect(decoded.blocks[0].text, 'Guía de Reparación');
      expect(decoded.blocks[1].italic, isTrue);
      expect(decoded.blocks[1].underline, isTrue);
      expect(decoded.blocks[2].type, WordBlockType.bullet);
      expect(decoded.blocks[2].text, 'Desconectar breaker principal');
    },
  );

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
      await storageService.importDocumentBytes(
        module: original,
        fileName: 'costos.xlsx',
        bytes: OfficeCodecService.encodeXlsx(
          SpreadsheetWorkbook.createDefault(),
        ),
      );

      final ExportResult backup = await exportService.exportModuleToZip(
        original,
      );

      await storageService.deleteModule(original);
      expect(Directory(original.directoryPath).existsSync(), isFalse);

      final ImportBackupResult restored = await exportService
          .importZipBackupFromFile(backup.zipFilePath);

      expect(restored.restoredModulesCount, 1);
      expect(restored.restoredModuleNames, contains('Instalación Flutter'));
      expect(restored.restoredFilesCount, 3);

      final List<DocModule> modules = await storageService.loadModules();
      final DocModule recovered = modules.firstWhere(
        (m) => m.folderName == original.folderName,
      );
      expect(recovered.name, 'Instalación Flutter');
      expect(recovered.iconKey, 'phone_android');
      expect(recovered.fileCount, 3);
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
    'Xiaomi Pad 2 11-inch 2.5K landscape supports sidebar toggle, Excel/TXT creation, delete, and rotation',
    (WidgetTester tester) async {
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

      // Sidebar visible + toggle hamburguesa estilo web
      expect(find.text('Exportar datos (.zip)'), findsOneWidget);
      expect(find.byTooltip('Ocultar menú lateral'), findsOneWidget);
      expect(find.text('Mis módulos'), findsOneWidget);

      await tester.tap(find.byTooltip('Ocultar menú lateral'));
      await tester.pumpAndSettle();
      expect(find.text('Exportar datos (.zip)'), findsNothing);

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

      // Crear una nueva nota .TXT desde el menú "Crear"
      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nota rápida (.txt)'));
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
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar definitivamente'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 2'), findsNothing);

      // Crear un módulo nuevo en el modal rediseñado de tamaño amplio
      await tester.tap(find.text('Crear nuevo módulo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Armado de Motor');
      await tester.tap(find.text('Crear carpeta'));
      await tester.pump();
      await pumpUntilFound(tester, find.text('Armado de Motor'));
      await tester.pumpAndSettle();
      expect(find.text('Armado de Motor'), findsWidgets);

      // Rotar Xiaomi Pad 2 a VERTICAL (1600 × 2560) y volver a HORIZONTAL
      tester.view.physicalSize = const Size(1600, 2560);
      tester.view.devicePixelRatio = 2.75;
      await tester.pumpAndSettle();
      expect(find.text('Guía de Uso'), findsOneWidget);
      expect(find.text('Exportar datos (.zip)'), findsNothing);

      tester.view.physicalSize = const Size(2560, 1600);
      tester.view.devicePixelRatio = 2.0;
      await tester.pumpAndSettle();
      expect(find.text('Exportar datos (.zip)'), findsOneWidget);
    },
  );
}
