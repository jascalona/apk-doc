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
