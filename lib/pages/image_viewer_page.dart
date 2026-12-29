import 'dart:io';

import 'package:apk_doc/models/document_file_model.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:apk_doc/widgets/double_confirm_delete_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Visor interactivo de imágenes (`.jpg`, `.png`, `.webp`, `.gif`, `.heic`, etc.).
/// Soporta pellizco para hacer zoom, desplazamiento, rotación de 90° y eliminación segura.
class ImageViewerPage extends StatefulWidget {
  final DocumentFile document;
  final StorageService storageService;

  const ImageViewerPage({
    super.key,
    required this.document,
    required this.storageService,
  });

  @override
  State<ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<ImageViewerPage> {
  final TransformationController _transformController =
      TransformationController();
  int _quarterTurns = 0;

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  void _rotateRight() {
    setState(() => _quarterTurns = (_quarterTurns + 1) % 4);
  }

  Future<void> _shareImage() async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(widget.document.path, mimeType: widget.document.mimeType)],
        subject: widget.document.name,
      ),
    );
  }

  Future<void> _deleteImage() async {
    final bool confirmed = await showDoubleConfirmDeleteDialog(
      context: context,
      title: 'Eliminar imagen',
      itemName: widget.document.name,
      stepOneDescription:
          '¿Seguro que deseas eliminar esta imagen (${widget.document.formattedSize})?',
      stepTwoCheckboxLabel:
          'Confirmo que deseo eliminar permanentemente "${widget.document.name}"',
    );
    if (!confirmed) return;

    await widget.storageService.deleteDocument(widget.document);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1D30),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1D30),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.document.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            Text(
              '${widget.document.badgeLabel} • ${widget.document.formattedSize}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.surfaceSoft,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Rotar 90°',
            icon: const Icon(Icons.rotate_right_rounded),
            onPressed: _rotateRight,
          ),
          IconButton(
            tooltip: 'Restablecer zoom',
            icon: const Icon(Icons.fit_screen_rounded),
            onPressed: _resetZoom,
          ),
          IconButton(
            tooltip: 'Compartir imagen',
            icon: const Icon(Icons.share_rounded),
            onPressed: _shareImage,
          ),
          IconButton(
            tooltip: 'Eliminar imagen',
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFFF8A8A),
            ),
            onPressed: _deleteImage,
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          transformationController: _transformController,
          minScale: 0.5,
          maxScale: 5.0,
          boundaryMargin: const EdgeInsets.all(60),
          child: RotatedBox(
            quarterTurns: _quarterTurns,
            child: Image.file(
              File(widget.document.path),
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.surfaceSoft,
                        size: 56,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'No se pudo renderizar esta imagen',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Puedes compartirla o abrirla con otra app instalada.\n($error)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.surfaceSoft,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
