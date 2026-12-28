import 'package:apk_doc/models/document_file_model.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:apk_doc/widgets/double_confirm_delete_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

/// Visor integrado de archivos `.pdf` basado en `pdfrx`.
/// Permite hacer zoom, navegar entre páginas y compartir el documento.
class PdfViewerPage extends StatefulWidget {
  final DocumentFile document;
  final StorageService? storageService;

  const PdfViewerPage({
    super.key,
    required this.document,
    this.storageService,
  });

  @override
  State<PdfViewerPage> createState() => _PdfViewerPageState();
}

class _PdfViewerPageState extends State<PdfViewerPage> {
  final PdfViewerController _controller = PdfViewerController();
  int _currentPage = 1;
  int _totalPages = 0;

  Future<void> _goToPreviousPage() async {
    if (!_controller.isReady || _currentPage <= 1) return;
    await _controller.goToPage(pageNumber: _currentPage - 1);
  }

  Future<void> _goToNextPage() async {
    if (!_controller.isReady || _currentPage >= _totalPages) return;
    await _controller.goToPage(pageNumber: _currentPage + 1);
  }

  Future<void> _sharePdf() async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(widget.document.path, mimeType: 'application/pdf')],
        subject: widget.document.name,
      ),
    );
  }

  Future<void> _deletePdf() async {
    final StorageService? storage = widget.storageService;
    if (storage == null) return;
    final bool confirmed = await showDoubleConfirmDeleteDialog(
      context: context,
      title: 'Eliminar archivo PDF',
      itemName: widget.document.name,
      stepOneDescription:
          '¿Seguro que deseas eliminar este documento PDF (${widget.document.formattedSize})?',
      stepTwoCheckboxLabel:
          'Confirmo que deseo eliminar permanentemente "${widget.document.name}"',
    );
    if (!confirmed) return;

    await storage.deleteDocument(widget.document);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.document.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              _totalPages > 0
                  ? 'Página $_currentPage de $_totalPages • ${widget.document.formattedSize}'
                  : 'PDF • ${widget.document.formattedSize}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Alejar',
            icon: const Icon(Icons.zoom_out_rounded),
            onPressed: () {
              if (_controller.isReady) _controller.zoomDown();
            },
          ),
          IconButton(
            tooltip: 'Acercar',
            icon: const Icon(Icons.zoom_in_rounded),
            onPressed: () {
              if (_controller.isReady) _controller.zoomUp();
            },
          ),
          IconButton(
            tooltip: 'Compartir PDF',
            icon: const Icon(Icons.share_rounded),
            onPressed: _sharePdf,
          ),
          if (widget.storageService != null)
            IconButton(
              tooltip: 'Eliminar PDF',
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Color(0xFFC94A4A),
              ),
              onPressed: _deletePdf,
            ),
        ],
      ),
      body: PdfViewer.file(
        widget.document.path,
        controller: _controller,
        params: PdfViewerParams(
          backgroundColor: AppColors.surfaceSoft.withValues(alpha: 0.65),
          onViewerReady: (document, controller) {
            if (!mounted) return;
            setState(() {
              _totalPages = document.pages.length;
              _currentPage = controller.pageNumber ?? 1;
            });
          },
          onPageChanged: (pageNumber) {
            if (!mounted || pageNumber == null) return;
            setState(() => _currentPage = pageNumber);
          },
          errorBannerBuilder: (context, error, stackTrace, documentRef) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.picture_as_pdf_rounded,
                      size: 54,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No se pudo abrir este archivo PDF',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: _totalPages > 1
          ? SafeArea(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          onPressed: _currentPage > 1
                              ? _goToPreviousPage
                              : null,
                          icon: const Icon(Icons.chevron_left_rounded),
                          color: Colors.white,
                          disabledColor: AppColors.accent.withValues(
                            alpha: 0.4,
                          ),
                        ),
                        Text(
                          'Página $_currentPage / $_totalPages',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        IconButton(
                          onPressed: _currentPage < _totalPages
                              ? _goToNextPage
                              : null,
                          icon: const Icon(Icons.chevron_right_rounded),
                          color: Colors.white,
                          disabledColor: AppColors.accent.withValues(
                            alpha: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
