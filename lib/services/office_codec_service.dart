import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

// ============================================================================
// MODELO DE HOJA DE CÁLCULO (EXCEL .XLSX / .CSV)
// ============================================================================

class SpreadsheetCell {
  String rawValue;
  bool bold;

  SpreadsheetCell({this.rawValue = '', this.bold = false});

  SpreadsheetCell copyWith({String? rawValue, bool? bold}) {
    return SpreadsheetCell(
      rawValue: rawValue ?? this.rawValue,
      bold: bold ?? this.bold,
    );
  }
}

class SpreadsheetSheet {
  String name;
  int rowCount;
  int colCount;
  final Map<String, SpreadsheetCell> cells;

  SpreadsheetSheet({
    required this.name,
    this.rowCount = 20,
    this.colCount = 8,
    Map<String, SpreadsheetCell>? cells,
  }) : cells = cells ?? <String, SpreadsheetCell>{};

  static String cellKey(int row, int col) => '$row:$col';

  static String columnIndexToLetter(int index) {
    int n = index;
    String result = '';
    while (n >= 0) {
      result = String.fromCharCode(65 + (n % 26)) + result;
      n = (n ~/ 26) - 1;
    }
    return result;
  }

  static int columnLetterToIndex(String letters) {
    int index = 0;
    for (final int code in letters.toUpperCase().codeUnits) {
      index = index * 26 + (code - 64);
    }
    return index - 1;
  }

  static String cellAddress(int row, int col) =>
      '${columnIndexToLetter(col)}${row + 1}';

  static (int row, int col)? parseCellAddress(String ref) {
    final RegExpMatch? match = RegExp(
      r'^([A-Za-z]+)(\d+)$',
    ).firstMatch(ref.trim());
    if (match == null) return null;
    final int col = columnLetterToIndex(match.group(1)!);
    final int row = int.parse(match.group(2)!) - 1;
    if (row < 0 || col < 0) return null;
    return (row, col);
  }

  SpreadsheetCell getCell(int row, int col) {
    return cells[cellKey(row, col)] ?? SpreadsheetCell();
  }

  void setCell(int row, int col, {String? rawValue, bool? bold}) {
    final String key = cellKey(row, col);
    final SpreadsheetCell existing = cells[key] ?? SpreadsheetCell();
    final String nextValue = rawValue ?? existing.rawValue;
    final bool nextBold = bold ?? existing.bold;

    if (nextValue.isEmpty && !nextBold) {
      cells.remove(key);
      return;
    }

    if (row >= rowCount) rowCount = row + 1;
    if (col >= colCount) colCount = col + 1;
    cells[key] = SpreadsheetCell(rawValue: nextValue, bold: nextBold);
  }

  void addRow() => rowCount++;

  void addColumn() => colCount++;

  void removeRow(int targetRow) {
    if (rowCount <= 1 || targetRow < 0 || targetRow >= rowCount) return;
    final Map<String, SpreadsheetCell> shifted = <String, SpreadsheetCell>{};
    for (final MapEntry<String, SpreadsheetCell> entry in cells.entries) {
      final List<String> parts = entry.key.split(':');
      final int r = int.parse(parts[0]);
      final int c = int.parse(parts[1]);
      if (r == targetRow) continue;
      final int newRow = r > targetRow ? r - 1 : r;
      shifted[cellKey(newRow, c)] = entry.value;
    }
    cells
      ..clear()
      ..addAll(shifted);
    rowCount--;
  }

  void removeColumn(int targetCol) {
    if (colCount <= 1 || targetCol < 0 || targetCol >= colCount) return;
    final Map<String, SpreadsheetCell> shifted = <String, SpreadsheetCell>{};
    for (final MapEntry<String, SpreadsheetCell> entry in cells.entries) {
      final List<String> parts = entry.key.split(':');
      final int r = int.parse(parts[0]);
      final int c = int.parse(parts[1]);
      if (c == targetCol) continue;
      final int newCol = c > targetCol ? c - 1 : c;
      shifted[cellKey(r, newCol)] = entry.value;
    }
    cells
      ..clear()
      ..addAll(shifted);
    colCount--;
  }

  /// Evalúa fórmulas tipo Excel (`=SUMA(B2:B6)`, `=PROMEDIO(...)`, `=B2*C2`)
  /// y devuelve el valor listo para mostrar en la celda.
  String displayValue(int row, int col) {
    final String raw = getCell(row, col).rawValue;
    if (!raw.startsWith('=')) return raw;
    final double? numeric = _evaluateFormula(raw.substring(1), {
      cellKey(row, col),
    });
    if (numeric == null || numeric.isNaN || numeric.isInfinite) {
      return '#ERROR';
    }
    return _formatNumber(numeric);
  }

  double? evaluateNumeric(int row, int col, [Set<String>? visited]) {
    final String key = cellKey(row, col);
    final Set<String> seen = visited ?? <String>{};
    final String raw = getCell(row, col).rawValue.trim();
    if (raw.isEmpty) return 0;
    if (raw.startsWith('=')) {
      if (seen.contains(key)) return null;
      return _evaluateFormula(raw.substring(1), {...seen, key});
    }
    return double.tryParse(raw.replaceAll(',', '.'));
  }

  double? _evaluateFormula(String expression, Set<String> visited) {
    final String expr = expression.trim();
    if (expr.isEmpty) return 0;

    // Funciones de rango: SUMA / SUM, PROMEDIO / AVERAGE / AVG, MIN, MAX, CONTAR / COUNT
    final RegExpMatch? funcMatch = RegExp(
      r'^([A-Za-zÁÉÍÓÚáéíóú]+)\(([^()]+)\)$',
    ).firstMatch(expr);
    if (funcMatch != null) {
      final String fn = funcMatch.group(1)!.toUpperCase();
      final String argStr = funcMatch.group(2)!;
      final List<double> values = _collectRangeNumbers(argStr, visited);
      if (fn == 'SUM' || fn == 'SUMA') {
        return values.fold<double>(0, (a, b) => a + b);
      }
      if (fn == 'AVERAGE' || fn == 'AVG' || fn == 'PROMEDIO') {
        if (values.isEmpty) return 0;
        return values.fold<double>(0, (a, b) => a + b) / values.length;
      }
      if (fn == 'MIN') {
        if (values.isEmpty) return 0;
        return values.reduce(math.min);
      }
      if (fn == 'MAX') {
        if (values.isEmpty) return 0;
        return values.reduce(math.max);
      }
      if (fn == 'COUNT' || fn == 'CONTAR') {
        return values.length.toDouble();
      }
    }

    // Reemplazar referencias de celda (ej. B2*C2 + 10) por sus valores numéricos
    final String substituted = expr.replaceAllMapped(
      RegExp(r'\b([A-Za-z]+)(\d+)\b'),
      (match) {
        final (int, int)? coord = parseCellAddress(match.group(0)!);
        if (coord == null) return '0';
        final double? val = evaluateNumeric(coord.$1, coord.$2, visited);
        return (val ?? 0).toString();
      },
    );

    return _SimpleArithmeticParser(substituted).parse();
  }

  List<double> _collectRangeNumbers(String args, Set<String> visited) {
    final List<double> results = <double>[];
    final List<String> parts = args.split(RegExp(r'[,;]'));
    for (final String rawPart in parts) {
      final String part = rawPart.trim();
      if (part.isEmpty) continue;
      if (part.contains(':')) {
        final List<String> bounds = part.split(':');
        if (bounds.length != 2) continue;
        final (int, int)? start = parseCellAddress(bounds[0]);
        final (int, int)? end = parseCellAddress(bounds[1]);
        if (start == null || end == null) continue;
        final int rMin = math.min(start.$1, end.$1);
        final int rMax = math.max(start.$1, end.$1);
        final int cMin = math.min(start.$2, end.$2);
        final int cMax = math.max(start.$2, end.$2);
        for (int r = rMin; r <= rMax; r++) {
          for (int c = cMin; c <= cMax; c++) {
            final String cellRaw = getCell(r, c).rawValue.trim();
            if (cellRaw.isEmpty) continue;
            final double? v = evaluateNumeric(r, c, visited);
            if (v != null) results.add(v);
          }
        }
      } else {
        final (int, int)? coord = parseCellAddress(part);
        if (coord != null) {
          final String cellRaw = getCell(coord.$1, coord.$2).rawValue.trim();
          if (cellRaw.isNotEmpty) {
            final double? v = evaluateNumeric(coord.$1, coord.$2, visited);
            if (v != null) results.add(v);
          }
        } else {
          final double? literal = double.tryParse(part.replaceAll(',', '.'));
          if (literal != null) results.add(literal);
        }
      }
    }
    return results;
  }

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return double.parse(value.toStringAsFixed(4)).toString();
  }
}

class SpreadsheetWorkbook {
  final List<SpreadsheetSheet> sheets;

  SpreadsheetWorkbook({required this.sheets});

  factory SpreadsheetWorkbook.createDefault({String sheetName = 'Hoja 1'}) {
    final SpreadsheetSheet sheet = SpreadsheetSheet(
      name: sheetName,
      rowCount: 20,
      colCount: 8,
    );
    sheet.setCell(0, 0, rawValue: 'Concepto', bold: true);
    sheet.setCell(0, 1, rawValue: 'Cantidad', bold: true);
    sheet.setCell(0, 2, rawValue: 'Costo Unit.', bold: true);
    sheet.setCell(0, 3, rawValue: 'Total', bold: true);
    sheet.setCell(1, 0, rawValue: 'Ejemplo 1');
    sheet.setCell(1, 1, rawValue: '2');
    sheet.setCell(1, 2, rawValue: '15');
    sheet.setCell(1, 3, rawValue: '=B2*C2');
    sheet.setCell(2, 0, rawValue: 'Subtotal', bold: true);
    sheet.setCell(2, 3, rawValue: '=SUMA(D2:D2)', bold: true);
    return SpreadsheetWorkbook(sheets: [sheet]);
  }
}

// ============================================================================
// MODELO DE DOCUMENTO WORD (.DOCX)
// ============================================================================

enum WordBlockType { heading1, heading2, paragraph, bullet }

enum WordTextAlign { left, center, right }

class WordBlock {
  String text;
  WordBlockType type;
  bool bold;
  bool italic;
  bool underline;
  WordTextAlign align;
  double fontSize;

  WordBlock({
    this.text = '',
    this.type = WordBlockType.paragraph,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.align = WordTextAlign.left,
    this.fontSize = 14,
  });

  WordBlock copyWith({
    String? text,
    WordBlockType? type,
    bool? bold,
    bool? italic,
    bool? underline,
    WordTextAlign? align,
    double? fontSize,
  }) {
    return WordBlock(
      text: text ?? this.text,
      type: type ?? this.type,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      align: align ?? this.align,
      fontSize: fontSize ?? this.fontSize,
    );
  }
}

class WordDocumentData {
  final List<WordBlock> blocks;

  WordDocumentData({required this.blocks});

  factory WordDocumentData.createDefault({required String title}) {
    return WordDocumentData(
      blocks: [
        WordBlock(
          text: title,
          type: WordBlockType.heading1,
          bold: true,
          fontSize: 22,
        ),
        WordBlock(
          text: 'Resumen / Procedimiento',
          type: WordBlockType.heading2,
          bold: true,
          fontSize: 17,
        ),
        WordBlock(
          text:
              'Escribe aquí tu documento técnico. Usa la barra superior para dar formato de título, negrita, cursiva, subrayado, alineación o viñetas.',
          type: WordBlockType.paragraph,
          fontSize: 14,
        ),
        WordBlock(
          text: 'Primer punto clave del procedimiento',
          type: WordBlockType.bullet,
          fontSize: 14,
        ),
      ],
    );
  }
}

// ============================================================================
// CÓDEC OPENXML (EXCEL .XLSX / .CSV Y WORD .DOCX)
// ============================================================================

/// Codificador y decodificador estándar OpenXML (`.xlsx`, `.docx`) y `.csv`.
/// Produce archivos reales compatibles con Microsoft Office, LibreOffice y Google Workspace.
abstract final class OfficeCodecService {
  static const String _mainSpreadsheetNs =
      'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  static const String _relNs =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const String _pkgRelNs =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  static const String _wordNs =
      'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

  // --------------------------------------------------------------------------
  // EXCEL (.XLSX)
  // --------------------------------------------------------------------------

  static SpreadsheetWorkbook decodeXlsx(Uint8List bytes) {
    final Archive archive = ZipDecoder().decodeBytes(bytes);

    final Map<String, ArchiveFile> filesByPath = {
      for (final ArchiveFile f in archive.files)
        f.name.replaceAll('\\', '/'): f,
    };

    // 1. Leer tabla de cadenas compartidas (sharedStrings.xml) si existe
    final List<String> sharedStrings = <String>[];
    final ArchiveFile? ssFile = filesByPath['xl/sharedStrings.xml'];
    if (ssFile != null) {
      final XmlDocument ssDoc = XmlDocument.parse(
        utf8.decode(ssFile.content as List<int>, allowMalformed: true),
      );
      for (final XmlElement si in ssDoc.findAllElements(
        'si',
        namespaceUri: '*',
      )) {
        final String text = si
            .findAllElements('t', namespaceUri: '*')
            .map((t) => t.innerText)
            .join();
        sharedStrings.add(text);
      }
    }

    // 2. Detectar estilos con negrita en xl/styles.xml
    final Set<int> boldStyleIndices = <int>{};
    final ArchiveFile? stylesFile = filesByPath['xl/styles.xml'];
    if (stylesFile != null) {
      try {
        final XmlDocument stylesDoc = XmlDocument.parse(
          utf8.decode(stylesFile.content as List<int>, allowMalformed: true),
        );
        final Set<int> boldFontIds = <int>{};
        final XmlElement? fontsEl = stylesDoc
            .findAllElements('fonts', namespaceUri: '*')
            .firstOrNull;
        if (fontsEl != null) {
          int idx = 0;
          for (final XmlElement font in fontsEl.findElements(
            'font',
            namespaceUri: '*',
          )) {
            if (font.findElements('b', namespaceUri: '*').isNotEmpty) {
              boldFontIds.add(idx);
            }
            idx++;
          }
        }
        final XmlElement? cellXfsEl = stylesDoc
            .findAllElements('cellXfs', namespaceUri: '*')
            .firstOrNull;
        if (cellXfsEl != null) {
          int xfIdx = 0;
          for (final XmlElement xf in cellXfsEl.findElements(
            'xf',
            namespaceUri: '*',
          )) {
            final int? fontId = int.tryParse(xf.getAttribute('fontId') ?? '');
            if (fontId != null && boldFontIds.contains(fontId)) {
              boldStyleIndices.add(xfIdx);
            }
            xfIdx++;
          }
        }
      } catch (_) {}
    }

    // 3. Mapear relaciones rId -> ruta del worksheet
    final Map<String, String> relTargets = <String, String>{};
    final ArchiveFile? relsFile = filesByPath['xl/_rels/workbook.xml.rels'];
    if (relsFile != null) {
      final XmlDocument relsDoc = XmlDocument.parse(
        utf8.decode(relsFile.content as List<int>, allowMalformed: true),
      );
      for (final XmlElement rel in relsDoc.findAllElements(
        'Relationship',
        namespaceUri: '*',
      )) {
        final String? id = rel.getAttribute('Id');
        final String? target = rel.getAttribute('Target');
        if (id != null && target != null) {
          String normalized = target.replaceAll('\\', '/');
          if (normalized.startsWith('/')) {
            normalized = normalized.substring(1);
          } else if (!normalized.startsWith('xl/')) {
            normalized = 'xl/$normalized';
          }
          relTargets[id] = normalized;
        }
      }
    }

    // 4. Leer lista de hojas desde xl/workbook.xml
    final List<SpreadsheetSheet> sheets = <SpreadsheetSheet>[];
    final ArchiveFile? wbFile = filesByPath['xl/workbook.xml'];
    if (wbFile != null) {
      final XmlDocument wbDoc = XmlDocument.parse(
        utf8.decode(wbFile.content as List<int>, allowMalformed: true),
      );
      int fallbackIndex = 1;
      for (final XmlElement sheetEl in wbDoc.findAllElements(
        'sheet',
        namespaceUri: '*',
      )) {
        final String sheetName =
            sheetEl.getAttribute('name') ?? 'Hoja $fallbackIndex';
        final String? rId =
            sheetEl.getAttribute('id', namespaceUri: _relNs) ??
            sheetEl.getAttribute('r:id');
        final String sheetPath =
            (rId != null ? relTargets[rId] : null) ??
            'xl/worksheets/sheet$fallbackIndex.xml';
        fallbackIndex++;

        final ArchiveFile? wsFile = filesByPath[sheetPath];
        final SpreadsheetSheet sheet = _parseWorksheetXml(
          sheetName: sheetName,
          wsFile: wsFile,
          sharedStrings: sharedStrings,
          boldStyleIndices: boldStyleIndices,
        );
        sheets.add(sheet);
      }
    }

    if (sheets.isEmpty) {
      return SpreadsheetWorkbook(sheets: [SpreadsheetSheet(name: 'Hoja 1')]);
    }
    return SpreadsheetWorkbook(sheets: sheets);
  }

  static SpreadsheetSheet _parseWorksheetXml({
    required String sheetName,
    required ArchiveFile? wsFile,
    required List<String> sharedStrings,
    required Set<int> boldStyleIndices,
  }) {
    final SpreadsheetSheet sheet = SpreadsheetSheet(
      name: sheetName,
      rowCount: 20,
      colCount: 8,
    );
    if (wsFile == null) return sheet;

    final XmlDocument wsDoc = XmlDocument.parse(
      utf8.decode(wsFile.content as List<int>, allowMalformed: true),
    );

    int maxRow = 19;
    int maxCol = 7;

    for (final XmlElement cEl in wsDoc.findAllElements('c', namespaceUri: '*')) {
      final String? ref = cEl.getAttribute('r');
      if (ref == null) continue;
      final (int, int)? coord = SpreadsheetSheet.parseCellAddress(ref);
      if (coord == null) continue;
      final int row = coord.$1;
      final int col = coord.$2;

      final String type = cEl.getAttribute('t') ?? '';
      final int? styleIdx = int.tryParse(cEl.getAttribute('s') ?? '');
      final bool isBold =
          styleIdx != null && boldStyleIndices.contains(styleIdx);

      String rawValue = '';
      final XmlElement? formulaEl =
          cEl.findElements('f', namespaceUri: '*').firstOrNull;
      if (formulaEl != null && formulaEl.innerText.trim().isNotEmpty) {
        rawValue = '=${formulaEl.innerText.trim()}';
      } else if (type == 's') {
        final XmlElement? vEl =
            cEl.findElements('v', namespaceUri: '*').firstOrNull;
        final int? idx = int.tryParse(vEl?.innerText.trim() ?? '');
        if (idx != null && idx >= 0 && idx < sharedStrings.length) {
          rawValue = sharedStrings[idx];
        }
      } else if (type == 'inlineStr') {
        rawValue = cEl
            .findAllElements('t', namespaceUri: '*')
            .map((t) => t.innerText)
            .join();
      } else if (type == 'b') {
        final String v =
            cEl.findElements('v', namespaceUri: '*').firstOrNull?.innerText.trim() ??
            '';
        rawValue = v == '1' ? 'VERDADERO' : 'FALSO';
      } else {
        rawValue =
            cEl.findElements('v', namespaceUri: '*').firstOrNull?.innerText ??
            '';
      }

      if (rawValue.isNotEmpty || isBold) {
        sheet.setCell(row, col, rawValue: rawValue, bold: isBold);
        if (row > maxRow) maxRow = row;
        if (col > maxCol) maxCol = col;
      }
    }

    sheet.rowCount = math.max(sheet.rowCount, maxRow + 6);
    sheet.colCount = math.max(sheet.colCount, maxCol + 2);
    return sheet;
  }

  static Uint8List encodeXlsx(SpreadsheetWorkbook workbook) {
    final Archive archive = Archive();
    final List<SpreadsheetSheet> sheets = workbook.sheets.isEmpty
        ? [SpreadsheetSheet(name: 'Hoja 1')]
        : workbook.sheets;

    // 1. [Content_Types].xml
    final StringBuffer overrides = StringBuffer();
    for (int i = 0; i < sheets.length; i++) {
      overrides.writeln(
        '  <Override PartName="/xl/worksheets/sheet${i + 1}.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
      );
    }
    _addUtf8Entry(
      archive,
      '[Content_Types].xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
$overrides</Types>''',
    );

    // 2. _rels/.rels
    _addUtf8Entry(
      archive,
      '_rels/.rels',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="$_pkgRelNs">
  <Relationship Id="rId1" Type="$_relNs/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''',
    );

    // 3. xl/workbook.xml & xl/_rels/workbook.xml.rels
    final StringBuffer wbSheetsXml = StringBuffer();
    final StringBuffer wbRelsXml = StringBuffer();
    for (int i = 0; i < sheets.length; i++) {
      final int sheetNum = i + 1;
      final String escapedName = _xmlEscape(
        sheets[i].name.trim().isEmpty ? 'Hoja $sheetNum' : sheets[i].name,
      );
      wbSheetsXml.writeln(
        '    <sheet name="$escapedName" sheetId="$sheetNum" r:id="rId$sheetNum"/>',
      );
      wbRelsXml.writeln(
        '  <Relationship Id="rId$sheetNum" Type="$_relNs/worksheet" Target="worksheets/sheet$sheetNum.xml"/>',
      );
    }
    final int stylesRelId = sheets.length + 1;
    wbRelsXml.writeln(
      '  <Relationship Id="rId$stylesRelId" Type="$_relNs/styles" Target="styles.xml"/>',
    );

    _addUtf8Entry(
      archive,
      'xl/workbook.xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="$_mainSpreadsheetNs" xmlns:r="$_relNs">
  <sheets>
$wbSheetsXml  </sheets>
</workbook>''',
    );

    _addUtf8Entry(
      archive,
      'xl/_rels/workbook.xml.rels',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="$_pkgRelNs">
$wbRelsXml</Relationships>''',
    );

    // 4. xl/styles.xml (style 0 = normal, style 1 = bold)
    _addUtf8Entry(
      archive,
      'xl/styles.xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="$_mainSpreadsheetNs">
  <fonts count="2">
    <font><sz val="11"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><name val="Calibri"/></font>
  </fonts>
  <fills count="2">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
  </fills>
  <borders count="1">
    <border><left/><right/><top/><bottom/><diagonal/></border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="2">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>
  </cellXfs>
</styleSheet>''',
    );

    // 5. xl/worksheets/sheetN.xml
    for (int i = 0; i < sheets.length; i++) {
      final SpreadsheetSheet sheet = sheets[i];
      final Map<int, List<int>> rowsToCols = <int, List<int>>{};

      for (final String key in sheet.cells.keys) {
        final List<String> parts = key.split(':');
        final int r = int.parse(parts[0]);
        final int c = int.parse(parts[1]);
        rowsToCols.putIfAbsent(r, () => <int>[]).add(c);
      }

      final List<int> sortedRows = rowsToCols.keys.toList()..sort();
      final StringBuffer rowsXml = StringBuffer();

      for (final int r in sortedRows) {
        final List<int> cols = rowsToCols[r]!..sort();
        rowsXml.writeln('    <row r="${r + 1}">');
        for (final int c in cols) {
          final SpreadsheetCell cell = sheet.getCell(r, c);
          final String ref = SpreadsheetSheet.cellAddress(r, c);
          final String styleAttr = cell.bold ? ' s="1"' : '';
          final String raw = cell.rawValue;

          if (raw.startsWith('=') && raw.length > 1) {
            final String ooxmlFormula = _toOoxmlFormula(raw.substring(1));
            final double? cached = sheet.evaluateNumeric(r, c);
            final String cachedXml = cached != null ? '<v>$cached</v>' : '';
            rowsXml.writeln(
              '      <c r="$ref"$styleAttr><f>${_xmlEscape(ooxmlFormula)}</f>$cachedXml</c>',
            );
          } else {
            final double? asNum = double.tryParse(raw.trim());
            if (raw.trim().isNotEmpty && asNum != null) {
              rowsXml.writeln(
                '      <c r="$ref"$styleAttr><v>${raw.trim()}</v></c>',
              );
            } else {
              rowsXml.writeln(
                '      <c r="$ref"$styleAttr t="inlineStr"><is><t xml:space="preserve">${_xmlEscape(raw)}</t></is></c>',
              );
            }
          }
        }
        rowsXml.writeln('    </row>');
      }

      _addUtf8Entry(
        archive,
        'xl/worksheets/sheet${i + 1}.xml',
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="$_mainSpreadsheetNs">
  <sheetData>
$rowsXml  </sheetData>
</worksheet>''',
      );
    }

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _toOoxmlFormula(String formula) {
    return formula
        .replaceAllMapped(
          RegExp(r'\bSUMA\(', caseSensitive: false),
          (_) => 'SUM(',
        )
        .replaceAllMapped(
          RegExp(r'\bPROMEDIO\(', caseSensitive: false),
          (_) => 'AVERAGE(',
        )
        .replaceAllMapped(
          RegExp(r'\bCONTAR\(', caseSensitive: false),
          (_) => 'COUNT(',
        );
  }

  // --------------------------------------------------------------------------
  // CSV
  // --------------------------------------------------------------------------

  static SpreadsheetWorkbook decodeCsv(Uint8List bytes) {
    final String text = utf8.decode(bytes, allowMalformed: true);
    final List<String> lines = const LineSplitter().convert(text);
    final String delimiter = _detectCsvDelimiter(lines);

    final SpreadsheetSheet sheet = SpreadsheetSheet(
      name: 'Datos CSV',
      rowCount: math.max(20, lines.length + 5),
      colCount: 8,
    );

    int maxCol = 7;
    for (int r = 0; r < lines.length; r++) {
      final List<String> fields = _parseCsvLine(lines[r], delimiter);
      for (int c = 0; c < fields.length; c++) {
        if (fields[c].isNotEmpty) {
          sheet.setCell(r, c, rawValue: fields[c], bold: r == 0);
          if (c > maxCol) maxCol = c;
        }
      }
    }
    sheet.colCount = math.max(sheet.colCount, maxCol + 2);
    return SpreadsheetWorkbook(sheets: [sheet]);
  }

  static Uint8List encodeCsv(SpreadsheetSheet sheet) {
    int maxRow = -1;
    int maxCol = -1;
    for (final String key in sheet.cells.keys) {
      final List<String> parts = key.split(':');
      final int r = int.parse(parts[0]);
      final int c = int.parse(parts[1]);
      if (r > maxRow) maxRow = r;
      if (c > maxCol) maxCol = c;
    }
    if (maxRow < 0 || maxCol < 0) {
      return Uint8List(0);
    }

    final StringBuffer out = StringBuffer();
    for (int r = 0; r <= maxRow; r++) {
      final List<String> rowValues = <String>[];
      for (int c = 0; c <= maxCol; c++) {
        final String v = sheet.getCell(r, c).rawValue;
        if (v.contains(',') || v.contains('"') || v.contains('\n')) {
          rowValues.add('"${v.replaceAll('"', '""')}"');
        } else {
          rowValues.add(v);
        }
      }
      out.writeln(rowValues.join(','));
    }
    return Uint8List.fromList(utf8.encode(out.toString()));
  }

  static String _detectCsvDelimiter(List<String> lines) {
    final String sample = lines.take(5).join('\n');
    final int commas = ','.allMatches(sample).length;
    final int semicolons = ';'.allMatches(sample).length;
    return semicolons > commas ? ';' : ',';
  }

  static List<String> _parseCsvLine(String line, String delimiter) {
    final List<String> result = <String>[];
    final StringBuffer current = StringBuffer();
    bool inQuotes = false;
    final int delimCode = delimiter.codeUnitAt(0);

    for (int i = 0; i < line.length; i++) {
      final int ch = line.codeUnitAt(i);
      if (ch == 34) {
        if (inQuotes && i + 1 < line.length && line.codeUnitAt(i + 1) == 34) {
          current.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delimCode && !inQuotes) {
        result.add(current.toString());
        current.clear();
      } else {
        current.writeCharCode(ch);
      }
    }
    result.add(current.toString());
    return result;
  }

  // --------------------------------------------------------------------------
  // WORD (.DOCX)
  // --------------------------------------------------------------------------

  static WordDocumentData decodeDocx(Uint8List bytes) {
    final Archive archive = ZipDecoder().decodeBytes(bytes);
    final ArchiveFile? docFile = archive.files.where((f) {
      return f.name.replaceAll('\\', '/') == 'word/document.xml';
    }).firstOrNull;

    if (docFile == null) {
      throw const FormatException(
        'No se encontró word/document.xml dentro del archivo .docx.',
      );
    }

    final XmlDocument xmlDoc = XmlDocument.parse(
      utf8.decode(docFile.content as List<int>, allowMalformed: true),
    );
    final XmlElement? body = xmlDoc
        .findAllElements('body', namespaceUri: '*')
        .firstOrNull;
    if (body == null) {
      return WordDocumentData(blocks: [WordBlock()]);
    }

    final List<WordBlock> blocks = <WordBlock>[];
    for (final XmlElement child in body.childElements) {
      if (child.localName == 'p') {
        blocks.add(_parseWordParagraph(child));
      } else if (child.localName == 'tbl') {
        for (final XmlElement row in child.findElements(
          'tr',
          namespaceUri: '*',
        )) {
          final List<String> cellsText = <String>[];
          for (final XmlElement tc in row.findElements(
            'tc',
            namespaceUri: '*',
          )) {
            final String cellText = tc
                .findAllElements('t', namespaceUri: '*')
                .map((t) => t.innerText)
                .join()
                .trim();
            cellsText.add(cellText);
          }
          if (cellsText.any((s) => s.isNotEmpty)) {
            blocks.add(
              WordBlock(
                text: cellsText.join('  |  '),
                type: WordBlockType.paragraph,
                fontSize: 13.5,
              ),
            );
          }
        }
      }
    }

    if (blocks.isEmpty) {
      blocks.add(WordBlock());
    }
    return WordDocumentData(blocks: blocks);
  }

  static WordBlock _parseWordParagraph(XmlElement pEl) {
    WordBlockType type = WordBlockType.paragraph;
    WordTextAlign align = WordTextAlign.left;
    bool bold = false;
    bool italic = false;
    bool underline = false;
    double fontSize = 14;

    final XmlElement? pPr = pEl
        .findElements('pPr', namespaceUri: '*')
        .firstOrNull;
    if (pPr != null) {
      final XmlElement? pStyleEl = pPr
          .findElements('pStyle', namespaceUri: '*')
          .firstOrNull;
      final String? styleVal =
          pStyleEl?.getAttribute('val', namespaceUri: _wordNs) ??
          pStyleEl?.getAttribute('val') ??
          pStyleEl?.getAttribute('w:val');
      if (styleVal != null) {
        final String lower = styleVal.toLowerCase();
        if (lower.contains('heading1') ||
            lower.contains('title') ||
            lower.contains('titulo1') ||
            lower == '1') {
          type = WordBlockType.heading1;
          bold = true;
          fontSize = 22;
        } else if (lower.contains('heading2') ||
            lower.contains('subtitle') ||
            lower.contains('titulo2') ||
            lower == '2') {
          type = WordBlockType.heading2;
          bold = true;
          fontSize = 17;
        } else if (lower.contains('list')) {
          type = WordBlockType.bullet;
        }
      }

      if (pPr.findElements('numPr', namespaceUri: '*').isNotEmpty) {
        type = WordBlockType.bullet;
      }

      final XmlElement? jcEl = pPr
          .findElements('jc', namespaceUri: '*')
          .firstOrNull;
      final String? jcVal =
          jcEl?.getAttribute('val', namespaceUri: _wordNs) ??
          jcEl?.getAttribute('val') ??
          jcEl?.getAttribute('w:val');
      if (jcVal == 'center') align = WordTextAlign.center;
      if (jcVal == 'right') align = WordTextAlign.right;
    }

    final StringBuffer textBuf = StringBuffer();
    bool inspectedFirstRun = false;

    for (final XmlElement rEl in pEl.findElements('r', namespaceUri: '*')) {
      if (!inspectedFirstRun) {
        final XmlElement? rPr = rEl
            .findElements('rPr', namespaceUri: '*')
            .firstOrNull;
        if (rPr != null) {
          if (rPr.findElements('b', namespaceUri: '*').isNotEmpty) bold = true;
          if (rPr.findElements('i', namespaceUri: '*').isNotEmpty) {
            italic = true;
          }
          if (rPr.findElements('u', namespaceUri: '*').isNotEmpty) {
            underline = true;
          }
          final XmlElement? szEl = rPr
              .findElements('sz', namespaceUri: '*')
              .firstOrNull;
          final String? szVal =
              szEl?.getAttribute('val', namespaceUri: _wordNs) ??
              szEl?.getAttribute('val') ??
              szEl?.getAttribute('w:val');
          final double? halfPts = double.tryParse(szVal ?? '');
          if (halfPts != null && halfPts >= 16) {
            fontSize = (halfPts / 2.0).clamp(11.0, 28.0);
          }
        }
        inspectedFirstRun = true;
      }
      for (final XmlElement node in rEl.childElements) {
        if (node.localName == 't') {
          textBuf.write(node.innerText);
        } else if (node.localName == 'tab') {
          textBuf.write('    ');
        } else if (node.localName == 'br') {
          textBuf.write('\n');
        }
      }
    }

    String text = textBuf.toString();
    if (text.startsWith('• ')) {
      type = WordBlockType.bullet;
      text = text.substring(2);
    }

    return WordBlock(
      text: text,
      type: type,
      bold: bold,
      italic: italic,
      underline: underline,
      align: align,
      fontSize: fontSize,
    );
  }

  static Uint8List encodeDocx(WordDocumentData document) {
    final Archive archive = Archive();

    _addUtf8Entry(
      archive,
      '[Content_Types].xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
</Types>''',
    );

    _addUtf8Entry(
      archive,
      '_rels/.rels',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="$_pkgRelNs">
  <Relationship Id="rId1" Type="$_relNs/officeDocument" Target="word/document.xml"/>
</Relationships>''',
    );

    _addUtf8Entry(
      archive,
      'word/_rels/document.xml.rels',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="$_pkgRelNs">
  <Relationship Id="rId1" Type="$_relNs/styles" Target="styles.xml"/>
</Relationships>''',
    );

    _addUtf8Entry(
      archive,
      'word/styles.xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="$_wordNs">
  <w:style w:type="paragraph" w:default="1" w:styleId="Normal">
    <w:name w:val="Normal"/>
    <w:rPr><w:sz w:val="28"/><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading1">
    <w:name w:val="heading 1"/>
    <w:basedOn w:val="Normal"/>
    <w:rPr><w:b/><w:color w:val="424874"/><w:sz w:val="44"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading2">
    <w:name w:val="heading 2"/>
    <w:basedOn w:val="Normal"/>
    <w:rPr><w:b/><w:color w:val="424874"/><w:sz w:val="34"/></w:rPr>
  </w:style>
</w:styles>''',
    );

    final StringBuffer bodyXml = StringBuffer();
    for (final WordBlock block in document.blocks) {
      final StringBuffer pPr = StringBuffer();
      if (block.type == WordBlockType.heading1) {
        pPr.write('<w:pStyle w:val="Heading1"/>');
      } else if (block.type == WordBlockType.heading2) {
        pPr.write('<w:pStyle w:val="Heading2"/>');
      }
      if (block.align == WordTextAlign.center) {
        pPr.write('<w:jc w:val="center"/>');
      } else if (block.align == WordTextAlign.right) {
        pPr.write('<w:jc w:val="right"/>');
      }
      if (block.type == WordBlockType.bullet) {
        pPr.write('<w:ind w:left="360"/>');
      }

      final StringBuffer rPr = StringBuffer();
      if (block.bold ||
          block.type == WordBlockType.heading1 ||
          block.type == WordBlockType.heading2) {
        rPr.write('<w:b/>');
      }
      if (block.italic) rPr.write('<w:i/>');
      if (block.underline) rPr.write('<w:u w:val="single"/>');
      final int halfPoints = (block.fontSize * 2).round();
      rPr.write('<w:sz w:val="$halfPoints"/>');

      final String prefix = block.type == WordBlockType.bullet ? '• ' : '';
      final String content = _xmlEscape('$prefix${block.text}');

      bodyXml.writeln('    <w:p>');
      if (pPr.isNotEmpty) {
        bodyXml.writeln('      <w:pPr>$pPr</w:pPr>');
      }
      bodyXml.writeln(
        '      <w:r><w:rPr>$rPr</w:rPr><w:t xml:space="preserve">$content</w:t></w:r>',
      );
      bodyXml.writeln('    </w:p>');
    }

    _addUtf8Entry(
      archive,
      'word/document.xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="$_wordNs">
  <w:body>
$bodyXml    <w:sectPr/>
  </w:body>
</w:document>''',
    );

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  // --------------------------------------------------------------------------
  // UTILIDADES XML / ZIP
  // --------------------------------------------------------------------------

  static void _addUtf8Entry(Archive archive, String path, String content) {
    final List<int> bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  static String _xmlEscape(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}

/// Evaluador aritmético liviano para fórmulas de Excel (`+`, `-`, `*`, `/`, paréntesis).
class _SimpleArithmeticParser {
  final String _input;
  int _pos = 0;

  _SimpleArithmeticParser(String raw) : _input = raw.replaceAll(' ', '');

  double? parse() {
    try {
      final double value = _parseAddSub();
      if (_pos != _input.length) return null;
      return value;
    } catch (_) {
      return null;
    }
  }

  double _parseAddSub() {
    double left = _parseMulDiv();
    while (_pos < _input.length) {
      final String ch = _input[_pos];
      if (ch == '+') {
        _pos++;
        left += _parseMulDiv();
      } else if (ch == '-') {
        _pos++;
        left -= _parseMulDiv();
      } else {
        break;
      }
    }
    return left;
  }

  double _parseMulDiv() {
    double left = _parseUnary();
    while (_pos < _input.length) {
      final String ch = _input[_pos];
      if (ch == '*') {
        _pos++;
        left *= _parseUnary();
      } else if (ch == '/') {
        _pos++;
        final double right = _parseUnary();
        if (right == 0) throw StateError('División por cero');
        left /= right;
      } else {
        break;
      }
    }
    return left;
  }

  double _parseUnary() {
    if (_pos < _input.length && _input[_pos] == '-') {
      _pos++;
      return -_parseUnary();
    }
    if (_pos < _input.length && _input[_pos] == '+') {
      _pos++;
      return _parseUnary();
    }
    return _parsePrimary();
  }

  double _parsePrimary() {
    if (_pos < _input.length && _input[_pos] == '(') {
      _pos++;
      final double val = _parseAddSub();
      if (_pos >= _input.length || _input[_pos] != ')') {
        throw const FormatException('Falta paréntesis de cierre');
      }
      _pos++;
      return val;
    }

    final int start = _pos;
    while (_pos < _input.length &&
        (RegExp(r'[0-9.]').hasMatch(_input[_pos]))) {
      _pos++;
    }
    if (start == _pos) {
      throw const FormatException('Número esperado');
    }
    return double.parse(_input.substring(start, _pos));
  }
}
