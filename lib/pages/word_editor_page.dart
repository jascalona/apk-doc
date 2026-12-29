import 'dart:io';
import 'dart:typed_data';

import 'package:apk_doc/models/document_file_model.dart';
import 'package:apk_doc/models/module_model.dart';
import 'package:apk_doc/services/office_codec_service.dart';
import 'package:apk_doc/services/storage_service.dart';
import 'package:apk_doc/theme/app_theme.dart';
import 'package:apk_doc/widgets/double_confirm_delete_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Editor de documentos Word (`.docx`) tipo PC sobre hoja blanca A4.
/// Soporta títulos (`H1`, `H2`), párrafos, viñetas, negrita, cursiva, subrayado,
/// alineación, ajuste de tamaño y guardado real en formato OpenXML `.docx`.
class WordEditorPage extends StatefulWidget {
  final DocModule module;
  final DocumentFile document;
  final StorageService storageService;

  const WordEditorPage({
    super.key,
    required this.module,
    required this.document,
    required this.storageService,
  });

  @override
  State<WordEditorPage> createState() => _WordEditorPageState();
}

class _WordBlockController {
  WordBlock block;
  final TextEditingController textController;
  final FocusNode focusNode;

  _WordBlockController({required this.block})
    : textController = TextEditingController(text: block.text),
      focusNode = FocusNode();

  void dispose() {
    textController.dispose();
    focusNode.dispose();
  }
}

class _WordEditorPageState extends State<WordEditorPage> {
  final List<_WordBlockController> _items = <_WordBlockController>[];
  int _activeIndex = 0;
  bool _loading = true;
  bool _isDirty = false;
  bool _savedOnce = false;
  String? _loadError;

  bool get _isLegacyDoc => widget.document.extension == 'doc';

  @override
  void initState() {
    super.initState();
    _loadDocument();
  }

  @override
  void dispose() {
    for (final _WordBlockController item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _loadDocument() async {
    if (_isLegacyDoc) {
      setState(() {
        _loading = false;
        _loadError =
            'El formato binario antiguo (.doc de Word 97-2003) no es editable directamente. '
            'Puedes compartirlo o convertirlo a .docx para editarlo aquí.';
      });
      return;
    }

    try {
      final Uint8List bytes = await File(widget.document.path).readAsBytes();
      final WordDocumentData data = OfficeCodecService.decodeDocx(bytes);
      if (!mounted) return;
      _setItemsFromData(data);
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'No se pudo abrir este documento Word: $e';
      });
    }
  }

  void _setItemsFromData(WordDocumentData data) {
    for (final _WordBlockController item in _items) {
      item.dispose();
    }
    _items.clear();
    for (final WordBlock block in data.blocks) {
      _items.add(_createController(block));
    }
    if (_items.isEmpty) {
      _items.add(_createController(WordBlock()));
    }
    _activeIndex = 0;
  }

  _WordBlockController _createController(WordBlock block) {
    final _WordBlockController ctrl = _WordBlockController(block: block);
    ctrl.focusNode.addListener(() {
      if (ctrl.focusNode.hasFocus && mounted) {
        final int idx = _items.indexOf(ctrl);
        if (idx >= 0 && idx != _activeIndex) {
          setState(() => _activeIndex = idx);
        }
      }
    });
    return ctrl;
  }

  _WordBlockController? get _activeItem {
    if (_items.isEmpty) return null;
    final int safeIndex = _activeIndex.clamp(0, _items.length - 1);
    return _items[safeIndex];
  }

  void _setBlockType(WordBlockType type) {
    final _WordBlockController? item = _activeItem;
    if (item == null) return;
    setState(() {
      item.block.type = type;
      if (type == WordBlockType.heading1) {
        item.block.fontSize = 22;
        item.block.bold = true;
      } else if (type == WordBlockType.heading2) {
        item.block.fontSize = 17;
        item.block.bold = true;
      } else if (item.block.fontSize > 16) {
        item.block.fontSize = 14;
        item.block.bold = false;
      }
      _isDirty = true;
    });
  }

  void _toggleBold() {
    final _WordBlockController? item = _activeItem;
    if (item == null) return;
    setState(() {
      item.block.bold = !item.block.bold;
      _isDirty = true;
    });
  }

  void _toggleItalic() {
    final _WordBlockController? item = _activeItem;
    if (item == null) return;
    setState(() {
      item.block.italic = !item.block.italic;
      _isDirty = true;
    });
  }

  void _toggleUnderline() {
    final _WordBlockController? item = _activeItem;
    if (item == null) return;
    setState(() {
      item.block.underline = !item.block.underline;
      _isDirty = true;
    });
  }

  void _setAlign(WordTextAlign align) {
    final _WordBlockController? item = _activeItem;
    if (item == null) return;
    setState(() {
      item.block.align = align;
      _isDirty = true;
    });
  }

  void _adjustFontSize(double delta) {
    final _WordBlockController? item = _activeItem;
    if (item == null) return;
    setState(() {
      item.block.fontSize = (item.block.fontSize + delta).clamp(11.0, 28.0);
      _isDirty = true;
    });
  }

  void _insertBlockBelow({WordBlockType type = WordBlockType.paragraph}) {
    final int insertAt = (_activeIndex + 1).clamp(0, _items.length);
    final WordBlock newBlock = WordBlock(
      type: type,
      bold: type == WordBlockType.heading1 || type == WordBlockType.heading2,
      fontSize: type == WordBlockType.heading1
          ? 22
          : type == WordBlockType.heading2
          ? 17
          : 14,
    );
    final _WordBlockController ctrl = _createController(newBlock);
    setState(() {
      _items.insert(insertAt, ctrl);
      _activeIndex = insertAt;
      _isDirty = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ctrl.focusNode.requestFocus();
    });
  }

  void _removeActiveBlock() {
    if (_items.length <= 1) {
      setState(() {
        _items.first.textController.clear();
        _items.first.block.text = '';
        _isDirty = true;
      });
      return;
    }
    final int idx = _activeIndex.clamp(0, _items.length - 1);
    final _WordBlockController removed = _items.removeAt(idx);
    removed.dispose();
    setState(() {
      _activeIndex = (idx - 1).clamp(0, _items.length - 1);
      _isDirty = true;
    });
  }

  Future<void> _saveDocument() async {
    try {
      final WordDocumentData docData = WordDocumentData(
        blocks: _items.map((item) {
          item.block.text = item.textController.text;
          return item.block;
        }).toList(),
      );
      final Uint8List bytes = OfficeCodecService.encodeDocx(docData);
      await widget.storageService.overwriteDocumentBytes(
        module: widget.module,
        filePath: widget.document.path,
        bytes: bytes,
      );
      if (!mounted) return;
      setState(() {
        _isDirty = false;
        _savedOnce = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Guardado: ${widget.document.name}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar documento Word: $e')),
      );
    }
  }

  Future<void> _handleExit() async {
    if (!_isDirty) {
      Navigator.of(context).pop(_savedOnce);
      return;
    }

    final String? action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cambios sin guardar'),
        content: const Text(
          'Tienes cambios pendientes en este documento Word. ¿Deseas guardarlos antes de salir?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('discard'),
            child: const Text('Descartar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('cancel'),
            child: const Text('Seguir editando'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('save'),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (action == 'save') {
      await _saveDocument();
      if (mounted) Navigator.of(context).pop(true);
    } else if (action == 'discard') {
      if (mounted) Navigator.of(context).pop(_savedOnce);
    }
  }

  Future<void> _shareFile() async {
    if (_isDirty) await _saveDocument();
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(widget.document.path, mimeType: widget.document.mimeType),
        ],
        subject: widget.document.name,
      ),
    );
  }

  Future<void> _deleteFile() async {
    final bool confirmed = await showDoubleConfirmDeleteDialog(
      context: context,
      title: 'Eliminar documento Word',
      itemName: widget.document.name,
      stepOneDescription:
          '¿Seguro que deseas eliminar "${widget.document.name}"?',
      stepTwoCheckboxLabel:
          'Confirmo que deseo eliminar permanentemente "${widget.document.name}"',
    );
    if (!confirmed) return;

    await widget.storageService.deleteDocument(widget.document);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  TextAlign _toFlutterAlign(WordTextAlign align) {
    switch (align) {
      case WordTextAlign.center:
        return TextAlign.center;
      case WordTextAlign.right:
        return TextAlign.right;
      case WordTextAlign.left:
        return TextAlign.left;
    }
  }

  @override
  Widget build(BuildContext context) {
    final WordBlock? activeBlock = _activeItem?.block;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleExit();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _handleExit,
          ),
          title: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.wordBadge.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.description_rounded,
                  color: AppColors.wordBadge,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.document.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _isDirty
                          ? '${widget.document.badgeLabel} • Cambios sin guardar'
                          : '${widget.document.badgeLabel} • Editor de documento',
                      style: TextStyle(
                        fontSize: 11,
                        color: _isDirty
                            ? AppColors.wordBadge
                            : AppColors.textSecondary,
                        fontWeight: _isDirty
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (_loadError == null && !_loading)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.wordBadge,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  onPressed: _saveDocument,
                  icon: const Icon(Icons.save_rounded, size: 17),
                  label: const Text('Guardar'),
                ),
              ),
            IconButton(
              tooltip: 'Compartir',
              icon: const Icon(Icons.share_rounded),
              onPressed: _shareFile,
            ),
            IconButton(
              tooltip: 'Eliminar archivo',
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Color(0xFFC94A4A),
              ),
              onPressed: _deleteFile,
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
            ? _buildErrorView()
            : Column(
                children: [
                  // Cinta de formato estilo Microsoft Word PC
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.cardWhite,
                      border: Border(
                        top: BorderSide(color: AppColors.surfaceSoft),
                        bottom: BorderSide(color: AppColors.surfaceSoft),
                      ),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _WordFormatButton(
                            label: 'H1',
                            tooltip: 'Título principal',
                            active: activeBlock?.type == WordBlockType.heading1,
                            onTap: () => _setBlockType(WordBlockType.heading1),
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            label: 'H2',
                            tooltip: 'Subtítulo',
                            active: activeBlock?.type == WordBlockType.heading2,
                            onTap: () => _setBlockType(WordBlockType.heading2),
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            label: 'Normal',
                            tooltip: 'Párrafo normal',
                            active:
                                activeBlock?.type == WordBlockType.paragraph,
                            onTap: () => _setBlockType(WordBlockType.paragraph),
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            icon: Icons.format_list_bulleted_rounded,
                            tooltip: 'Lista con viñeta',
                            active: activeBlock?.type == WordBlockType.bullet,
                            onTap: () => _setBlockType(WordBlockType.bullet),
                          ),
                          const _RibbonDivider(),
                          _WordFormatButton(
                            icon: Icons.format_bold_rounded,
                            tooltip: 'Negrita',
                            active: activeBlock?.bold == true,
                            onTap: _toggleBold,
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            icon: Icons.format_italic_rounded,
                            tooltip: 'Cursiva',
                            active: activeBlock?.italic == true,
                            onTap: _toggleItalic,
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            icon: Icons.format_underlined_rounded,
                            tooltip: 'Subrayado',
                            active: activeBlock?.underline == true,
                            onTap: _toggleUnderline,
                          ),
                          const _RibbonDivider(),
                          _WordFormatButton(
                            icon: Icons.format_align_left_rounded,
                            tooltip: 'Alinear izquierda',
                            active: activeBlock?.align == WordTextAlign.left,
                            onTap: () => _setAlign(WordTextAlign.left),
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            icon: Icons.format_align_center_rounded,
                            tooltip: 'Centrar',
                            active: activeBlock?.align == WordTextAlign.center,
                            onTap: () => _setAlign(WordTextAlign.center),
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            icon: Icons.format_align_right_rounded,
                            tooltip: 'Alinear derecha',
                            active: activeBlock?.align == WordTextAlign.right,
                            onTap: () => _setAlign(WordTextAlign.right),
                          ),
                          const _RibbonDivider(),
                          _WordFormatButton(
                            icon: Icons.text_decrease_rounded,
                            tooltip: 'Reducir tamaño',
                            onTap: () => _adjustFontSize(-1.5),
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            icon: Icons.text_increase_rounded,
                            tooltip: 'Aumentar tamaño',
                            onTap: () => _adjustFontSize(1.5),
                          ),
                          const _RibbonDivider(),
                          _WordFormatButton(
                            icon: Icons.add_rounded,
                            label: 'Párrafo',
                            tooltip: 'Insertar nuevo párrafo debajo',
                            onTap: () => _insertBlockBelow(),
                          ),
                          const SizedBox(width: 4),
                          _WordFormatButton(
                            icon: Icons.delete_outline_rounded,
                            tooltip: 'Quitar párrafo activo',
                            onTap: _removeActiveBlock,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Hoja A4 interactiva tipo Word PC
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 20,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 820,
                            minHeight: 560,
                          ),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 32,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppColors.surfaceSoft),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.08,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (int i = 0; i < _items.length; i++)
                                  _buildEditableBlock(i),
                                const SizedBox(height: 16),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: () => _insertBlockBelow(),
                                    icon: const Icon(
                                      Icons.add_circle_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Agregar párrafo'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildEditableBlock(int index) {
    final _WordBlockController item = _items[index];
    final WordBlock block = item.block;
    final bool isActive = index == _activeIndex;

    final TextStyle style = TextStyle(
      fontSize: block.fontSize,
      fontWeight:
          block.bold ||
              block.type == WordBlockType.heading1 ||
              block.type == WordBlockType.heading2
          ? FontWeight.w700
          : FontWeight.w400,
      fontStyle: block.italic ? FontStyle.italic : FontStyle.normal,
      decoration: block.underline
          ? TextDecoration.underline
          : TextDecoration.none,
      color: block.type == WordBlockType.heading1 ||
              block.type == WordBlockType.heading2
          ? AppColors.primary
          : AppColors.textPrimary,
      height: 1.5,
    );

    return Container(
      margin: EdgeInsets.only(
        bottom: block.type == WordBlockType.heading1 ? 12 : 6,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isActive
            ? AppColors.background.withValues(alpha: 0.55)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (block.type == WordBlockType.bullet)
            Padding(
              padding: const EdgeInsets.only(top: 7, right: 10),
              child: Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.wordBadge,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          Expanded(
            child: TextField(
              controller: item.textController,
              focusNode: item.focusNode,
              maxLines: null,
              textAlign: _toFlutterAlign(block.align),
              style: style,
              onTap: () => setState(() => _activeIndex = index),
              onChanged: (value) {
                block.text = value;
                if (!_isDirty) setState(() => _isDirty = true);
              },
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                hintText: block.type == WordBlockType.heading1
                    ? 'Título del documento...'
                    : block.type == WordBlockType.heading2
                    ? 'Subtítulo...'
                    : 'Escribe aquí...',
                hintStyle: style.copyWith(
                  color: AppColors.textSecondary.withValues(alpha: 0.45),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.cardWhite,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.surfaceSoft),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.description_outlined,
                  size: 48,
                  color: AppColors.wordBadge,
                ),
                const SizedBox(height: 12),
                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _shareFile,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Compartir / Abrir en otra app'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RibbonDivider extends StatelessWidget {
  const _RibbonDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 24,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: AppColors.surfaceSoft,
    );
  }
}

class _WordFormatButton extends StatelessWidget {
  final IconData? icon;
  final String? label;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  const _WordFormatButton({
    required this.tooltip,
    required this.onTap,
    this.icon,
    this.label,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? AppColors.wordBadge : AppColors.background,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: active ? AppColors.wordBadge : AppColors.surfaceSoft,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Icon(
                    icon,
                    size: 16,
                    color: active ? Colors.white : AppColors.primary,
                  ),
                if (icon != null && label != null) const SizedBox(width: 4),
                if (label != null)
                  Text(
                    label!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppColors.textPrimary,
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
