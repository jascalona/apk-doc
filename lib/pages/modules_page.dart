import 'dart:io';

import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/pages/module_detail_page.dart';
import 'package:apk_doc/services/export_service.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:apk_doc/widgets/app_sidebar.dart';
import 'package:apk_doc/widgets/double_confirm_delete_dialog.dart';
import 'package:apk_doc/widgets/export_zip_dialog.dart';
import 'package:apk_doc/widgets/folder_card.dart';
import 'package:apk_doc/widgets/responsive_layout.dart';
import 'package:material_ui/material_ui.dart';

enum ModulesViewMode { list, canvas }

/// Pantalla principal responsiva de ApkDoc.
/// - En teléfonos y tablets en vertical: menú lateral tipo `Drawer` + navegación por rutas.
/// - En tablets 11" 2.5K en horizontal (Xiaomi Pad 2): Sidebar fijo a la izquierda +
///   panel de trabajo a la derecha (inicio de módulos o documentos del módulo elegido).
class ModulesPage extends StatefulWidget {
  final StorageService storageService;
  final ExportService exportService;

  const ModulesPage({
    super.key,
    required this.storageService,
    required this.exportService,
  });

  @override
  State<ModulesPage> createState() => _ModulesPageState();
}

class _ModulesPageState extends State<ModulesPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();

  List<DocModule> _modules = [];
  DocModule? _selectedModule;
  String _rootPath = '';
  bool _loading = true;
  bool _showSearch = false;
  bool _isSidebarExpanded = true;
  String _searchQuery = '';
  ModulesViewMode _viewMode = ModulesViewMode.canvas;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() => _loading = true);
    }
    final Directory rootDir = await widget.storageService.getRootDirectory();
    final List<DocModule> modules = await widget.storageService.loadModules();
    if (!mounted) return;

    DocModule? updatedSelection;
    if (_selectedModule != null) {
      for (final DocModule item in modules) {
        if (item.folderName == _selectedModule!.folderName) {
          updatedSelection = item;
          break;
        }
      }
    }

    setState(() {
      _rootPath = rootDir.path;
      _modules = modules;
      _selectedModule = updatedSelection;
      _loading = false;
    });
  }

  int get _totalFilesCount =>
      _modules.fold<int>(0, (sum, module) => sum + module.fileCount);

  List<DocModule> get _filteredModules {
    if (_searchQuery.isEmpty) return _modules;
    final String q = _searchQuery.toLowerCase();
    return _modules
        .where(
          (m) =>
              m.name.toLowerCase().contains(q) ||
              m.folderName.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<void> _openModuleDialog({DocModule? existingModule}) async {
    final bool isEditing = existingModule != null;
    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ModuleFormDialog(
        storageService: widget.storageService,
        existingModule: existingModule,
      ),
    );

    if (saved == true) {
      await _loadData(showSpinner: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEditing
                ? 'Módulo actualizado correctamente'
                : 'Carpeta de módulo creada en el dispositivo',
          ),
        ),
      );
    }
  }

  Future<void> _confirmDeleteModule(DocModule module) async {
    final bool confirmed = await showDoubleConfirmDeleteDialog(
      context: context,
      title: 'Eliminar módulo completo',
      itemName: '${module.name} (${module.fileCount} archivos)',
      stepOneDescription:
          'Se eliminará la carpeta "/${module.folderName}" y todos los documentos que contiene en el dispositivo.',
      stepTwoCheckboxLabel:
          'Confirmo que deseo borrar el módulo "${module.name}" y todos sus archivos',
    );

    if (confirmed) {
      await widget.storageService.deleteModule(module);
      if (_selectedModule?.folderName == module.folderName) {
        _selectedModule = null;
      }
      await _loadData(showSpinner: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Módulo eliminado: ${module.name}')),
      );
    }
  }

  Future<void> _openModule(DocModule module, {required bool isDocked}) async {
    setState(() => _selectedModule = module);
  }

  Future<void> _openExportZipDialog({DocModule? preselectedModule}) async {
    await showExportZipDialog(
      context: context,
      exportService: widget.exportService,
      modules: _modules,
      preselectedModule: preselectedModule,
    );
  }

  Future<void> _openImportZipDialog() async {
    final ImportBackupResult? result = await showImportZipDialog(
      context: context,
      exportService: widget.exportService,
    );
    if (result == null) return;

    await _loadData(showSpinner: false);
    if (!mounted) return;
    final String modulesList = result.restoredModuleNames.join(', ');
    final String skippedInfo = result.skippedFilesCount > 0
        ? ' (${result.skippedFilesCount} ya existían)'
        : '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Restaurado: $modulesList • ${result.restoredFilesCount} archivos$skippedInfo',
        ),
      ),
    );
  }

  Future<void> _openExportHistory() async {
    final bool? restored = await showExportHistorySheet(
      context: context,
      exportService: widget.exportService,
    );
    if (restored == true) {
      await _loadData(showSpinner: false);
    }
  }

  Future<void> _showStorageInfoDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.sd_storage_rounded, color: AppColors.primary),
            SizedBox(width: 10),
            Expanded(child: Text('Almacenamiento real')),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cada módulo que creas genera una carpeta física real dentro de esta ruta:',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.cardWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.surfaceSoft),
                ),
                child: SelectableText(
                  '$_rootPath/modulos',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Los respaldos comprimidos (.zip) se guardan en la subcarpeta /exports y también puedes guardarlos en Descargas o compartirlos.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await widget.storageService.installDefaultGuideModule();
              await _loadData(showSpinner: false);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Módulo "Guía de Uso" (PDF) disponible'),
                ),
              );
            },
            icon: const Icon(Icons.menu_book_rounded, size: 18),
            label: const Text('Restaurar Guía PDF'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  AppSidebar _buildSidebar({required bool isDocked}) {
    return AppSidebar(
      isDocked: isDocked,
      modules: _modules,
      activeModuleFolder: _selectedModule?.folderName,
      totalFilesCount: _totalFilesCount,
      storageRootPath: _rootPath,
      onSelectHome: () => setState(() => _selectedModule = null),
      onSelectModule: (module) => _openModule(module, isDocked: isDocked),
      onCreateModule: () => _openModuleDialog(),
      onExportZip: () => _openExportZipDialog(),
      onImportZip: _openImportZipDialog,
      onViewExportHistory: _openExportHistory,
      onShowStorageInfo: _showStorageInfoDialog,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedModule == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedModule != null) {
          setState(() => _selectedModule = null);
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool isDocked = ResponsiveLayout.useDockedSidebar(
            constraints.maxWidth,
          );
          final bool showDockedSidebar = isDocked && _isSidebarExpanded;

          final Widget activeContent = _selectedModule != null
              ? ModuleDetailPage(
                  key: ValueKey(_selectedModule!.folderName),
                  module: _selectedModule!,
                  storageService: widget.storageService,
                  exportService: widget.exportService,
                  onBackToModules: () => setState(() => _selectedModule = null),
                  onToggleSidebar: isDocked
                      ? () => setState(
                          () => _isSidebarExpanded = !_isSidebarExpanded,
                        )
                      : () => _scaffoldKey.currentState?.openDrawer(),
                  isSidebarOpen: showDockedSidebar,
                  onDocumentsChanged: () => _loadData(showSpinner: false),
                )
              : _buildDashboardPane(
                  isDocked: isDocked,
                  isSidebarOpen: showDockedSidebar,
                  availableWidth: showDockedSidebar
                      ? constraints.maxWidth - 280
                      : constraints.maxWidth,
                );

          // Un único Scaffold + Row con clave estable en el área de trabajo:
          // - En tablet horizontal: el Sidebar se oculta/muestra con animación suave (estilo web).
          // - Al rotar entre horizontal y vertical, se conserva el módulo abierto sin recargar.
          return Scaffold(
            key: _scaffoldKey,
            drawer: isDocked ? null : _buildSidebar(isDocked: false),
            body: Row(
              children: [
                if (isDocked)
                  ClipRect(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: showDockedSidebar ? 280 : 0,
                      child: OverflowBox(
                        minWidth: 280,
                        maxWidth: 280,
                        alignment: Alignment.centerLeft,
                        child: showDockedSidebar
                            ? _buildSidebar(isDocked: true)
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                Expanded(
                  key: const ValueKey('main_workspace_pane'),
                  child: activeContent,
                ),
              ],
            ),
            floatingActionButton: _selectedModule == null
                ? FloatingActionButton.extended(
                    onPressed: () => _openModuleDialog(),
                    icon: const Icon(Icons.create_new_folder_rounded),
                    label: const Text('Nuevo módulo'),
                  )
                : null,
          );
        },
      ),
    );
  }

  Widget _buildDashboardPane({
    required bool isDocked,
    required bool isSidebarOpen,
    required double availableWidth,
  }) {
    final List<DocModule> modules = _filteredModules;
    final double hPad = ResponsiveLayout.horizontalPadding(availableWidth);
    final bool isTablet = ResponsiveLayout.isTabletWidth(availableWidth);
    final int gridColumns = ResponsiveLayout.gridColumnsForWidth(
      availableWidth - (hPad * 2),
      minItemWidth: 190,
      minColumns: 2,
      maxColumns: 4,
    );

    return SafeArea(
      left: !isSidebarOpen,
      child: RefreshIndicator(
        onRefresh: () => _loadData(showSpinner: false),
        child: CustomScrollView(
          slivers: [
            // Barra superior limpia con botón menú hamburguesa estilo web
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.cardWhite,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.surfaceSoft),
                      ),
                      child: IconButton(
                        tooltip: isDocked
                            ? (isSidebarOpen
                                  ? 'Ocultar menú lateral'
                                  : 'Mostrar menú lateral')
                            : 'Abrir menú lateral',
                        icon: Icon(
                          isDocked && isSidebarOpen
                              ? Icons.menu_open_rounded
                              : Icons.menu_rounded,
                          color: AppColors.primary,
                        ),
                        onPressed: () {
                          if (isDocked) {
                            setState(
                              () => _isSidebarExpanded = !_isSidebarExpanded,
                            );
                          } else {
                            _scaffoldKey.currentState?.openDrawer();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isDocked ? 'Panel de Módulos' : 'ApkDoc',
                            style: TextStyle(
                              fontSize: isTablet ? 28 : 25,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                              letterSpacing: -0.6,
                              height: 1.08,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isDocked
                                ? 'Centralización de guías PDF y notas técnicas en carpetas'
                                : 'Gestor Documental',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.cardWhite,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.surfaceSoft),
                      ),
                      child: IconButton(
                        tooltip: 'Buscar módulo',
                        icon: Icon(
                          _showSearch
                              ? Icons.close_rounded
                              : Icons.search_rounded,
                          color: AppColors.primary,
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
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: IconButton(
                        tooltip: 'Exportar respaldo .ZIP',
                        icon: const Icon(
                          Icons.folder_zip_rounded,
                          color: AppColors.primary,
                        ),
                        onPressed: () => _openExportZipDialog(),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_showSearch)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 14),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                      decoration: const InputDecoration(
                        hintText: 'Filtrar módulos por nombre...',
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: AppColors.primary,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
              ),

            if (_loading)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (modules.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyModules(),
              )
            else ...[
              // Encabezado "Módulos" + Toggle Lista / Canvas (una sola vista unificada, sin duplicados)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Módulos',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                            Text(
                              '${modules.length} ${modules.length == 1 ? 'carpeta' : 'carpetas'}  •  $_totalFilesCount ${_totalFilesCount == 1 ? 'documento' : 'documentos'}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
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
                            _HomeViewToggle(
                              icon: Icons.view_list_rounded,
                              tooltip: 'Vista Lista',
                              selected: _viewMode == ModulesViewMode.list,
                              onTap: () => setState(
                                () => _viewMode = ModulesViewMode.list,
                              ),
                            ),
                            _HomeViewToggle(
                              icon: Icons.grid_view_rounded,
                              tooltip: 'Vista Canvas',
                              selected: _viewMode == ModulesViewMode.canvas,
                              onTap: () => setState(
                                () => _viewMode = ModulesViewMode.canvas,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (_viewMode == ModulesViewMode.list)
                availableWidth >= 700
                    ? SliverPadding(
                        padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 96),
                        sliver: SliverGrid.builder(
                          itemCount: modules.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 4,
                                mainAxisExtent: 86,
                              ),
                          itemBuilder: (context, index) {
                            final DocModule module = modules[index];
                            return ModuleListTile(
                              module: module,
                              onTap: () =>
                                  _openModule(module, isDocked: isDocked),
                              onExportZip: () => _openExportZipDialog(
                                preselectedModule: module,
                              ),
                              onEdit: () =>
                                  _openModuleDialog(existingModule: module),
                              onDelete: () => _confirmDeleteModule(module),
                            );
                          },
                        ),
                      )
                    : SliverPadding(
                        padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 96),
                        sliver: SliverList.builder(
                          itemCount: modules.length,
                          itemBuilder: (context, index) {
                            final DocModule module = modules[index];
                            return ModuleListTile(
                              module: module,
                              onTap: () =>
                                  _openModule(module, isDocked: isDocked),
                              onExportZip: () => _openExportZipDialog(
                                preselectedModule: module,
                              ),
                              onEdit: () =>
                                  _openModuleDialog(existingModule: module),
                              onDelete: () => _confirmDeleteModule(module),
                            );
                          },
                        ),
                      )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 96),
                  sliver: SliverGrid.builder(
                    itemCount: modules.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: gridColumns,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: 1.05,
                    ),
                    itemBuilder: (context, index) {
                      final DocModule module = modules[index];
                      return FolderCard(
                        module: module,
                        isHighlighted: index == 0,
                        onTap: () => _openModule(module, isDocked: isDocked),
                        onExportZip: () =>
                            _openExportZipDialog(preselectedModule: module),
                        onEdit: () => _openModuleDialog(existingModule: module),
                        onDelete: () => _confirmDeleteModule(module),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyModules() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(24),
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
                    Icons.folder_open_rounded,
                    size: 32,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _searchQuery.isEmpty
                      ? 'Aún no hay módulos creados'
                      : 'No se encontró "$_searchQuery"',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Crea un módulo de conocimiento para organizar tus manuales PDF y notas TXT en carpetas reales.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModuleFormDialog extends StatefulWidget {
  final StorageService storageService;
  final DocModule? existingModule;

  const _ModuleFormDialog({
    required this.storageService,
    this.existingModule,
  });

  @override
  State<_ModuleFormDialog> createState() => _ModuleFormDialogState();
}

class _ModuleFormDialogState extends State<_ModuleFormDialog> {
  late final TextEditingController _nameController;
  late String _selectedIconKey;
  String _selectedCategory = ModuleIcons.categories.first;
  bool _saving = false;
  String? _errorText;

  bool get _isEditing => widget.existingModule != null;

  List<ModuleIconOption> get _visibleIcons {
    if (_selectedCategory == 'Todos') return ModuleIcons.available;
    return ModuleIcons.available
        .where((opt) => opt.category == _selectedCategory)
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.existingModule?.name ?? '',
    );
    _selectedIconKey =
        widget.existingModule?.iconKey ?? ModuleIcons.available.first.key;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final String cleanName = _nameController.text.trim();
    if (cleanName.isEmpty) {
      setState(() => _errorText = 'Escribe un nombre para el módulo');
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      if (_isEditing) {
        await widget.storageService.updateModuleMetadata(
          widget.existingModule!,
          newName: cleanName,
          newIconKey: _selectedIconKey,
        );
      } else {
        await widget.storageService.createModule(
          name: cleanName,
          iconKey: _selectedIconKey,
        );
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = 'No se pudo guardar: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<ModuleIconOption> visibleIcons = _visibleIcons;
    final Size screenSize = MediaQuery.sizeOf(context);
    final double dialogWidth = (screenSize.width - 32).clamp(320.0, 640.0);
    final double dialogMaxHeight = (screenSize.height * 0.86).clamp(
      380.0,
      680.0,
    );
    final int iconColumns = dialogWidth >= 560
        ? 5
        : dialogWidth >= 430
        ? 4
        : 3;

    return Dialog(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: dialogMaxHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabecera con vista previa en vivo del ícono elegido
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      ModuleIcons.fromKey(_selectedIconKey),
                      color: Colors.white,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing ? 'Editar módulo' : 'Nuevo módulo',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        const Text(
                          'Define el nombre y elige un ícono identificativo',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Campo de nombre con espacio superior suficiente para el label flotante
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextField(
                  controller: _nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_errorText != null) {
                      setState(() => _errorText = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Nombre del módulo',
                    hintText: 'Ej: Armado de motor',
                    errorText: _errorText,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Categoría de ícono',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${visibleIcons.length} de ${ModuleIcons.available.length}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Filtro horizontal por categoría
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ModuleIcons.categories.map((category) {
                    final bool active = category == _selectedCategory;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () =>
                            setState(() => _selectedCategory = category),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? AppColors.primary
                                : AppColors.cardWhite,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: active
                                  ? AppColors.primary
                                  : AppColors.surfaceSoft,
                            ),
                          ),
                          child: Text(
                            category,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: active
                                  ? Colors.white
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),

              // Cuadrícula amplia y scrollable para elegir íconos sin colapsar el modal
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.cardWhite,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.surfaceSoft),
                  ),
                  child: GridView.builder(
                    itemCount: visibleIcons.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: iconColumns,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 1.08,
                    ),
                    itemBuilder: (context, index) {
                      final ModuleIconOption option = visibleIcons[index];
                      final bool isSelected = option.key == _selectedIconKey;
                      return Material(
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () =>
                              setState(() => _selectedIconKey = option.key),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : AppColors.surfaceSoft,
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  option.icon,
                                  size: 24,
                                  color: isSelected
                                      ? Colors.white
                                      : AppColors.primary,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  option.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? Colors.white
                                        : AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Botones fijos al pie
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _saving ? null : _submit,
                    icon: Icon(
                      _isEditing
                          ? Icons.check_rounded
                          : Icons.create_new_folder_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _saving
                          ? 'Guardando...'
                          : _isEditing
                          ? 'Guardar cambios'
                          : 'Crear carpeta',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeViewToggle extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  const _HomeViewToggle({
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
