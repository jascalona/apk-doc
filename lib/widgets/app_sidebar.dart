import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Menú lateral (Sidebar) adaptativo de ApkDoc:
/// - En teléfonos / tablet vertical: funciona como `Drawer` deslizable.
/// - En tablets anchas (ej. Xiaomi Pad 2 11" horizontal): queda fijo a la izquierda
///   con acceso directo a cada módulo y herramientas de exportación `.zip`.
class AppSidebar extends StatelessWidget {
  final bool isDocked;
  final List<DocModule> modules;
  final String? activeModuleFolder;
  final int totalFilesCount;
  final String storageRootPath;
  final VoidCallback onSelectHome;
  final ValueChanged<DocModule> onSelectModule;
  final VoidCallback onCreateModule;
  final VoidCallback onExportZip;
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
    required this.onViewExportHistory,
    required this.onShowStorageInfo,
  });

  void _closeIfDrawer(BuildContext context) {
    if (!isDocked) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget content = ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          // Encabezado oscuro con paleta #424874 + #DCD6F7
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, isDocked ? 24 : 52, 20, 22),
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
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.folder_copy_rounded,
                        color: AppColors.primary,
                        size: 24,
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
                      label: '${modules.length} módulos',
                    ),
                    _StatPill(
                      icon: Icons.description_rounded,
                      label: '$totalFilesCount archivos',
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
                  selected: activeModuleFolder == null,
                  onTap: () {
                    _closeIfDrawer(context);
                    onSelectHome();
                  },
                ),
                _SidebarTile(
                  icon: Icons.create_new_folder_rounded,
                  title: 'Crear nuevo módulo',
                  subtitle: 'Carpeta + ícono en Android',
                  onTap: () {
                    _closeIfDrawer(context);
                    onCreateModule();
                  },
                ),

                if (modules.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const _SectionLabel('ACCESO RÁPIDO A MÓDULOS'),
                  ...modules.map(
                    (module) => _SidebarModuleQuickItem(
                      module: module,
                      selected: activeModuleFolder == module.folderName,
                      onTap: () {
                        _closeIfDrawer(context);
                        onSelectModule(module);
                      },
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
                    onExportZip();
                  },
                ),
                _SidebarTile(
                  icon: Icons.history_rounded,
                  title: 'Respaldos generados',
                  subtitle: 'Ver, guardar o compartir .zip',
                  onTap: () {
                    _closeIfDrawer(context);
                    onViewExportHistory();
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
                    onShowStorageInfo();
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
                        storageRootPath.isEmpty
                            ? 'Cargando ruta...'
                            : storageRootPath,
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

    if (isDocked) {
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
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.surfaceSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Icon(
                  module.icon,
                  size: 18,
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    module.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary : AppColors.cardWhite,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.surfaceSoft),
                  ),
                  child: Text(
                    '${module.fileCount}',
                    style: TextStyle(
                      fontSize: 11,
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
