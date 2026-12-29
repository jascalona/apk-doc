import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:apk_doc/models/document_file_model.dart';
import 'package:apk_doc/models/module_model.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Servicio encargado de gestionar las carpetas reales en el sistema de archivos
/// de Android (y escritorio Linux) y los documentos `.pdf` / `.txt` dentro de ellas.
///
/// Estructura creada en disco:
/// `<ruta_base>/ApkDoc/`
///   - `.initialized`
///   - `modulos/aire_acondicionado/module.json` y archivos `.pdf` / `.txt`
///   - `exports/aire_acondicionado_20261228_153000.zip`
class StorageService {
  static const String metadataFileName = 'module.json';
  static Set<String> get supportedExtensions => DocumentExtensions.all;
  static const String defaultGuideAssetPath = 'assets/docs/guia_uso_apkdoc.pdf';
  static const String defaultGuideFileName = 'Manual_de_Uso_ApkDoc.pdf';

  final Directory? baseDirOverride;
  Directory? _cachedRootDir;

  StorageService({this.baseDirOverride});

  /// Devuelve el directorio raíz `ApkDoc/` donde viven `modulos/` y `exports/`.
  Future<Directory> getRootDirectory() async {
    if (_cachedRootDir != null) return _cachedRootDir!;

    Directory parentDir;
    if (baseDirOverride != null) {
      parentDir = baseDirOverride!;
    } else if (Platform.isAndroid) {
      // En Android, getExternalStorageDirectory() apunta a:
      // /storage/emulated/0/Android/data/<paquete>/files
      // No requiere permisos invasivos en Android 11-15 y es visible por USB/gestores.
      parentDir =
          await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    } else {
      parentDir = await getApplicationDocumentsDirectory();
    }

    final Directory root = Directory(p.join(parentDir.path, 'ApkDoc'));
    if (!await root.exists()) {
      await root.create(recursive: true);
    }

    final Directory modulesDir = Directory(p.join(root.path, 'modulos'));
    if (!await modulesDir.exists()) {
      await modulesDir.create(recursive: true);
    }

    final Directory exportsDir = Directory(p.join(root.path, 'exports'));
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }

    _cachedRootDir = root;
    return root;
  }

  Future<Directory> getModulesDirectory() async {
    final Directory root = await getRootDirectory();
    final Directory dir = Directory(p.join(root.path, 'modulos'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> getExportsDirectory() async {
    final Directory root = await getRootDirectory();
    final Directory dir = Directory(p.join(root.path, 'exports'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Crea el módulo inicial por defecto ("Guía de Uso") con el PDF oficial
  /// paso a paso la primera vez que se abre la app.
  Future<void> ensureInitialized() async {
    final Directory root = await getRootDirectory();
    final File marker = File(p.join(root.path, '.initialized'));
    if (await marker.exists()) return;

    final Directory modulesDir = await getModulesDirectory();
    final List<FileSystemEntity> existing = await modulesDir.list().toList();
    if (existing.isEmpty) {
      await installDefaultGuideModule();
    }

    await marker.writeAsString(DateTime.now().toIso8601String());
  }

  /// Instala (o vuelve a generar si el usuario la pide) la carpeta inicial
  /// "Guía de Uso" con el manual oficial en formato PDF.
  Future<DocModule> installDefaultGuideModule() async {
    final Directory modulesDir = await getModulesDirectory();
    final Directory guideDir = Directory(p.join(modulesDir.path, 'guia_de_uso'));

    DocModule guideModule;
    if (await guideDir.exists()) {
      guideModule = await _readModuleFromDirectory(guideDir);
    } else {
      guideModule = await createModule(
        name: 'Guía de Uso',
        iconKey: 'menu_book',
      );
    }

    final File targetPdf = File(
      p.join(guideModule.directoryPath, defaultGuideFileName),
    );
    if (!await targetPdf.exists()) {
      final Uint8List? pdfBytes = await _loadBundledGuidePdfBytes();
      if (pdfBytes != null && pdfBytes.isNotEmpty) {
        await targetPdf.writeAsBytes(pdfBytes, flush: true);
        await _touchModuleTimestamp(guideModule);
      }
    }

    return _readModuleFromDirectory(Directory(guideModule.directoryPath));
  }

  Future<Uint8List?> _loadBundledGuidePdfBytes() async {
    try {
      final ByteData data = await rootBundle.load(defaultGuideAssetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      // Fallback para pruebas unitarias en Dart puro sin Flutter binding.
      final File localAsset = File(defaultGuideAssetPath);
      if (await localAsset.exists()) {
        return localAsset.readAsBytes();
      }
      return null;
    }
  }

  /// Lee todas las subcarpetas dentro de `modulos/` y las convierte en `DocModule`.
  /// Si el usuario crea una carpeta manualmente desde Android, también se detecta.
  Future<List<DocModule>> loadModules() async {
    await ensureInitialized();
    final Directory modulesDir = await getModulesDirectory();
    final List<DocModule> modules = [];

    await for (final FileSystemEntity entity in modulesDir.list()) {
      if (entity is! Directory) continue;
      final DocModule module = await _readModuleFromDirectory(entity);
      modules.add(module);
    }

    modules.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return modules;
  }

  Future<DocModule> _readModuleFromDirectory(Directory dir) async {
    final String folderName = p.basename(dir.path);
    final File metaFile = File(p.join(dir.path, metadataFileName));

    String name = _humanizeFolderName(folderName);
    String iconKey = 'folder';
    DateTime updatedAt = (await dir.stat()).modified;

    if (await metaFile.exists()) {
      try {
        final String raw = await metaFile.readAsString();
        final dynamic decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final String? savedName = decoded['name'] as String?;
          final String? savedIcon = decoded['iconKey'] as String?;
          final String? savedDate = decoded['updatedAt'] as String?;
          if (savedName != null && savedName.trim().isNotEmpty) {
            name = savedName.trim();
          }
          if (savedIcon != null && savedIcon.trim().isNotEmpty) {
            iconKey = savedIcon.trim();
          }
          if (savedDate != null) {
            final DateTime? parsed = DateTime.tryParse(savedDate);
            if (parsed != null) updatedAt = parsed;
          }
        }
      } catch (_) {
        // Si module.json está dañado, usamos los valores derivados de la carpeta.
      }
    }

    int count = 0;
    await for (final FileSystemEntity item in dir.list()) {
      if (item is File && _isSupportedDocument(item.path)) {
        count++;
        final DateTime fileMod = (await item.stat()).modified;
        if (fileMod.isAfter(updatedAt)) {
          updatedAt = fileMod;
        }
      }
    }

    return DocModule(
      folderName: folderName,
      directoryPath: dir.path,
      name: name,
      iconKey: iconKey,
      fileCount: count,
      updatedAt: updatedAt,
    );
  }

  /// Crea una carpeta real nueva dentro de `modulos/` y escribe su `module.json`.
  Future<DocModule> createModule({
    required String name,
    required String iconKey,
  }) async {
    final String cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('El nombre del módulo no puede estar vacío.');
    }

    final Directory modulesDir = await getModulesDirectory();
    final String baseSlug = _slugify(cleanName);

    String folderName = baseSlug;
    int suffix = 2;
    while (await Directory(p.join(modulesDir.path, folderName)).exists()) {
      folderName = '${baseSlug}_$suffix';
      suffix++;
    }

    final Directory newDir = Directory(p.join(modulesDir.path, folderName));
    await newDir.create(recursive: true);

    final DateTime now = DateTime.now();
    final DocModule module = DocModule(
      folderName: folderName,
      directoryPath: newDir.path,
      name: cleanName,
      iconKey: iconKey,
      fileCount: 0,
      updatedAt: now,
    );

    await _writeMetadata(module);
    return module;
  }

  /// Actualiza el nombre visible o el ícono del módulo sin mover sus archivos.
  Future<DocModule> updateModuleMetadata(
    DocModule module, {
    required String newName,
    required String newIconKey,
  }) async {
    final DocModule updated = DocModule(
      folderName: module.folderName,
      directoryPath: module.directoryPath,
      name: newName.trim().isEmpty ? module.name : newName.trim(),
      iconKey: newIconKey,
      fileCount: module.fileCount,
      updatedAt: DateTime.now(),
    );
    await _writeMetadata(updated);
    return updated;
  }

  /// Elimina una carpeta de módulo y todo su contenido en disco.
  Future<void> deleteModule(DocModule module) async {
    final Directory dir = Directory(module.directoryPath);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  /// Lista todos los archivos `.pdf` y `.txt` de un módulo.
  Future<List<DocumentFile>> loadDocuments(DocModule module) async {
    final Directory dir = Directory(module.directoryPath);
    if (!await dir.exists()) return [];

    final List<DocumentFile> docs = [];
    await for (final FileSystemEntity entity in dir.list()) {
      if (entity is! File) continue;
      if (!_isSupportedDocument(entity.path)) continue;

      final FileStat stat = await entity.stat();
      final String ext = p
          .extension(entity.path)
          .replaceFirst('.', '')
          .toLowerCase();

      String? preview;
      if (ext == 'txt') {
        preview = await _readTextPreview(entity);
      }

      docs.add(
        DocumentFile(
          name: p.basename(entity.path),
          path: entity.path,
          extension: ext,
          sizeBytes: stat.size,
          modifiedAt: stat.modified,
          textPreview: preview,
        ),
      );
    }

    docs.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return docs;
  }

  /// Guarda un archivo soportado (PDF, Excel, Word, imágenes o TXT) dentro del módulo.
  Future<DocumentFile> importDocumentBytes({
    required DocModule module,
    required String fileName,
    required Uint8List bytes,
    bool overwrite = false,
  }) async {
    final String safeBase = p.basename(fileName).trim();
    final String ext = p.extension(safeBase).replaceFirst('.', '').toLowerCase();
    if (!supportedExtensions.contains(ext)) {
      throw ArgumentError(
        'Formato no soportado (.$ext). Formatos permitidos: PDF, Excel, Word, imágenes y TXT.',
      );
    }

    final Directory dir = Directory(module.directoryPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final String nameWithoutExt = p.basenameWithoutExtension(safeBase);
    String targetName = safeBase;
    if (!overwrite) {
      int counter = 2;
      while (await File(p.join(dir.path, targetName)).exists()) {
        targetName = '$nameWithoutExt ($counter).$ext';
        counter++;
      }
    }

    final File targetFile = File(p.join(dir.path, targetName));
    await targetFile.writeAsBytes(bytes, flush: true);

    await _touchModuleTimestamp(module);

    final FileStat stat = await targetFile.stat();
    return DocumentFile(
      name: targetName,
      path: targetFile.path,
      extension: ext,
      sizeBytes: stat.size,
      modifiedAt: stat.modified,
      textPreview: ext == 'txt' ? await _readTextPreview(targetFile) : null,
    );
  }

  /// Sobrescribe directamente los bytes de un documento existente (usado al guardar Excel/Word).
  Future<void> overwriteDocumentBytes({
    required DocModule module,
    required String filePath,
    required Uint8List bytes,
  }) async {
    final File file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);
    await _touchModuleTimestamp(module);
  }

  /// Crea o actualiza un archivo `.txt` directamente dentro del módulo.
  Future<DocumentFile> createOrUpdateTextDocument({
    required DocModule module,
    required String fileName,
    required String content,
    bool overwrite = true,
  }) async {
    String cleanFileName = p.basename(fileName.trim());
    if (cleanFileName.isEmpty) {
      throw ArgumentError('El nombre del archivo no puede estar vacío.');
    }
    if (!cleanFileName.toLowerCase().endsWith('.txt')) {
      cleanFileName = '$cleanFileName.txt';
    }

    final Directory dir = Directory(module.directoryPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    String targetName = cleanFileName;
    if (!overwrite) {
      final String base = p.basenameWithoutExtension(cleanFileName);
      int counter = 2;
      while (await File(p.join(dir.path, targetName)).exists()) {
        targetName = '$base ($counter).txt';
        counter++;
      }
    }

    final File file = File(p.join(dir.path, targetName));
    await file.writeAsString(content, flush: true);
    await _touchModuleTimestamp(module);

    final FileStat stat = await file.stat();
    return DocumentFile(
      name: targetName,
      path: file.path,
      extension: 'txt',
      sizeBytes: stat.size,
      modifiedAt: stat.modified,
      textPreview: await _readTextPreview(file),
    );
  }

  /// Lee el contenido completo de un archivo `.txt`.
  Future<String> readTextDocument(String filePath) async {
    final File file = File(filePath);
    final Uint8List bytes = await file.readAsBytes();
    return utf8.decode(bytes, allowMalformed: true);
  }

  /// Elimina un documento individual del disco.
  Future<void> deleteDocument(DocumentFile doc) async {
    final File file = File(doc.path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> _writeMetadata(DocModule module) async {
    final File metaFile = File(p.join(module.directoryPath, metadataFileName));
    const JsonEncoder encoder = JsonEncoder.withIndent('  ');
    await metaFile.writeAsString(encoder.convert(module.toJson()), flush: true);
  }

  Future<void> _touchModuleTimestamp(DocModule module) async {
    await _writeMetadata(
      DocModule(
        folderName: module.folderName,
        directoryPath: module.directoryPath,
        name: module.name,
        iconKey: module.iconKey,
        fileCount: module.fileCount,
        updatedAt: DateTime.now(),
      ),
    );
  }

  bool _isSupportedDocument(String filePath) {
    final String ext = p
        .extension(filePath)
        .replaceFirst('.', '')
        .toLowerCase();
    return supportedExtensions.contains(ext);
  }

  Future<String> _readTextPreview(File file) async {
    try {
      final Uint8List bytes = await file.readAsBytes();
      final String text = utf8.decode(bytes, allowMalformed: true).trim();
      if (text.length <= 180) return text;
      return '${text.substring(0, 180)}...';
    } catch (_) {
      return '';
    }
  }

  String _slugify(String input) {
    const Map<String, String> replacements = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    final StringBuffer buffer = StringBuffer();
    for (final String char in input.toLowerCase().split('')) {
      buffer.write(replacements[char] ?? char);
    }
    final String normalized = buffer
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return normalized.isEmpty ? 'modulo' : normalized;
  }

  String _humanizeFolderName(String folderName) {
    final List<String> parts = folderName
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (parts.isEmpty) return folderName;
    return parts
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }
}
