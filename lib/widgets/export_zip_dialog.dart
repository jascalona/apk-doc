import 'dart:typed_data';

import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/services/export_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Abre el flujo completo para exportar uno o todos los módulos a un archivo `.zip`.
Future<void> showExportZipDialog({
  required BuildContext context,
  required ExportService exportService,
  required List<DocModule> modules,
  DocModule? preselectedModule,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ExportZipDialog(
      exportService: exportService,
      modules: modules,
      preselectedModule: preselectedModule,
    ),
  );
}

class _ExportZipDialog extends StatefulWidget {
  final ExportService exportService;
  final List<DocModule> modules;
  final DocModule? preselectedModule;

  const _ExportZipDialog({
    required this.exportService,
    required this.modules,
    this.preselectedModule,
  });

  @override
  State<_ExportZipDialog> createState() => _ExportZipDialogState();
}

class _ExportZipDialogState extends State<_ExportZipDialog> {
  // null significa "Exportar todos los módulos".
  String? _selectedFolderName;
  bool _isExporting = false;
  ExportResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedFolderName = widget.preselectedModule?.folderName;
  }

  Future<void> _runExport() async {
    setState(() {
      _isExporting = true;
      _error = null;
    });

    try {
      ExportResult result;
      if (_selectedFolderName == null) {
        result = await widget.exportService.exportAllModulesToZip(
          widget.modules,
        );
      } else {
        final DocModule module = widget.modules.firstWhere(
          (m) => m.folderName == _selectedFolderName,
        );
        result = await widget.exportService.exportModuleToZip(module);
      }

      if (!mounted) return;
      setState(() {
        _result = result;
        _isExporting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo generar el archivo ZIP: $e';
        _isExporting = false;
      });
    }
  }

  Future<void> _saveCopyToDevice(ExportResult result) async {
    try {
      final Uri? savedUri = await widget.exportService.saveZipToUserLocation(
        result,
      );
      if (!mounted) return;
      if (savedUri != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ZIP guardado correctamente: ${result.zipFileName}')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar copia: $e')),
      );
    }
  }

  Future<void> _shareZip(ExportResult result) async {
    try {
      await widget.exportService.shareZipFile(result);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo compartir el archivo: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_result != null) {
      final ExportResult result = _result!;
      return AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: AppColors.primary),
            SizedBox(width: 10),
            Expanded(child: Text('Respaldo .ZIP listo')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cardWhite,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.surfaceSoft),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.zipFileName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Alcance: ${result.scopeLabel}\n'
                      'Archivos comprimidos: ${result.fileCount}\n'
                      'Tamaño: ${result.formattedSize}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Guardado internamente en:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                result.zipFilePath,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _saveCopyToDevice(result),
                  icon: const Icon(Icons.save_alt_rounded),
                  label: const Text('Guardar en Descargas / Carpeta'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _shareZip(result),
                  icon: const Icon(Icons.share_rounded),
                  label: const Text('Compartir .ZIP'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      );
    }

    final int totalFiles = widget.modules.fold<int>(
      0,
      (sum, m) => sum + m.fileCount,
    );

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.folder_zip_rounded, color: AppColors.primary),
          SizedBox(width: 10),
          Expanded(child: Text('Exportar respaldo .ZIP')),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Selecciona qué directorio deseas comprimir en un archivo .zip:',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              _ExportScopeOption(
                title: 'Todos los módulos',
                subtitle:
                    '${widget.modules.length} carpetas • $totalFiles documentos',
                icon: Icons.inventory_2_rounded,
                selected: _selectedFolderName == null,
                onTap: () => setState(() => _selectedFolderName = null),
              ),
              const SizedBox(height: 8),
              ...widget.modules.map(
                (module) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ExportScopeOption(
                    title: module.name,
                    subtitle:
                        '${module.fileCount} ${module.fileCount == 1 ? 'documento' : 'documentos'} • /${module.folderName}',
                    icon: module.icon,
                    selected: _selectedFolderName == module.folderName,
                    onTap: () =>
                        setState(() => _selectedFolderName = module.folderName),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFC94A4A),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: (_isExporting || widget.modules.isEmpty)
              ? null
              : _runExport,
          icon: _isExporting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.archive_rounded, size: 18),
          label: Text(_isExporting ? 'Comprimiendo...' : 'Generar .ZIP'),
        ),
      ],
    );
  }
}

class _ExportScopeOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ExportScopeOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.surfaceSoft : AppColors.cardWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.surfaceSoft,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected ? AppColors.primary : AppColors.accent,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal para visualizar, restaurar, guardar, compartir o eliminar respaldos `.zip` ya creados.
Future<bool?> showExportHistorySheet({
  required BuildContext context,
  required ExportService exportService,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.background,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 620),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ExportHistorySheet(exportService: exportService),
  );
}

/// Diálogo dedicado para **Importar / Restaurar un respaldo `.zip`**
/// (ya sea eligiendo un archivo `.zip` del dispositivo o restaurando uno local).
Future<ImportBackupResult?> showImportZipDialog({
  required BuildContext context,
  required ExportService exportService,
}) {
  return showDialog<ImportBackupResult>(
    context: context,
    builder: (_) => _ImportZipDialog(exportService: exportService),
  );
}

class _ImportZipDialog extends StatefulWidget {
  final ExportService exportService;

  const _ImportZipDialog({required this.exportService});

  @override
  State<_ImportZipDialog> createState() => _ImportZipDialogState();
}

class _ImportZipDialogState extends State<_ImportZipDialog> {
  List<ExportResult> _localExports = [];
  bool _loadingExports = true;
  bool _restoring = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLocalExports();
  }

  Future<void> _loadLocalExports() async {
    final List<ExportResult> list = await widget.exportService
        .listExistingExports();
    if (!mounted) return;
    setState(() {
      _localExports = list;
      _loadingExports = false;
    });
  }

  Future<void> _pickAndRestoreFromDevice() async {
    if (_restoring) return;
    setState(() {
      _restoring = true;
      _error = null;
    });

    try {
      final PlatformFile? picked = await FilePicker.pickFile(
        dialogTitle: 'Seleccionar respaldo .ZIP',
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (picked == null) {
        if (mounted) setState(() => _restoring = false);
        return;
      }

      final Uint8List bytes = await picked.readAsBytes();
      final ImportBackupResult result = await widget.exportService
          .importZipBackupBytes(zipBytes: bytes, zipFileName: picked.name);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _error = '$e'.replaceFirst('FormatException: ', '');
      });
    }
  }

  Future<void> _restoreLocalExport(ExportResult item) async {
    if (_restoring) return;
    setState(() {
      _restoring = true;
      _error = null;
    });

    try {
      final ImportBackupResult result = await widget.exportService
          .importZipBackupFromFile(item.zipFilePath);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _error = '$e'.replaceFirst('FormatException: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.restore_page_rounded, color: AppColors.primary),
          SizedBox(width: 10),
          Expanded(child: Text('Importar respaldo .ZIP')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Restaura módulos eliminados o importa un respaldo .zip desde otro dispositivo. Los archivos existentes no se sobrescribirán.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _restoring ? null : _pickAndRestoreFromDevice,
                    icon: _restoring
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.upload_file_rounded, size: 19),
                    label: Text(
                      _restoring
                          ? 'Restaurando respaldo...'
                          : 'Seleccionar .ZIP del dispositivo',
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Respaldos locales disponibles:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                if (_loadingExports)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_localExports.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cardWhite,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.surfaceSoft),
                    ),
                    child: const Text(
                      'No hay archivos .zip guardados en la carpeta local /exports.\n'
                      'Usa el botón de arriba para buscar un .zip en Descargas o almacenamiento.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                else
                  ..._localExports.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: AppColors.cardWhite,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: _restoring
                              ? null
                              : () => _restoreLocalExport(item),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.surfaceSoft),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.folder_zip_rounded,
                                    color: AppColors.primary,
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.zipFileName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        item.formattedSize,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    'Restaurar',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFC94A4A),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _restoring ? null : () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

class _ExportHistorySheet extends StatefulWidget {
  final ExportService exportService;

  const _ExportHistorySheet({required this.exportService});

  @override
  State<_ExportHistorySheet> createState() => _ExportHistorySheetState();
}

class _ExportHistorySheetState extends State<_ExportHistorySheet> {
  List<ExportResult> _exports = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final List<ExportResult> list = await widget.exportService
        .listExistingExports();
    if (!mounted) return;
    setState(() {
      _exports = list;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Respaldos .ZIP generados',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_exports.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.cardWhite,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.surfaceSoft),
                ),
                child: const Text(
                  'Todavía no has generado ningún respaldo .zip.\n'
                  'Usa "Exportar datos (.zip)" en el menú lateral para respaldar tus módulos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.5,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _exports.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final ExportResult item = _exports[index];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.cardWhite,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.surfaceSoft),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.folder_zip_rounded,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.zipFileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  item.formattedSize,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Restaurar módulo(s)',
                            icon: const Icon(
                              Icons.restore_rounded,
                              color: AppColors.primary,
                              size: 20,
                            ),
                            onPressed: () async {
                              try {
                                final ImportBackupResult restored =
                                    await widget.exportService
                                        .importZipBackupFromFile(
                                          item.zipFilePath,
                                        );
                                if (!context.mounted) return;
                                Navigator.of(context).pop(true);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Restaurado: ${restored.restoredModuleNames.join(', ')} (${restored.restoredFilesCount} archivos)',
                                    ),
                                  ),
                                );
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Error al restaurar: $e'),
                                  ),
                                );
                              }
                            },
                          ),
                          IconButton(
                            tooltip: 'Guardar en dispositivo',
                            icon: const Icon(
                              Icons.save_alt_rounded,
                              color: AppColors.primary,
                              size: 20,
                            ),
                            onPressed: () async {
                              final Uri? uri = await widget.exportService
                                  .saveZipToUserLocation(item);
                              if (!context.mounted) return;
                              if (uri != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Guardado: ${item.zipFileName}',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                          IconButton(
                            tooltip: 'Compartir',
                            icon: const Icon(
                              Icons.share_rounded,
                              color: AppColors.primary,
                              size: 20,
                            ),
                            onPressed: () =>
                                widget.exportService.shareZipFile(item),
                          ),
                          IconButton(
                            tooltip: 'Eliminar',
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Color(0xFFC94A4A),
                              size: 20,
                            ),
                            onPressed: () async {
                              await widget.exportService.deleteExport(
                                item.zipFilePath,
                              );
                              await _load();
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
