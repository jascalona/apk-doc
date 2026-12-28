import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Menú lateral (Sidebar) adaptativo de ApkDoc:
/// - En teléfonos / tablet vertical: funciona como `Drawer` deslizable.
/// - En tablets anchas (ej. Xiaomi Pad 2 11" horizontal): queda fijo a la izquierda.
/// - Los accesos rápidos a módulos viven en un **desplegable con altura controlada y buscador**
///   para escalar con fluidez incluso con 20 o más módulos sin colapsar el menú.
class AppSidebar extends StatefulWidget {
  final bool isDocked;
  final List<DocModule> modules;
  final String? activeModuleFolder;
  final int totalFilesCount;
  final String storageRootPath;
  final VoidCallback onSelectHome;
  final ValueChanged<DocModule> onSelectModule;
  final VoidCallback onCreateModule;
  final VoidCallback onExportZip;
  final VoidCallback onImportZip;
  final VoidCallback onViewExportHistory;
  final VoidCallback onShowStorageInfo;

  const AppSidebar({
    super.key,
    required this.isDocked,
    required this.modules,
    required this.activeModuleFolder,
    required this.totalFilesCount,
    required this.storageRootPath,
    required this.onSelectHome,
    required this.onSelectModule,
    required this.onCreateModule,
    required this.onExportZip,
    required this.onImportZip,
    required this.onViewExportHistory,
    required this.onShowStorageInfo,
  });

  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  bool _modulesExpanded = false;
  String _quickFilter = '';
  final TextEditingController _filterController = TextEditingController();
  final ScrollController _modulesScrollController = ScrollController();

  @override
  void dispose() {
    _filterController.dispose();
    _modulesScrollController.dispose();
    super.dispose();
  }

  void _closeIfDrawer(BuildContext context) {
    if (!widget.isDocked) {
      Navigator.of(context).pop();
    }
  }

  List<DocModule> get _filteredQuickModules {
    if (_quickFilter.trim().isEmpty) return widget.modules;
    final String q = _quickFilter.trim().toLowerCase();
    return widget.modules
        .where(
          (m) =>
              m.name.toLowerCase().contains(q) ||
              m.folderName.toLowerCase().contains(q),
        )
        .toList();
  }

  String? get _activeModuleName {
    if (widget.activeModuleFolder == null) return null;
    for (final DocModule m in widget.modules) {
      if (m.folderName == widget.activeModuleFolder) return m.name;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final List<DocModule> quickModules = _filteredQuickModules;
    final String? activeName = _activeModuleName;

    final Widget content = ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          // Encabezado oscuro con paleta #424874 + #DCD6F7
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, widget.isDocked ? 24 : 52, 20, 22),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.only(
                bottomRight: Radius.circular(26),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                          width: 1.2,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/icon/app_icon.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ApkDoc',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          Text(
                            'Gestor Documental',
                            style: TextStyle(
                              color: AppColors.surfaceSoft,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _StatPill(
                      icon: Icons.folder_rounded,
                      label: '${widget.modules.length} módulos',
                    ),
                    _StatPill(
                      icon: Icons.description_rounded,
                      label: '${widget.totalFilesCount} archivos',
                    ),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
              children: [
                const _SectionLabel('NAVEGACIÓN'),
                _SidebarTile(
                  icon: Icons.dashboard_rounded,
                  title: 'Módulos de conocimiento',
                  subtitle: 'Inicio y resumen general',
                  selected: widget.activeModuleFolder == null,
                  onTap: () {
                    _closeIfDrawer(context);
                    widget.onSelectHome();
                  },
                ),
                _SidebarTile(
                  icon: Icons.create_new_folder_rounded,
                  title: 'Crear nuevo módulo',
                  subtitle: 'Carpeta + ícono en Android',
                  onTap: () {
                    _closeIfDrawer(context);
                    widget.onCreateModule();
                  },
                ),

                if (widget.modules.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const _SectionLabel('ACCESO RÁPIDO A MÓDULOS'),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.cardWhite,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _modulesExpanded
                            ? AppColors.accent
                            : AppColors.surfaceSoft,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _modulesExpanded = !_modulesExpanded;
                                if (!_modulesExpanded) {
                                  _quickFilter = '';
                                  _filterController.clear();
                                }
                              });
                            },
                            borderRadius: BorderRadius.circular(15),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceSoft,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.folder_open_rounded,
                                      size: 18,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Mis módulos',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          activeName ??
                                              'Desplegar acceso rápido',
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
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceSoft,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${widget.modules.length}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  AnimatedRotation(
                                    turns: _modulesExpanded ? 0.5 : 0,
                                    duration: const Duration(milliseconds: 180),
                                    child: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      color: AppColors.primary,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_modulesExpanded) ...[
                          const Divider(
                            height: 1,
                            color: AppColors.surfaceSoft,
                          ),
                          if (widget.modules.length > 4)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                              child: TextField(
                                controller: _filterController,
                                onChanged: (value) =>
                                    setState(() => _quickFilter = value),
                                style: const TextStyle(fontSize: 12.5),
                                decoration: InputDecoration(
                                  hintText: 'Filtrar módulo...',
                                  hintStyle: const TextStyle(fontSize: 12),
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 16,
                                    color: AppColors.textSecondary,
                                  ),
                                  prefixIconConstraints: const BoxConstraints(
                                    minWidth: 32,
                                  ),
                                  suffixIcon: _quickFilter.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(
                                            Icons.close_rounded,
                                            size: 15,
                                          ),
                                          onPressed: () {
                                            _filterController.clear();
                                            setState(() => _quickFilter = '');
                                          },
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          if (quickModules.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(14),
                              child: Text(
                                'Sin módulos que coincidan',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            )
                          else
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 205),
                              child: Scrollbar(
                                controller: _modulesScrollController,
                                thumbVisibility: quickModules.length > 5,
                                child: ListView.builder(
                                  controller: _modulesScrollController,
                                  shrinkWrap: true,
                                  padding: const EdgeInsets.all(6),
                                  itemCount: quickModules.length,
                                  itemBuilder: (context, index) {
                                    final DocModule module =
                                        quickModules[index];
                                    return _SidebarModuleQuickItem(
                                      module: module,
                                      selected:
                                          widget.activeModuleFolder ==
                                          module.folderName,
                                      onTap: () {
                                        _closeIfDrawer(context);
                                        widget.onSelectModule(module);
                                      },
                                    );
                                  },
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),
                const _SectionLabel('RESPALDO Y DATOS'),
                _SidebarTile(
                  icon: Icons.folder_zip_rounded,
                  title: 'Exportar datos (.zip)',
                  subtitle: 'Comprimir un módulo o todo',
                  highlightAccent: true,
                  onTap: () {
                    _closeIfDrawer(context);
                    widget.onExportZip();
                  },
                ),
                _SidebarTile(
                  icon: Icons.restore_page_rounded,
                  title: 'Importar respaldo (.zip)',
                  subtitle: 'Restaurar módulos eliminados',
                  onTap: () {
                    _closeIfDrawer(context);
                    widget.onImportZip();
                  },
                ),
                _SidebarTile(
                  icon: Icons.history_rounded,
                  title: 'Respaldos generados',
                  subtitle: 'Restaurar, guardar o compartir',
                  onTap: () {
                    _closeIfDrawer(context);
                    widget.onViewExportHistory();
                  },
                ),

                const SizedBox(height: 14),
                const _SectionLabel('SISTEMA DE ARCHIVOS'),
                _SidebarTile(
                  icon: Icons.sd_storage_rounded,
                  title: 'Ruta de almacenamiento',
                  subtitle: 'Ver directorio real en disco',
                  onTap: () {
                    _closeIfDrawer(context);
                    widget.onShowStorageInfo();
                  },
                ),
              ],
            ),
          ),

          Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: AppColors.cardWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.surfaceSoft),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.folder_special_rounded,
                  color: AppColors.accent,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Directorio raíz',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      Text(
                        widget.storageRootPath.isEmpty
                            ? 'Cargando ruta...'
                            : widget.storageRootPath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.isDocked) {
      return SafeArea(
        right: false,
        child: Container(
          width: 280,
          decoration: const BoxDecoration(
            border: Border(
              right: BorderSide(color: AppColors.surfaceSoft, width: 1.2),
            ),
          ),
          child: content,
        ),
      );
    }

    return Drawer(width: 296, child: content);
  }
}

class _SidebarModuleQuickItem extends StatelessWidget {
  final DocModule module;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarModuleQuickItem({
    required this.module,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: selected ? AppColors.surfaceSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(
                  module.icon,
                  size: 17,
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    module.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6.5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary : AppColors.background,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.surfaceSoft),
                  ),
                  child: Text(
                    '${module.fileCount}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : AppColors.textSecondary,
                    ),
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

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 7),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _StatPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: AppColors.surfaceSoft),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool highlightAccent;
  final VoidCallback onTap;

  const _SidebarTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.selected = false,
    this.highlightAccent = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color bgColor = selected
        ? AppColors.surfaceSoft
        : highlightAccent
        ? AppColors.cardWhite
        : Colors.transparent;

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: highlightAccent
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: AppColors.accent),
                  )
                : null,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: selected || highlightAccent
                        ? AppColors.primary
                        : AppColors.surfaceSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: selected || highlightAccent
                        ? Colors.white
                        : AppColors.primary,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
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
