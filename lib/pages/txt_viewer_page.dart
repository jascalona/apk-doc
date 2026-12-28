import 'package:apk_doc/models/document_file_model.dart';
import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:apk_doc/widgets/double_confirm_delete_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Visor y editor integrado para documentos `.txt`.
/// Permite leer notas técnicas cómodamente, ajustar el tamaño de fuente y editarlas.
class TxtViewerPage extends StatefulWidget {
  final DocModule module;
  final DocumentFile document;
  final StorageService storageService;

  const TxtViewerPage({
    super.key,
    required this.module,
    required this.document,
    required this.storageService,
  });

  @override
  State<TxtViewerPage> createState() => _TxtViewerPageState();
}

class _TxtViewerPageState extends State<TxtViewerPage> {
  final TextEditingController _editorController = TextEditingController();
  bool _loading = true;
  bool _isEditing = false;
  bool _hasChanges = false;
  double _fontSize = 15;
  String _content = '';

  @override
  void initState() {
    super.initState();
    _loadContent();
  }

  @override
  void dispose() {
    _editorController.dispose();
    super.dispose();
  }

  Future<void> _loadContent() async {
    try {
      final String text = await widget.storageService.readTextDocument(
        widget.document.path,
      );
      if (!mounted) return;
      setState(() {
        _content = text;
        _editorController.text = text;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _content = 'Error al leer el archivo: $e';
        _loading = false;
      });
    }
  }

  Future<void> _saveContent() async {
    final String newContent = _editorController.text;
    await widget.storageService.createOrUpdateTextDocument(
      module: widget.module,
      fileName: widget.document.name,
      content: newContent,
      overwrite: true,
    );
    if (!mounted) return;
    setState(() {
      _content = newContent;
      _isEditing = false;
      _hasChanges = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Archivo .txt guardado correctamente')),
    );
  }

  Future<void> _shareTxt() async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(widget.document.path, mimeType: 'text/plain')],
        subject: widget.document.name,
      ),
    );
  }

  Future<void> _deleteTxt() async {
    final bool confirmed = await showDoubleConfirmDeleteDialog(
      context: context,
      title: 'Eliminar nota .TXT',
      itemName: widget.document.name,
      stepOneDescription:
          '¿Seguro que deseas eliminar esta nota de texto (${widget.document.formattedSize})?',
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_hasChanges);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(_hasChanges),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.document.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'TXT • ${widget.document.formattedSize}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          actions: [
            if (!_isEditing) ...[
              IconButton(
                tooltip: 'Reducir texto',
                icon: const Icon(Icons.text_decrease_rounded),
                onPressed: () => setState(
                  () => _fontSize = (_fontSize - 1.5).clamp(11.0, 26.0),
                ),
              ),
              IconButton(
                tooltip: 'Aumentar texto',
                icon: const Icon(Icons.text_increase_rounded),
                onPressed: () => setState(
                  () => _fontSize = (_fontSize + 1.5).clamp(11.0, 26.0),
                ),
              ),
              IconButton(
                tooltip: 'Editar nota',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () {
                  _editorController.text = _content;
                  setState(() => _isEditing = true);
                },
              ),
              IconButton(
                tooltip: 'Compartir TXT',
                icon: const Icon(Icons.share_rounded),
                onPressed: _shareTxt,
              ),
              IconButton(
                tooltip: 'Eliminar TXT',
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: Color(0xFFC94A4A),
                ),
                onPressed: _deleteTxt,
              ),
            ] else ...[
              TextButton(
                onPressed: () => setState(() => _isEditing = false),
                child: const Text('Cancelar'),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FilledButton.icon(
                  onPressed: _saveContent,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Guardar'),
                ),
              ),
            ],
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Container(
                      width: double.infinity,
                      height: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.cardWhite,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.surfaceSoft),
                      ),
                      child: _isEditing
                          ? TextField(
                              controller: _editorController,
                              maxLines: null,
                              expands: true,
                              textAlignVertical: TextAlignVertical.top,
                              style: TextStyle(
                                fontSize: _fontSize,
                                height: 1.55,
                                color: AppColors.textPrimary,
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                fillColor: Colors.transparent,
                                hintText: 'Escribe tus notas técnicas aquí...',
                              ),
                            )
                          : SingleChildScrollView(
                              child: SelectableText(
                                _content.isEmpty
                                    ? '(Archivo vacío)'
                                    : _content,
                                style: TextStyle(
                                  fontSize: _fontSize,
                                  height: 1.6,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
