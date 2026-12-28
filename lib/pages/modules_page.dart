import 'dart:io';

import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/pages/module_detail_page.dart';
import 'package:apk_doc/services/export_service.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:apk_doc/widgets/app_sidebar.dart';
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
    final TextEditingController nameController = TextEditingController(
      text: existingModule?.name ?? '',
    );
    String selectedIconKey =
        existingModule?.iconKey ?? ModuleIcons.available.first.key;

    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(isEditing ? 'Editar módulo' : 'Nuevo módulo'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: nameController,
                        autofocus: true,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Nombre del módulo',
                          hintText: 'Ej: Armado de motor',
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Elige un ícono identificativo:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ModuleIcons.available.map((option) {
                          final bool isSelected = option.key == selectedIconKey;
                          return ChoiceChip(
                            avatar: Icon(
                              option.icon,
                              size: 18,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.primary,
                            ),
                            label: Text(
                              option.label,
                              style: TextStyle(
                                fontSize: 12,
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.textPrimary,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AppColors.primary,
                            checkmarkColor: Colors.white,
                            showCheckmark: false,
                            onSelected: (_) {
                              setDialogState(() {
                                selectedIconKey = option.key;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    final String cleanName = nameController.text.trim();
                    if (cleanName.isEmpty) return;

                    if (isEditing) {
                      await widget.storageService.updateModuleMetadata(
                        existingModule,
                        newName: cleanName,
                        newIconKey: selectedIconKey,
                      );
                    } else {
                      await widget.storageService.createModule(
                        name: cleanName,
                        iconKey: selectedIconKey,
                      );
                    }

                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop(true);
                    }
                  },
                  child: Text(isEditing ? 'Guardar' : 'Crear carpeta'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();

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
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar módulo'),
        content: Text(
          'Se eliminará la carpeta "${module.name}" junto con sus '
          '${module.fileCount} documentos en disco. ¿Deseas continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC94A4A),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.storageService.deleteModule(module);
      if (_selectedModule?.folderName == module.folderName) {
        _selectedModule = null;
      }
      await _loadData(showSpinner: false);
    }
  }

  Future<void> _openModule(DocModule module, {required bool isDocked}) async {
    if (isDocked) {
      setState(() => _selectedModule = module);
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ModuleDetailPage(
          module: module,
          storageService: widget.storageService,
          exportService: widget.exportService,
        ),
      ),
    );
    await _loadData(showSpinner: false);
  }

  Future<void> _openExportZipDialog({DocModule? preselectedModule}) async {
    await showExportZipDialog(
      context: context,
      exportService: widget.exportService,
      modules: _modules,
      preselectedModule: preselectedModule,
    );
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
      activeModuleFolder: isDocked ? _selectedModule?.folderName : null,
      totalFilesCount: _totalFilesCount,
      storageRootPath: _rootPath,
      onSelectHome: () {
        if (isDocked) {
          setState(() => _selectedModule = null);
        }
      },
      onSelectModule: (module) => _openModule(module, isDocked: isDocked),
      onCreateModule: () => _openModuleDialog(),
      onExportZip: () => _openExportZipDialog(),
      onViewExportHistory: () => showExportHistorySheet(
        context: context,
        exportService: widget.exportService,
      ),
      onShowStorageInfo: _showStorageInfoDialog,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isDocked = ResponsiveLayout.useDockedSidebar(
          constraints.maxWidth,
        );

        // En tablets anchas (Xiaomi Pad 2 11" horizontal): Sidebar fijo + espacio de trabajo derecho.
        if (isDocked) {
          return Scaffold(
            key: _scaffoldKey,
            body: Row(
              children: [
                _buildSidebar(isDocked: true),
                Expanded(
                  child: _selectedModule != null
                      ? ModuleDetailPage(
                          key: ValueKey(_selectedModule!.folderName),
                          module: _selectedModule!,
                          storageService: widget.storageService,
                          exportService: widget.exportService,
                          onBackToModules: () =>
                              setState(() => _selectedModule = null),
                          onDocumentsChanged: () =>
                              _loadData(showSpinner: false),
                        )
                      : _buildDashboardPane(
                          isDocked: true,
                          availableWidth: constraints.maxWidth - 280,
                        ),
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
        }

        // En teléfonos y tablets en vertical: Drawer deslizable + pantalla completa.
        return Scaffold(
          key: _scaffoldKey,
          drawer: _buildSidebar(isDocked: false),
          body: _buildDashboardPane(
            isDocked: false,
            availableWidth: constraints.maxWidth,
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openModuleDialog(),
            icon: const Icon(Icons.create_new_folder_rounded),
            label: const Text('Nuevo módulo'),
          ),
        );
      },
    );
  }

  Widget _buildDashboardPane({
    required bool isDocked,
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
      left: !isDocked,
      child: RefreshIndicator(
        onRefresh: () => _loadData(showSpinner: false),
        child: CustomScrollView(
          slivers: [
            // Barra superior limpia estilo Drop Manager
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (!isDocked) ...[
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.cardWhite,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.surfaceSoft),
                        ),
                        child: IconButton(
                          tooltip: 'Abrir menú lateral',
                          icon: const Icon(
                            Icons.menu_rounded,
                            color: AppColors.primary,
                          ),
                          onPressed: () =>
                              _scaffoldKey.currentState?.openDrawer(),
                        ),
                      ),
                      const SizedBox(width: 14),
                    ],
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
              // Carrusel horizontal de carpetas recientes (estilo Drop Manager)
              if (_searchQuery.isEmpty)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: isTablet ? 190 : 174,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 12),
                      itemCount: modules.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 14),
                      itemBuilder: (context, index) {
                        final DocModule module = modules[index];
                        return SizedBox(
                          width: isTablet ? 212 : 176,
                          child: FolderCard(
                            module: module,
                            isHighlighted: index == 0,
                            onTap: () =>
                                _openModule(module, isDocked: isDocked),
                            onExportZip: () => _openExportZipDialog(
                              preselectedModule: module,
                            ),
                            onEdit: () =>
                                _openModuleDialog(existingModule: module),
                            onDelete: () => _confirmDeleteModule(module),
                          ),
                        );
                      },
                    ),
                  ),
                ),

              // Encabezado "Módulos" + Toggle Lista / Canvas
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 12),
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
                              '${modules.length} carpetas  •  $_totalFilesCount documentos',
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
