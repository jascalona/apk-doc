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

/// Editor de hojas de cálculo tipo PC para archivos `.xlsx` y `.csv`.
/// Incluye barra de fórmulas (`fx`), evaluación en vivo (`=SUMA`, `=PROMEDIO`, `=B2*C2`),
/// múltiples hojas, negrita y gestión de filas/columnas.
class ExcelEditorPage extends StatefulWidget {
  final DocModule module;
  final DocumentFile document;
  final StorageService storageService;

  const ExcelEditorPage({
    super.key,
    required this.module,
    required this.document,
    required this.storageService,
  });

  @override
  State<ExcelEditorPage> createState() => _ExcelEditorPageState();
}

class _ExcelEditorPageState extends State<ExcelEditorPage> {
  final TextEditingController _formulaController = TextEditingController();
  final FocusNode _formulaFocusNode = FocusNode();
  final ScrollController _horizontalScroll = ScrollController();
  final ScrollController _verticalScroll = ScrollController();

  SpreadsheetWorkbook? _workbook;
  int _activeSheetIndex = 0;
  int _selectedRow = 0;
  int _selectedCol = 0;
  bool _loading = true;
  bool _isDirty = false;
  bool _savedOnce = false;
  String? _loadError;

  bool get _isCsv => widget.document.extension == 'csv';
  bool get _isLegacyXls => widget.document.extension == 'xls';

  SpreadsheetSheet get _sheet => _workbook!.sheets[_activeSheetIndex];

  @override
  void initState() {
    super.initState();
    _loadWorkbook();
  }

  @override
  void dispose() {
    _formulaController.dispose();
    _formulaFocusNode.dispose();
    _horizontalScroll.dispose();
    _verticalScroll.dispose();
    super.dispose();
  }

  Future<void> _loadWorkbook() async {
    if (_isLegacyXls) {
      setState(() {
        _loading = false;
        _loadError =
            'El formato binario antiguo (.xls de Excel 97-2003) no es editable directamente. '
            'Puedes compartirlo o convertirlo a .xlsx para editarlo aquí.';
      });
      return;
    }

    try {
      final Uint8List bytes = await File(widget.document.path).readAsBytes();
      final SpreadsheetWorkbook wb = _isCsv
          ? OfficeCodecService.decodeCsv(bytes)
          : OfficeCodecService.decodeXlsx(bytes);
      if (!mounted) return;
      setState(() {
        _workbook = wb;
        _activeSheetIndex = 0;
        _selectedRow = 0;
        _selectedCol = 0;
        _formulaController.text = wb.sheets.first.getCell(0, 0).rawValue;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'No se pudo abrir esta hoja de cálculo: $e';
      });
    }
  }

  void _selectCell(int row, int col, {bool focusEditor = false}) {
    setState(() {
      _selectedRow = row;
      _selectedCol = col;
      _formulaController.text = _sheet.getCell(row, col).rawValue;
      _formulaController.selection = TextSelection.fromPosition(
        TextPosition(offset: _formulaController.text.length),
      );
    });
    if (focusEditor) {
      _formulaFocusNode.requestFocus();
    }
  }

  void _onFormulaChanged(String value) {
    setState(() {
      _sheet.setCell(_selectedRow, _selectedCol, rawValue: value);
      _isDirty = true;
    });
  }

  void _toggleBold() {
    final bool current = _sheet.getCell(_selectedRow, _selectedCol).bold;
    setState(() {
      _sheet.setCell(_selectedRow, _selectedCol, bold: !current);
      _isDirty = true;
    });
  }

  void _insertSumTemplate() {
    final String colLetter = SpreadsheetSheet.columnIndexToLetter(_selectedCol);
    final int endRow = _selectedRow > 0 ? _selectedRow : 1;
    final String formula = '=SUMA(${colLetter}1:$colLetter$endRow)';
    _formulaController.text = formula;
    _onFormulaChanged(formula);
    _formulaFocusNode.requestFocus();
  }

  void _clearSelectedCell() {
    _formulaController.clear();
    setState(() {
      _sheet.setCell(_selectedRow, _selectedCol, rawValue: '', bold: false);
      _isDirty = true;
    });
  }

  void _addRow() {
    setState(() {
      _sheet.addRow();
      _isDirty = true;
    });
  }

  void _addColumn() {
    setState(() {
      _sheet.addColumn();
      _isDirty = true;
    });
  }

  void _removeSelectedRow() {
    if (_sheet.rowCount <= 1) return;
    setState(() {
      _sheet.removeRow(_selectedRow);
      if (_selectedRow >= _sheet.rowCount) {
        _selectedRow = _sheet.rowCount - 1;
      }
      _formulaController.text = _sheet
          .getCell(_selectedRow, _selectedCol)
          .rawValue;
      _isDirty = true;
    });
  }

  void _removeSelectedColumn() {
    if (_sheet.colCount <= 1) return;
    setState(() {
      _sheet.removeColumn(_selectedCol);
      if (_selectedCol >= _sheet.colCount) {
        _selectedCol = _sheet.colCount - 1;
      }
      _formulaController.text = _sheet
          .getCell(_selectedRow, _selectedCol)
          .rawValue;
      _isDirty = true;
    });
  }

  void _addSheet() {
    if (_isCsv || _workbook == null) return;
    final int nextNum = _workbook!.sheets.length + 1;
    setState(() {
      _workbook!.sheets.add(SpreadsheetSheet(name: 'Hoja $nextNum'));
      _activeSheetIndex = _workbook!.sheets.length - 1;
      _selectedRow = 0;
      _selectedCol = 0;
      _formulaController.text = '';
      _isDirty = true;
    });
  }

  Future<void> _saveWorkbook() async {
    if (_workbook == null) return;
    try {
      final Uint8List outBytes = _isCsv
          ? OfficeCodecService.encodeCsv(_workbook!.sheets.first)
          : OfficeCodecService.encodeXlsx(_workbook!);

      await widget.storageService.overwriteDocumentBytes(
        module: widget.module,
        filePath: widget.document.path,
        bytes: outBytes,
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
        SnackBar(content: Text('Error al guardar hoja de cálculo: $e')),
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
          'Tienes cambios pendientes en esta hoja de cálculo. ¿Deseas guardarlos antes de salir?',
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
      await _saveWorkbook();
      if (mounted) Navigator.of(context).pop(true);
    } else if (action == 'discard') {
      if (mounted) Navigator.of(context).pop(_savedOnce);
    }
  }

  Future<void> _shareFile() async {
    if (_isDirty) await _saveWorkbook();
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
      title: 'Eliminar hoja de cálculo',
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

  @override
  Widget build(BuildContext context) {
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
                  color: AppColors.excelBadge.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.table_chart_rounded,
                  color: AppColors.excelBadge,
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
                          : '${widget.document.badgeLabel} • Editor de cálculo',
                      style: TextStyle(
                        fontSize: 11,
                        color: _isDirty
                            ? AppColors.excelBadge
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
            if (_workbook != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.excelBadge,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  onPressed: _saveWorkbook,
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
            : _buildSpreadsheetWorkspace(),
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
                  Icons.table_chart_outlined,
                  size: 48,
                  color: AppColors.excelBadge,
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

  Widget _buildSpreadsheetWorkspace() {
    final SpreadsheetSheet sheet = _sheet;
    final SpreadsheetCell activeCell = sheet.getCell(
      _selectedRow,
      _selectedCol,
    );
    final String activeRef = SpreadsheetSheet.cellAddress(
      _selectedRow,
      _selectedCol,
    );

    const double rowHeaderWidth = 48;
    const double cellWidth = 128;
    const double cellHeight = 38;
    final double totalGridWidth = rowHeaderWidth + (sheet.colCount * cellWidth);

    return Column(
      children: [
        // Barra de herramientas estilo Excel PC
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                _ExcelToolButton(
                  icon: Icons.format_bold_rounded,
                  label: 'Negrita',
                  active: activeCell.bold,
                  onTap: _toggleBold,
                ),
                const SizedBox(width: 6),
                _ExcelToolButton(
                  icon: Icons.functions_rounded,
                  label: '=SUMA',
                  onTap: _insertSumTemplate,
                ),
                const SizedBox(width: 6),
                _ExcelToolButton(
                  icon: Icons.add_box_outlined,
                  label: '+ Fila',
                  onTap: _addRow,
                ),
                const SizedBox(width: 6),
                _ExcelToolButton(
                  icon: Icons.view_column_outlined,
                  label: '+ Columna',
                  onTap: _addColumn,
                ),
                const SizedBox(width: 6),
                _ExcelToolButton(
                  icon: Icons.indeterminate_check_box_outlined,
                  label: '- Fila',
                  onTap: _removeSelectedRow,
                ),
                const SizedBox(width: 6),
                _ExcelToolButton(
                  icon: Icons.delete_sweep_outlined,
                  label: '- Columna',
                  onTap: _removeSelectedColumn,
                ),
                const SizedBox(width: 6),
                _ExcelToolButton(
                  icon: Icons.backspace_outlined,
                  label: 'Limpiar',
                  onTap: _clearSelectedCell,
                ),
              ],
            ),
          ),
        ),

        // Barra de fórmulas (fx) estilo PC
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          color: AppColors.background,
          child: Row(
            children: [
              Container(
                width: 58,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.excelBadge,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  activeRef,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'fx',
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                  fontSize: 15,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _formulaController,
                  focusNode: _formulaFocusNode,
                  onChanged: _onFormulaChanged,
                  onSubmitted: (_) {
                    final int nextRow = (_selectedRow + 1).clamp(
                      0,
                      sheet.rowCount - 1,
                    );
                    _selectCell(nextRow, _selectedCol, focusEditor: true);
                  },
                  style: const TextStyle(fontSize: 13.5),
                  decoration: const InputDecoration(
                    hintText: 'Texto, número o fórmula (ej: =SUMA(B2:B5))',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Cuadrícula scrollable horizontal y vertical
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            decoration: BoxDecoration(
              color: AppColors.cardWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.7)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Scrollbar(
              controller: _horizontalScroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _horizontalScroll,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: totalGridWidth,
                  child: Column(
                    children: [
                      // Encabezado fijo de columnas A, B, C...
                      Container(
                        height: 34,
                        color: AppColors.surfaceSoft.withValues(alpha: 0.8),
                        child: Row(
                          children: [
                            Container(
                              width: rowHeaderWidth,
                              height: 34,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                border: Border(
                                  right: BorderSide(color: AppColors.accent),
                                  bottom: BorderSide(color: AppColors.accent),
                                ),
                              ),
                              child: const Icon(
                                Icons.grid_on_rounded,
                                size: 15,
                                color: AppColors.primary,
                              ),
                            ),
                            for (int c = 0; c < sheet.colCount; c++)
                              Container(
                                width: cellWidth,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: c == _selectedCol
                                      ? AppColors.excelBadge.withValues(
                                          alpha: 0.16,
                                        )
                                      : Colors.transparent,
                                  border: const Border(
                                    right: BorderSide(
                                      color: AppColors.surfaceSoft,
                                    ),
                                    bottom: BorderSide(color: AppColors.accent),
                                  ),
                                ),
                                child: Text(
                                  SpreadsheetSheet.columnIndexToLetter(c),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                    color: c == _selectedCol
                                        ? AppColors.excelBadge
                                        : AppColors.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                      // Filas de celdas
                      Expanded(
                        child: Scrollbar(
                          controller: _verticalScroll,
                          thumbVisibility: true,
                          child: ListView.builder(
                            controller: _verticalScroll,
                            itemCount: sheet.rowCount,
                            itemExtent: cellHeight,
                            itemBuilder: (context, r) {
                              final bool isRowSelected = r == _selectedRow;
                              return Row(
                                children: [
                                  // Número de fila 1, 2, 3...
                                  Container(
                                    width: rowHeaderWidth,
                                    height: cellHeight,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: isRowSelected
                                          ? AppColors.excelBadge.withValues(
                                              alpha: 0.16,
                                            )
                                          : AppColors.background,
                                      border: const Border(
                                        right: BorderSide(
                                          color: AppColors.accent,
                                        ),
                                        bottom: BorderSide(
                                          color: AppColors.surfaceSoft,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      '${r + 1}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isRowSelected
                                            ? AppColors.excelBadge
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  for (int c = 0; c < sheet.colCount; c++)
                                    _buildGridCell(
                                      sheet: sheet,
                                      row: r,
                                      col: c,
                                      width: cellWidth,
                                      height: cellHeight,
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // Barra inferior de hojas (Hoja 1, Hoja 2, + Nueva hoja)
        if (!_isCsv)
          SafeArea(
            top: false,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                color: AppColors.cardWhite,
                border: Border(top: BorderSide(color: AppColors.surfaceSoft)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _workbook!.sheets.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, idx) {
                        final bool active = idx == _activeSheetIndex;
                        return Center(
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _activeSheetIndex = idx;
                                _selectedRow = 0;
                                _selectedCol = 0;
                                _formulaController.text = _sheet
                                    .getCell(0, 0)
                                    .rawValue;
                              });
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? AppColors.excelBadge.withValues(
                                        alpha: 0.14,
                                      )
                                    : AppColors.background,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: active
                                      ? AppColors.excelBadge
                                      : AppColors.surfaceSoft,
                                ),
                              ),
                              child: Text(
                                _workbook!.sheets[idx].name,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: active
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: active
                                      ? AppColors.excelBadge
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _addSheet,
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Hoja'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildGridCell({
    required SpreadsheetSheet sheet,
    required int row,
    required int col,
    required double width,
    required double height,
  }) {
    final bool isSelected = row == _selectedRow && col == _selectedCol;
    final SpreadsheetCell cell = sheet.getCell(row, col);
    final String displayed = sheet.displayValue(row, col);
    final bool isNumeric = double.tryParse(displayed) != null;

    return GestureDetector(
      onTap: () => _selectCell(row, col, focusEditor: isSelected),
      onDoubleTap: () => _selectCell(row, col, focusEditor: true),
      child: Container(
        width: width,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: isNumeric ? Alignment.centerRight : Alignment.centerLeft,
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.excelBadge.withValues(alpha: 0.08)
              : (row == 0 && cell.bold)
              ? AppColors.background
              : Colors.white,
          border: isSelected
              ? Border.all(color: AppColors.excelBadge, width: 2)
              : const Border(
                  right: BorderSide(color: AppColors.surfaceSoft),
                  bottom: BorderSide(color: AppColors.surfaceSoft),
                ),
        ),
        child: Text(
          displayed,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: cell.bold ? FontWeight.w700 : FontWeight.w400,
            color: displayed == '#ERROR'
                ? const Color(0xFFC94A4A)
                : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _ExcelToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ExcelToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.excelBadge : AppColors.background,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? AppColors.excelBadge : AppColors.surfaceSoft,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? Colors.white : AppColors.primary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
