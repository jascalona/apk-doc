/// Categorías principales de documentos soportados por ApkDoc.
enum DocumentCategory { pdf, image, excel, word, text }

/// Única fuente de verdad para extensiones soportadas en almacenamiento,
/// importación, filtros visuales y exportación/restauración `.zip`.
abstract final class DocumentExtensions {
  static const Set<String> pdf = {'pdf'};
  static const Set<String> text = {'txt'};
  static const Set<String> excel = {'xlsx', 'xls', 'csv'};
  static const Set<String> word = {'docx', 'doc'};
  static const Set<String> image = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
    'heic',
    'heif',
  };

  static final Set<String> all = {
    ...pdf,
    ...text,
    ...excel,
    ...word,
    ...image,
  };

  static final List<String> pickerList = all.toList()..sort();

  static DocumentCategory categoryForExtension(String ext) {
    final String lower = ext.toLowerCase();
    if (pdf.contains(lower)) return DocumentCategory.pdf;
    if (excel.contains(lower)) return DocumentCategory.excel;
    if (word.contains(lower)) return DocumentCategory.word;
    if (image.contains(lower)) return DocumentCategory.image;
    return DocumentCategory.text;
  }

  static String mimeTypeForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'txt':
        return 'text/plain';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'csv':
        return 'text/csv';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'doc':
        return 'application/msword';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'bmp':
        return 'image/bmp';
      case 'heic':
      case 'heif':
        return 'image/heic';
      default:
        return 'application/octet-stream';
    }
  }
}

/// Representa un documento real almacenado dentro de la carpeta de un módulo.
class DocumentFile {
  final String name;
  final String path;

  /// Extensión en minúsculas sin punto (ej. `pdf`, `xlsx`, `docx`, `jpg`, `txt`).
  final String extension;

  final int sizeBytes;
  final DateTime modifiedAt;

  /// Vista previa corta del texto (para `.txt`, útil en vista Canvas).
  final String? textPreview;

  const DocumentFile({
    required this.name,
    required this.path,
    required this.extension,
    required this.sizeBytes,
    required this.modifiedAt,
    this.textPreview,
  });

  DocumentCategory get category =>
      DocumentExtensions.categoryForExtension(extension);

  bool get isPdf => category == DocumentCategory.pdf;
  bool get isTxt => category == DocumentCategory.text;
  bool get isImage => category == DocumentCategory.image;
  bool get isExcel => category == DocumentCategory.excel;
  bool get isWord => category == DocumentCategory.word;

  String get badgeLabel => extension.toUpperCase();
  String get mimeType => DocumentExtensions.mimeTypeForExtension(extension);

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    final double kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final double mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}
