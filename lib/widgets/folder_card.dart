import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

Path _buildFolderOutlinePath(Size size) {
  final double w = size.width;
  final double h = size.height;
  const double r = 18;
  const double tabHeight = 14;
  final double tabWidth = w * 0.42;

  return Path()
    ..moveTo(0, r)
    ..quadraticBezierTo(0, 0, r, 0)
    ..lineTo(tabWidth - 10, 0)
    ..quadraticBezierTo(tabWidth, 0, tabWidth + 8, tabHeight * 0.7)
    ..quadraticBezierTo(tabWidth + 14, tabHeight, tabWidth + 24, tabHeight)
    ..lineTo(w - r, tabHeight)
    ..quadraticBezierTo(w, tabHeight, w, tabHeight + r)
    ..lineTo(w, h - r)
    ..quadraticBezierTo(w, h, w - r, h)
    ..lineTo(r, h)
    ..quadraticBezierTo(0, h, 0, h - r)
    ..close();
}

/// Recorta el efecto hover/ripple exactamente a la silueta de la carpeta.
class _FolderShapeClipper extends CustomClipper<Path> {
  const _FolderShapeClipper();

  @override
  Path getClip(Size size) => _buildFolderOutlinePath(size);

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Dibuja la silueta moderna de carpeta con pestaña superior izquierda,
/// inspirada en el diseño de referencia (Drop Manager).
class _FolderShapePainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;
  final bool hasShadow;

  const _FolderShapePainter({
    required this.fillColor,
    required this.borderColor,
    required this.hasShadow,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = _buildFolderOutlinePath(size);

    if (hasShadow) {
      canvas.drawShadow(
        path,
        AppColors.primary.withValues(alpha: 0.22),
        10,
        false,
      );
    }

    final Paint fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final Paint strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _FolderShapePainter oldDelegate) {
    return oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.hasShadow != hasShadow;
  }
}

/// Tarjeta visual en formato "Carpeta / Canvas" para un módulo de conocimiento.
class FolderCard extends StatelessWidget {
  final DocModule module;
  final bool isHighlighted;
  final VoidCallback onTap;
  final VoidCallback? onExportZip;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const FolderCard({
    super.key,
    required this.module,
    required this.onTap,
    this.isHighlighted = false,
    this.onExportZip,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final Color fill = isHighlighted ? AppColors.primary : AppColors.cardWhite;
    final Color border = isHighlighted
        ? AppColors.primary
        : AppColors.surfaceSoft;
    final Color titleColor = isHighlighted
        ? Colors.white
        : AppColors.textPrimary;
    final Color subtitleColor = isHighlighted
        ? AppColors.surfaceSoft
        : AppColors.textSecondary;
    final Color iconBg = isHighlighted
        ? Colors.white.withValues(alpha: 0.18)
        : AppColors.surfaceSoft.withValues(alpha: 0.85);
    final Color iconFg = isHighlighted ? Colors.white : AppColors.primary;

    return CustomPaint(
      painter: _FolderShapePainter(
        fillColor: fill,
        borderColor: border,
        hasShadow: isHighlighted,
      ),
      child: ClipPath(
        clipper: const _FolderShapeClipper(),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 24, 10, 14),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(module.icon, color: iconFg, size: 22),
                    ),
                    const Spacer(),
                    if (onExportZip != null ||
                        onEdit != null ||
                        onDelete != null)
                      PopupMenuButton<String>(
                        icon: Icon(
                          Icons.more_vert_rounded,
                          size: 20,
                          color: subtitleColor,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32),
                        onSelected: (value) {
                          if (value == 'zip') onExportZip?.call();
                          if (value == 'edit') onEdit?.call();
                          if (value == 'delete') onDelete?.call();
                        },
                        itemBuilder: (context) => [
                          if (onExportZip != null)
                            const PopupMenuItem(
                              value: 'zip',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.folder_zip_outlined,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                  SizedBox(width: 10),
                                  Text('Exportar .ZIP'),
                                ],
                              ),
                            ),
                          if (onEdit != null)
                            const PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                  SizedBox(width: 10),
                                  Text('Editar módulo'),
                                ],
                              ),
                            ),
                          if (onDelete != null)
                            const PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: Color(0xFFC94A4A),
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Eliminar',
                                    style: TextStyle(color: Color(0xFFC94A4A)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                const Spacer(),
                Text(
                  module.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${module.fileCount} ${module.fileCount == 1 ? 'archivo' : 'archivos'} • ${_formatShortDate(module.updatedAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: subtitleColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Fila horizontal de módulo inspirada en la sección "Categories" de la referencia.
class ModuleListTile extends StatelessWidget {
  final DocModule module;
  final VoidCallback onTap;
  final VoidCallback onExportZip;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const ModuleListTile({
    super.key,
    required this.module,
    required this.onTap,
    required this.onExportZip,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.cardWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.surfaceSoft),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(module.icon, color: AppColors.primary, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        module.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${module.fileCount} ${module.fileCount == 1 ? 'documento' : 'documentos'}  •  /${module.folderName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'ABRIR',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: AppColors.textSecondary,
                  ),
                  onSelected: (value) {
                    if (value == 'zip') onExportZip();
                    if (value == 'edit') onEdit();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'zip',
                      child: Row(
                        children: [
                          Icon(
                            Icons.folder_zip_outlined,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 10),
                          Text('Exportar .ZIP'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 10),
                          Text('Editar módulo'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Color(0xFFC94A4A),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Eliminar',
                            style: TextStyle(color: Color(0xFFC94A4A)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatShortDate(DateTime date) {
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
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}
