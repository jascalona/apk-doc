import 'dart:io';
import 'dart:typed_data';

import 'package:apk_doc/models/document_file_model.dart';
import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/pages/excel_editor_page.dart';
import 'package:apk_doc/pages/image_viewer_page.dart';
import 'package:apk_doc/pages/pdf_viewer_page.dart';
import 'package:apk_doc/pages/txt_viewer_page.dart';
import 'package:apk_doc/pages/word_editor_page.dart';
import 'package:apk_doc/services/export_service.dart';
import 'package:apk_doc/services/office_codec_service.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:apk_doc/widgets/double_confirm_delete_dialog.dart';
import 'package:apk_doc/widgets/export_zip_dialog.dart';
import 'package:apk_doc/widgets/responsive_layout.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

enum DocumentViewMode { list, canvas }

enum DocumentTypeFilter { all, pdf, image, excel, word, txt }

/// Pantalla interior de un módulo seleccionado.
/// Soporta PDF, Excel (`.xlsx`, `.xls`, `.csv`), Word (`.docx`, `.doc`),
/// Imágenes (`.jpg`, `.png`, `.webp`, `.heic`, etc.) y Notas `.txt`
/// en formato **Lista** o **Canvas (Cuadrícula visual)**, además de creación
/// y edición directa de hojas Excel y documentos Word tipo PC.
class ModuleDetailPage extends StatefulWidget {
  final DocModule module;
  final StorageService storageService;
  final ExportService exportService;

  final VoidCallback? onBackToModules;
  final VoidCallback? onToggleSidebar;
  final bool isSidebarOpen;
  final VoidCallback? onDocumentsChanged;

  const ModuleDetailPage({
    super.key,
    required this.module,
    required this.storageService,
    required this.exportService,
    this.onBackToModules,
    this.onToggleSidebar,
    this.isSidebarOpen = true,
    this.onDocumentsChanged,
  });

  @override
  State<ModuleDetailPage> createState() => _ModuleDetailPageState();
}

class _ModuleDetailPageState extends State<ModuleDetailPage> {
  late DocModule _module;
  List<DocumentFile> _documents = [];
  bool _loading = true;
  bool _showSearch = false;
  String _searchQuery = '';
  DocumentViewMode _viewMode = DocumentViewMode.canvas;
  DocumentTypeFilter _filter = DocumentTypeFilter.all;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _module = widget.module;
    _loadDocuments();
  }

  @override
  void didUpdateWidget(covariant ModuleDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.module.directoryPath != widget.module.directoryPath) {
      _module = widget.module;
      _searchQuery = '';
      _searchController.clear();
      _showSearch = false;
      _filter = DocumentTypeFilter.all;
      _loadDocuments();
    } else if (oldWidget.module.name != widget.module.name ||
        oldWidget.module.iconKey != widget.module.iconKey) {
      _module = widget.module;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDocuments({bool notifyParent = false}) async {
    setState(() => _loading = true);
    final List<DocumentFile> docs = await widget.storageService.loadDocuments(
      _module,
    );
    if (!mounted) return;
    setState(() {
      _documents = docs;
      _module = DocModule(
        folderName: _module.folderName,
        directoryPath: _module.directoryPath,
        name: _module.name,
        iconKey: _module.iconKey,
        fileCount: docs.length,
        updatedAt: _module.updatedAt,
      );
      _loading = false;
    });
    if (notifyParent) {
      widget.onDocumentsChanged?.call();
    }
  }

  List<DocumentFile> get _filteredDocuments {
    return _documents.where((doc) {
      switch (_filter) {
        case DocumentTypeFilter.pdf:
          if (!doc.isPdf) return false;
        case DocumentTypeFilter.image:
          if (!doc.isImage) return false;
        case DocumentTypeFilter.excel:
          if (!doc.isExcel) return false;
        case DocumentTypeFilter.word:
          if (!doc.isWord) return false;
        case DocumentTypeFilter.txt:
          if (!doc.isTxt) return false;
        case DocumentTypeFilter.all:
          break;
      }
      if (_searchQuery.isNotEmpty) {
        return doc.name.toLowerCase().contains(_searchQuery.toLowerCase());
      }
      return true;
    }).toList();
  }

  Future<void> _importFilesFromDevice() async {
    try {
      final List<PlatformFile> pickedFiles = await FilePicker.pickFiles(
        dialogTitle: 'Seleccionar PDF, Excel, Word, Fotos o TXT',
        type: FileType.custom,
        allowedExtensions: DocumentExtensions.pickerList,
      );
      if (pickedFiles.isEmpty) return;

      int importedCount = 0;
      for (final PlatformFile picked in pickedFiles) {
        final Uint8List bytes = await picked.readAsBytes();
        await widget.storageService.importDocumentBytes(
          module: _module,
          fileName: picked.name,
          bytes: bytes,
        );
        importedCount++;
      }

      await _loadDocuments(notifyParent: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            importedCount == 1
                ? 'Se importó 1 archivo al módulo'
                : 'Se importaron $importedCount archivos al módulo',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo importar el archivo: $e')),
      );
    }
  }

  Future<void> _openCreateTxtDialog() async {
    final bool? created = await showDialog<bool>(
      context: context,
      builder: (_) => _CreateTxtNoteDialog(
        module: _module,
        storageService: widget.storageService,
      ),
    );

    if (created == true) {
      await _loadDocuments(notifyParent: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nota .TXT creada correctamente')),
      );
    }
  }

  Future<void> _openCreateExcelDialog() async {
    final String? name = await showDialog<String>(
      context: context,
      builder: (_) => const _CreateOfficeFileDialog(
        title: 'Nueva hoja de Excel',
        hintText: 'Ej: presupuesto_repuestos',
        suffixExtension: '.xlsx',
        accentColor: AppColors.excelBadge,
        icon: Icons.table_chart_rounded,
      ),
    );
    if (name == null || name.trim().isEmpty) return;

    final String fileName = name.toLowerCase().endsWith('.xlsx')
        ? name
        : '$name.xlsx';
    final Uint8List bytes = OfficeCodecService.encodeXlsx(
      SpreadsheetWorkbook.createDefault(),
    );
    final DocumentFile createdDoc = await widget.storageService
        .importDocumentBytes(
          module: _module,
          fileName: fileName,
          bytes: bytes,
        );
    await _loadDocuments(notifyParent: true);
    if (!mounted) return;
    await _openDocument(createdDoc);
  }

  Future<void> _openCreateWordDialog() async {
    final String? name = await showDialog<String>(
      context: context,
      builder: (_) => const _CreateOfficeFileDialog(
        title: 'Nuevo documento Word',
        hintText: 'Ej: informe_diagnostico',
        suffixExtension: '.docx',
        accentColor: AppColors.wordBadge,
        icon: Icons.description_rounded,
      ),
    );
    if (name == null || name.trim().isEmpty) return;

    final String cleanTitle = name.replaceAll(
      RegExp(r'\.docx$', caseSensitive: false),
      '',
    );
    final String fileName = '$cleanTitle.docx';
    final Uint8List bytes = OfficeCodecService.encodeDocx(
      WordDocumentData.createDefault(title: cleanTitle),
    );
    final DocumentFile createdDoc = await widget.storageService
        .importDocumentBytes(
          module: _module,
          fileName: fileName,
          bytes: bytes,
        );
    await _loadDocuments(notifyParent: true);
    if (!mounted) return;
    await _openDocument(createdDoc);
  }

  void _showAddDocumentSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Agregar a ${_module.name}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 14),
                _SheetActionCard(
                  icon: Icons.upload_file_rounded,
                  iconColor: AppColors.primary,
                  title: 'Importar archivos del dispositivo',
                  subtitle: 'PDF, Excel, Word, fotos (JPG/PNG/WEBP) o TXT',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _importFilesFromDevice();
                  },
                ),
                const SizedBox(height: 10),
                _SheetActionCard(
                  icon: Icons.table_chart_rounded,
                  iconColor: AppColors.excelBadge,
                  title: 'Crear hoja de Excel (.xlsx)',
                  subtitle: 'Editor de celdas con fórmulas (=SUMA) y hojas',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openCreateExcelDialog();
                  },
                ),
                const SizedBox(height: 10),
                _SheetActionCard(
                  icon: Icons.description_rounded,
                  iconColor: AppColors.wordBadge,
                  title: 'Crear documento Word (.docx)',
                  subtitle: 'Editor en hoja A4 con títulos, estilos y viñetas',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openCreateWordDialog();
                  },
                ),
                const SizedBox(height: 10),
                _SheetActionCard(
                  icon: Icons.edit_note_rounded,
                  iconColor: AppColors.txtBadge,
                  title: 'Crear nota rápida (.txt)',
                  subtitle: 'Apuntes simples de texto sin formato',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openCreateTxtDialog();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openDocument(DocumentFile doc) async {
    bool? changed;
    switch (doc.category) {
      case DocumentCategory.pdf:
        changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => PdfViewerPage(
              document: doc,
              storageService: widget.storageService,
            ),
          ),
        );
      case DocumentCategory.image:
        changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => ImageViewerPage(
              document: doc,
              storageService: widget.storageService,
            ),
          ),
        );
      case DocumentCategory.excel:
        changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => ExcelEditorPage(
              module: _module,
              document: doc,
              storageService: widget.storageService,
            ),
          ),
        );
      case DocumentCategory.word:
        changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => WordEditorPage(
              module: _module,
              document: doc,
              storageService: widget.storageService,
            ),
          ),
        );
      case DocumentCategory.text:
        changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => TxtViewerPage(
              module: _module,
              document: doc,
              storageService: widget.storageService,
            ),
          ),
        );
    }

    if (changed == true) {
      await _loadDocuments(notifyParent: true);
    }
  }

  Future<void> _shareDocument(DocumentFile doc) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(doc.path, mimeType: doc.mimeType)],
        subject: doc.name,
      ),
    );
  }

  Future<void> _confirmDeleteDocument(DocumentFile doc) async {
    final bool confirmed = await showDoubleConfirmDeleteDialog(
      context: context,
      title: 'Eliminar archivo',
      itemName: doc.name,
      stepOneDescription:
          '¿Seguro que deseas eliminar este archivo (${doc.formattedSize}) del módulo "${_module.name}"?',
      stepTwoCheckboxLabel:
          'Confirmo que deseo eliminar permanentemente "${doc.name}"',
    );

    if (confirmed) {
      await widget.storageService.deleteDocument(doc);
      await _loadDocuments(notifyParent: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Archivo eliminado: ${doc.name}')),
      );
    }
  }

  Future<void> _exportThisModule() async {
    await showExportZipDialog(
      context: context,
      exportService: widget.exportService,
      modules: [_module],
      preselectedModule: _module,
    );
  }

  void _handleBack() {
    if (widget.onBackToModules != null) {
      widget.onBackToModules!();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  Color _badgeColorFor(DocumentFile doc) {
    switch (doc.category) {
      case DocumentCategory.pdf:
        return AppColors.pdfBadge;
      case DocumentCategory.excel:
        return AppColors.excelBadge;
      case DocumentCategory.word:
        return AppColors.wordBadge;
      case DocumentCategory.image:
        return AppColors.imageBadge;
      case DocumentCategory.text:
        return AppColors.txtBadge;
    }
  }

  IconData _iconFor(DocumentFile doc) {
    switch (doc.category) {
      case DocumentCategory.pdf:
        return Icons.picture_as_pdf_rounded;
      case DocumentCategory.excel:
        return Icons.table_chart_rounded;
      case DocumentCategory.word:
        return Icons.description_rounded;
      case DocumentCategory.image:
        return Icons.image_rounded;
      case DocumentCategory.text:
        return Icons.article_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<DocumentFile> docs = _filteredDocuments;

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final double hPad = ResponsiveLayout.horizontalPadding(width);
        final bool isWidePane = width >= 660;

        return Scaffold(
          appBar: AppBar(
            leadingWidth: widget.onToggleSidebar != null ? 104 : 56,
            leading: widget.onToggleSidebar != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: widget.isSidebarOpen
                            ? 'Ocultar menú lateral'
                            : 'Mostrar menú lateral',
                        icon: Icon(
                          widget.isSidebarOpen
                              ? Icons.menu_open_rounded
                              : Icons.menu_rounded,
                        ),
                        onPressed: widget.onToggleSidebar,
                      ),
                      IconButton(
                        tooltip: 'Volver a módulos',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: _handleBack,
                      ),
                    ],
                  )
                : IconButton(
                    tooltip: 'Volver a módulos',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: _handleBack,
                  ),
            actions: [
              IconButton(
                tooltip: 'Buscar archivo',
                icon: Icon(
                  _showSearch ? Icons.close_rounded : Icons.search_rounded,
                ),
                onPressed: () {
                  setState(() {
                    _showSearch = !_showSearch;
                    if (!_showSearch) {
                      _searchQuery = '';
                      _searchController.clear();
                    }
                  });
                },
              ),
              IconButton(
                tooltip: 'Exportar módulo (.ZIP)',
                icon: const Icon(Icons.folder_zip_outlined),
                onPressed: _exportThisModule,
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabecera del módulo + accesos rápidos en pantallas anchas
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 12),
                child: Row(
                  children: [
                    Container(
                      width: isWidePane ? 54 : 48,
                      height: isWidePane ? 54 : 48,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        _module.icon,
                        color: Colors.white,
                        size: isWidePane ? 28 : 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _module.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: isWidePane ? 25 : 21,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                              letterSpacing: -0.4,
                            ),
                          ),
                          Text(
                            'Módulos  •  /${_module.folderName}  •  ${_documents.length} ${_documents.length == 1 ? 'archivo' : 'archivos'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isWidePane) ...[
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        tooltip: 'Crear archivo nuevo',
                        onSelected: (value) {
                          if (value == 'excel') _openCreateExcelDialog();
                          if (value == 'word') _openCreateWordDialog();
                          if (value == 'txt') _openCreateTxtDialog();
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'excel',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.table_chart_rounded,
                                  size: 18,
                                  color: AppColors.excelBadge,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Hoja Excel (.xlsx)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'word',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.description_rounded,
                                  size: 18,
                                  color: AppColors.wordBadge,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Documento Word (.docx)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'txt',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.edit_note_rounded,
                                  size: 18,
                                  color: AppColors.primary,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Nota rápida (.txt)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cardWhite,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.accent),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_box_outlined,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Crear',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                              SizedBox(width: 2),
                              Icon(
                                Icons.arrow_drop_down_rounded,
                                size: 20,
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _importFilesFromDevice,
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: const Text('Importar'),
                      ),
                    ],
                  ],
                ),
              ),

              if (_showSearch)
                Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 10),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                      decoration: const InputDecoration(
                        hintText: 'Buscar archivo por nombre...',
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: AppColors.primary,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                ),

              // Barra de filtros por tipo + Switch Lista vs Canvas
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterPill(
                              label: 'Todos (${_documents.length})',
                              selected: _filter == DocumentTypeFilter.all,
                              onTap: () => setState(
                                () => _filter = DocumentTypeFilter.all,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: 'PDF',
                              selected: _filter == DocumentTypeFilter.pdf,
                              onTap: () => setState(
                                () => _filter = DocumentTypeFilter.pdf,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: 'Imágenes',
                              selected: _filter == DocumentTypeFilter.image,
                              onTap: () => setState(
                                () => _filter = DocumentTypeFilter.image,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: 'Excel',
                              selected: _filter == DocumentTypeFilter.excel,
                              onTap: () => setState(
                                () => _filter = DocumentTypeFilter.excel,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: 'Word',
                              selected: _filter == DocumentTypeFilter.word,
                              onTap: () => setState(
                                () => _filter = DocumentTypeFilter.word,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: 'TXT',
                              selected: _filter == DocumentTypeFilter.txt,
                              onTap: () => setState(
                                () => _filter = DocumentTypeFilter.txt,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: AppColors.cardWhite,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.surfaceSoft),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ViewToggleButton(
                            icon: Icons.view_list_rounded,
                            tooltip: 'Vista Lista',
                            selected: _viewMode == DocumentViewMode.list,
                            onTap: () => setState(
                              () => _viewMode = DocumentViewMode.list,
                            ),
                          ),
                          _ViewToggleButton(
                            icon: Icons.grid_view_rounded,
                            tooltip: 'Vista Canvas',
                            selected: _viewMode == DocumentViewMode.canvas,
                            onTap: () => setState(
                              () => _viewMode = DocumentViewMode.canvas,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : docs.isEmpty
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: () => _loadDocuments(notifyParent: true),
                        child: _viewMode == DocumentViewMode.list
                            ? _buildResponsiveListView(docs, width, hPad)
                            : _buildResponsiveCanvasView(docs, width, hPad),
                      ),
              ),
            ],
          ),
          floatingActionButton: isWidePane
              ? null
              : FloatingActionButton.extended(
                  onPressed: _showAddDocumentSheet,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Agregar archivo'),
                ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    final bool hasFilter =
        _searchQuery.isNotEmpty || _filter != DocumentTypeFilter.all;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(
              color: AppColors.cardWhite,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.surfaceSoft),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.description_outlined,
                    size: 32,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  hasFilter
                      ? 'Sin coincidencias'
                      : 'Este módulo aún no tiene documentos',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  hasFilter
                      ? 'Prueba limpiar el filtro o cambiar tu búsqueda.'
                      : 'Importa PDFs, fotos, Excel o Word, o crea una hoja de cálculo o documento Word directamente aquí.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (!hasFilter) ...[
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _importFilesFromDevice,
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: const Text('Importar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openCreateExcelDialog,
                        icon: const Icon(Icons.table_chart_rounded, size: 18),
                        label: const Text('Excel'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openCreateWordDialog,
                        icon: const Icon(Icons.description_rounded, size: 18),
                        label: const Text('Word'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveListView(
    List<DocumentFile> docs,
    double width,
    double hPad,
  ) {
    if (width >= 700) {
      return GridView.builder(
        padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 32),
        itemCount: docs.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 12,
          mainAxisExtent: 82,
        ),
        itemBuilder: (context, index) => _buildListCard(docs[index]),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 96),
      itemCount: docs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _buildListCard(docs[index]),
    );
  }

  Widget _buildListCard(DocumentFile doc) {
    final Color badgeColor = _badgeColorFor(doc);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.surfaceSoft),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openDocument(doc),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                if (doc.isImage)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(doc.path),
                      width: 46,
                      height: 46,
                      fit: BoxFit.cover,
                      cacheWidth: 160,
                      errorBuilder: (_, _, _) => Container(
                        width: 46,
                        height: 46,
                        color: badgeColor.withValues(alpha: 0.14),
                        child: Icon(
                          Icons.image_rounded,
                          color: badgeColor,
                          size: 24,
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(_iconFor(doc), color: badgeColor, size: 24),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doc.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _ExtensionBadge(
                            label: doc.badgeLabel,
                            color: badgeColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${doc.formattedSize}  •  ${_formatDate(doc.modifiedAt)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Eliminar archivo',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFC94A4A),
                    size: 21,
                  ),
                  onPressed: () => _confirmDeleteDocument(doc),
                ),
                _buildDocPopupMenu(doc),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveCanvasView(
    List<DocumentFile> docs,
    double width,
    double hPad,
  ) {
    final int columns = ResponsiveLayout.gridColumnsForWidth(
      width - (hPad * 2),
      minItemWidth: 180,
      minColumns: 2,
      maxColumns: 5,
    );

    return GridView.builder(
      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 96),
      itemCount: docs.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 0.78,
      ),
      itemBuilder: (context, index) {
        final DocumentFile doc = docs[index];
        final Color badgeColor = _badgeColorFor(doc);

        return Container(
          decoration: BoxDecoration(
            color: AppColors.cardWhite,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.surfaceSoft),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.06),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openDocument(doc),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.surfaceSoft.withValues(alpha: 0.9),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _buildCanvasPreview(doc, badgeColor),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: _ExtensionBadge(
                                label: doc.badgeLabel,
                                color: badgeColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                doc.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: AppColors.textPrimary,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${doc.formattedSize} • ${_formatDate(doc.modifiedAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Eliminar archivo',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: Color(0xFFC94A4A),
                          ),
                          onPressed: () => _confirmDeleteDocument(doc),
                        ),
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: _buildDocPopupMenu(doc, compact: true),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCanvasPreview(DocumentFile doc, Color badgeColor) {
    switch (doc.category) {
      case DocumentCategory.image:
        return Image.file(
          File(doc.path),
          fit: BoxFit.cover,
          cacheWidth: 360,
          errorBuilder: (_, _, _) => _StylizedDocPreview(
            icon: Icons.image_rounded,
            color: badgeColor,
          ),
        );
      case DocumentCategory.text:
        return Padding(
          padding: const EdgeInsets.all(10),
          child: _TxtCanvasPreview(preview: doc.textPreview ?? ''),
        );
      case DocumentCategory.excel:
        return _StylizedDocPreview(
          icon: Icons.table_chart_rounded,
          color: badgeColor,
        );
      case DocumentCategory.word:
        return _StylizedDocPreview(
          icon: Icons.description_rounded,
          color: badgeColor,
        );
      case DocumentCategory.pdf:
        return _StylizedDocPreview(
          icon: Icons.picture_as_pdf_rounded,
          color: badgeColor,
        );
    }
  }

  PopupMenuButton<String> _buildDocPopupMenu(
    DocumentFile doc, {
    bool compact = false,
  }) {
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      icon: Icon(
        Icons.more_vert_rounded,
        size: compact ? 18 : 22,
        color: AppColors.textSecondary,
      ),
      onSelected: (value) {
        if (value == 'open') _openDocument(doc);
        if (value == 'share') _shareDocument(doc);
        if (value == 'delete') _confirmDeleteDocument(doc);
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: 'open',
          child: Row(
            children: [
              Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              SizedBox(width: 10),
              Text('Abrir / Editar'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'share',
          child: Row(
            children: [
              Icon(Icons.share_rounded, size: 18, color: AppColors.primary),
              SizedBox(width: 10),
              Text('Compartir'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 18, color: Color(0xFFC94A4A)),
              SizedBox(width: 10),
              Text('Eliminar', style: TextStyle(color: Color(0xFFC94A4A))),
            ],
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    const List<String> months = [
      'Ene',
      'Feb',
      'Mar',
      'Abr',
      'May',
      'Jun',
      'Jul',
      'Ago',
      'Sep',
      'Oct',
      'Nov',
      'Dic',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }
}

class _CreateOfficeFileDialog extends StatefulWidget {
  final String title;
  final String hintText;
  final String suffixExtension;
  final Color accentColor;
  final IconData icon;

  const _CreateOfficeFileDialog({
    required this.title,
    required this.hintText,
    required this.suffixExtension,
    required this.accentColor,
    required this.icon,
  });

  @override
  State<_CreateOfficeFileDialog> createState() =>
      _CreateOfficeFileDialogState();
}

class _CreateOfficeFileDialogState extends State<_CreateOfficeFileDialog> {
  final TextEditingController _nameController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final String clean = _nameController.text.trim();
    if (clean.isEmpty) {
      setState(() => _errorText = 'Escribe un nombre para el archivo');
      return;
    }
    Navigator.of(context).pop(clean);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: widget.accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(widget.icon, color: widget.accentColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(widget.title)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
            controller: _nameController,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_errorText != null) setState(() => _errorText = null);
            },
            decoration: InputDecoration(
              labelText: 'Nombre del archivo',
              hintText: widget.hintText,
              suffixText: widget.suffixExtension,
              errorText: _errorText,
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: widget.accentColor),
          onPressed: _submit,
          child: const Text('Crear y abrir'),
        ),
      ],
    );
  }
}

class _CreateTxtNoteDialog extends StatefulWidget {
  final DocModule module;
  final StorageService storageService;

  const _CreateTxtNoteDialog({
    required this.module,
    required this.storageService,
  });

  @override
  State<_CreateTxtNoteDialog> createState() => _CreateTxtNoteDialogState();
}

class _CreateTxtNoteDialogState extends State<_CreateTxtNoteDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  bool _saving = false;
  String? _errorText;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final String title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _errorText = 'Escribe un nombre para el archivo');
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      await widget.storageService.createOrUpdateTextDocument(
        module: widget.module,
        fileName: title,
        content: _bodyController.text,
        overwrite: false,
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = 'Error al guardar: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.note_add_rounded, color: AppColors.primary),
          SizedBox(width: 10),
          Expanded(child: Text('Nueva nota .TXT')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _titleController,
                  autofocus: true,
                  onChanged: (_) {
                    if (_errorText != null) {
                      setState(() => _errorText = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Nombre del archivo',
                    hintText: 'Ej: codigos_error_inverter',
                    suffixText: '.txt',
                    errorText: _errorText,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _bodyController,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Contenido de la guía / nota',
                    alignLabelWithHint: true,
                    hintText: 'Escribe procedimientos, voltajes o pasos...',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Guardando...' : 'Guardar .TXT'),
        ),
      ],
    );
  }
}

class _StylizedDocPreview extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _StylizedDocPreview({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: color, size: 30),
          ),
          const SizedBox(height: 10),
          Container(
            width: 68,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.surfaceSoft,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 5),
          Container(
            width: 48,
            height: 4,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}

class _TxtCanvasPreview extends StatelessWidget {
  final String preview;

  const _TxtCanvasPreview({required this.preview});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Text(
        preview.isEmpty ? 'Nota de texto vacía...' : preview,
        maxLines: 6,
        overflow: TextOverflow.fade,
        style: const TextStyle(
          fontSize: 10.5,
          height: 1.4,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _ExtensionBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _ExtensionBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : AppColors.cardWhite,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.surfaceSoft,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewToggleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  const _ViewToggleButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SheetActionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SheetActionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardWhite,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.surfaceSoft),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.accent),
            ],
          ),
        ),
      ),
    );
  }
}
