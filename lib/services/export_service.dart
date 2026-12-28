import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

/// Resultado de una operación de respaldo en archivo `.zip`.
class ExportResult {
  final String zipFilePath;
  final String zipFileName;
  final int sizeBytes;
  final int fileCount;
  final String scopeLabel;
  final DateTime createdAt;

  const ExportResult({
    required this.zipFilePath,
    required this.zipFileName,
    required this.sizeBytes,
    required this.fileCount,
    required this.scopeLabel,
    required this.createdAt,
  });

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    final double kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final double mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}

/// Resultado de restaurar/importar un archivo `.zip` de respaldo.
class ImportBackupResult {
  final List<String> restoredModuleNames;
  final int restoredFilesCount;
  final int skippedFilesCount;

  const ImportBackupResult({
    required this.restoredModuleNames,
    required this.restoredFilesCount,
    required this.skippedFilesCount,
  });

  int get restoredModulesCount => restoredModuleNames.length;
}

/// Servicio encargado de comprimir módulos completos (PDFs, TXTs y metadatos)
/// en archivos `.zip` listos para respaldar, guardar en Descargas o compartir.
class ExportService {
  final StorageService storageService;

  const ExportService({required this.storageService});

  /// Comprime todos los archivos de un único módulo en un archivo `.zip`.
  Future<ExportResult> exportModuleToZip(DocModule module) async {
    final Archive archive = Archive();
    final int addedCount = await _addDirectoryToArchive(
      archive: archive,
      directory: Directory(module.directoryPath),
      rootFolderName: module.folderName,
    );

    final String stamp = _timestamp();
    final String zipName = '${module.folderName}_$stamp.zip';
    return _writeArchive(
      archive: archive,
      zipFileName: zipName,
      fileCount: addedCount,
      scopeLabel: module.name,
    );
  }

  /// Comprime todos los módulos existentes en un solo archivo `.zip` de respaldo.
  Future<ExportResult> exportAllModulesToZip(List<DocModule> modules) async {
    final Archive archive = Archive();
    int totalAdded = 0;

    for (final DocModule module in modules) {
      totalAdded += await _addDirectoryToArchive(
        archive: archive,
        directory: Directory(module.directoryPath),
        rootFolderName: module.folderName,
      );
    }

    final String stamp = _timestamp();
    final String zipName = 'apkdoc_respaldo_total_$stamp.zip';
    return _writeArchive(
      archive: archive,
      zipFileName: zipName,
      fileCount: totalAdded,
      scopeLabel: 'Todos los módulos (${modules.length})',
    );
  }

  /// Lista los archivos `.zip` generados previamente en la carpeta `exports/`.
  Future<List<ExportResult>> listExistingExports() async {
    final Directory exportsDir = await storageService.getExportsDirectory();
    final List<ExportResult> results = [];

    await for (final FileSystemEntity entity in exportsDir.list()) {
      if (entity is! File) continue;
      if (p.extension(entity.path).toLowerCase() != '.zip') continue;

      final FileStat stat = await entity.stat();
      final String name = p.basename(entity.path);
      results.add(
        ExportResult(
          zipFilePath: entity.path,
          zipFileName: name,
          sizeBytes: stat.size,
          fileCount: 0,
          scopeLabel: name,
          createdAt: stat.modified,
        ),
      );
    }

    results.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return results;
  }

  Future<void> deleteExport(String zipPath) async {
    final File file = File(zipPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Permite al usuario guardar una copia del `.zip` en cualquier carpeta
  /// visible del sistema (ej. Descargas) usando el selector nativo de Android.
  Future<Uri?> saveZipToUserLocation(ExportResult result) async {
    final Uint8List bytes = await File(result.zipFilePath).readAsBytes();
    return FilePicker.saveFile(
      fileName: result.zipFileName,
      bytes: bytes,
      mimeType: 'application/zip',
      dialogTitle: 'Guardar respaldo ZIP',
    );
  }

  /// Abre la hoja nativa de compartir de Android (WhatsApp, Drive, Correo, etc.).
  Future<void> shareZipFile(ExportResult result) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(result.zipFilePath, mimeType: 'application/zip')],
        subject: 'Respaldo ApkDoc - ${result.scopeLabel}',
        text: 'Respaldo documental en formato ZIP generado desde ApkDoc.',
      ),
    );
  }

  /// Restaura uno o varios módulos desde un archivo `.zip` ya guardado en disco.
  Future<ImportBackupResult> importZipBackupFromFile(String zipFilePath) async {
    final File file = File(zipFilePath);
    if (!await file.exists()) {
      throw const FileSystemException('El archivo .zip no existe.');
    }
    final Uint8List bytes = await file.readAsBytes();
    return importZipBackupBytes(
      zipBytes: bytes,
      zipFileName: p.basename(zipFilePath),
    );
  }

  /// Decodifica un respaldo `.zip` y restaura sus carpetas de módulo (`module.json`,
  /// `.pdf` y `.txt`) dentro de `ApkDoc/modulos/` sin sobrescribir archivos existentes.
  Future<ImportBackupResult> importZipBackupBytes({
    required Uint8List zipBytes,
    required String zipFileName,
  }) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes);
    } catch (_) {
      throw const FormatException(
        'El archivo seleccionado no es un .zip válido o está dañado.',
      );
    }

    final Directory modulesDir = await storageService.getModulesDirectory();
    final String fallbackFolder = _sanitizeFolderSlug(
      p.basenameWithoutExtension(zipFileName),
    );

    final Map<String, String> restoredDisplayNames = <String, String>{};
    int restoredFiles = 0;
    int skippedFiles = 0;

    for (final ArchiveFile entry in archive.files) {
      if (!entry.isFile) continue;

      final String normalized = entry.name.replaceAll('\\', '/').trim();
      if (normalized.isEmpty ||
          normalized.startsWith('/') ||
          normalized.startsWith('__MACOSX/')) {
        continue;
      }

      final List<String> segments = normalized
          .split('/')
          .where((s) => s.isNotEmpty)
          .toList();
      if (segments.isEmpty || segments.contains('..')) continue;

      final String rawFileName = segments.last;
      if (rawFileName.startsWith('.')) continue;

      final String lowerName = rawFileName.toLowerCase();
      final bool isMeta = lowerName == StorageService.metadataFileName;
      final String ext = p
          .extension(lowerName)
          .replaceFirst('.', '')
          .toLowerCase();
      final bool isSupportedDoc = StorageService.supportedExtensions.contains(
        ext,
      );

      if (!isMeta && !isSupportedDoc) continue;

      final String folderSlug = segments.length >= 2
          ? _sanitizeFolderSlug(segments.first)
          : fallbackFolder;

      final Directory targetModuleDir = Directory(
        p.join(modulesDir.path, folderSlug),
      );
      if (!await targetModuleDir.exists()) {
        await targetModuleDir.create(recursive: true);
      }

      final List<int> data = entry.content as List<int>;
      final File targetFile = File(p.join(targetModuleDir.path, rawFileName));

      if (isMeta) {
        if (!await targetFile.exists()) {
          await targetFile.writeAsBytes(data, flush: true);
        }
        final String? parsedName = _extractModuleNameFromMetaBytes(data);
        restoredDisplayNames[folderSlug] =
            parsedName ?? _humanizeSlug(folderSlug);
      } else {
        restoredDisplayNames.putIfAbsent(
          folderSlug,
          () => _humanizeSlug(folderSlug),
        );
        if (await targetFile.exists()) {
          skippedFiles++;
        } else {
          await targetFile.writeAsBytes(data, flush: true);
          restoredFiles++;
        }
      }
    }

    if (restoredDisplayNames.isEmpty) {
      throw const FormatException(
        'El archivo .zip no contiene módulos ni documentos .pdf / .txt válidos.',
      );
    }

    // Aseguramos que cada carpeta restaurada tenga un module.json válido.
    for (final MapEntry<String, String> item in restoredDisplayNames.entries) {
      final File metaFile = File(
        p.join(modulesDir.path, item.key, StorageService.metadataFileName),
      );
      if (!await metaFile.exists()) {
        const JsonEncoder encoder = JsonEncoder.withIndent('  ');
        await metaFile.writeAsString(
          encoder.convert({
            'name': item.value,
            'iconKey': 'folder',
            'updatedAt': DateTime.now().toIso8601String(),
          }),
          flush: true,
        );
      }
    }

    return ImportBackupResult(
      restoredModuleNames: restoredDisplayNames.values.toList(),
      restoredFilesCount: restoredFiles,
      skippedFilesCount: skippedFiles,
    );
  }

  String? _extractModuleNameFromMetaBytes(List<int> bytes) {
    try {
      final dynamic decoded = jsonDecode(
        utf8.decode(bytes, allowMalformed: true),
      );
      if (decoded is Map<String, dynamic>) {
        final String? name = decoded['name'] as String?;
        if (name != null && name.trim().isNotEmpty) {
          return name.trim();
        }
      }
    } catch (_) {}
    return null;
  }

  String _sanitizeFolderSlug(String raw) {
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
    for (final String ch in raw.toLowerCase().split('')) {
      buffer.write(replacements[ch] ?? ch);
    }
    final String cleaned = buffer
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'modulo_restaurado' : cleaned;
  }

  String _humanizeSlug(String slug) {
    final List<String> parts = slug
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (parts.isEmpty) return slug;
    return parts
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  Future<int> _addDirectoryToArchive({
    required Archive archive,
    required Directory directory,
    required String rootFolderName,
  }) async {
    if (!await directory.exists()) return 0;
    int count = 0;

    await for (final FileSystemEntity entity in directory.list(
      recursive: true,
    )) {
      if (entity is! File) continue;
      final String relativePath = p.relative(entity.path, from: directory.path);
      final String normalizedRelative = relativePath.replaceAll('\\', '/');
      final String archiveEntryName = '$rootFolderName/$normalizedRelative';

      final Uint8List bytes = await entity.readAsBytes();
      archive.addFile(ArchiveFile(archiveEntryName, bytes.length, bytes));
      count++;
    }

    // Si la carpeta está vacía, creamos una nota mínima para que el ZIP sea válido.
    if (count == 0) {
      final List<int> emptyNote = 'Carpeta de módulo vacía.\n'.codeUnits;
      archive.addFile(
        ArchiveFile('$rootFolderName/LEEME.txt', emptyNote.length, emptyNote),
      );
    }

    return count;
  }

  Future<ExportResult> _writeArchive({
    required Archive archive,
    required String zipFileName,
    required int fileCount,
    required String scopeLabel,
  }) async {
    final Directory exportsDir = await storageService.getExportsDirectory();
    final String outputPath = p.join(exportsDir.path, zipFileName);

    final List<int> encodedBytes = ZipEncoder().encode(archive);
    final File zipFile = File(outputPath);
    await zipFile.writeAsBytes(encodedBytes, flush: true);

    final FileStat stat = await zipFile.stat();
    return ExportResult(
      zipFilePath: outputPath,
      zipFileName: zipFileName,
      sizeBytes: stat.size,
      fileCount: fileCount,
      scopeLabel: scopeLabel,
      createdAt: stat.modified,
    );
  }

  String _timestamp() {
    final DateTime now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}
