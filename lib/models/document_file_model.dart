/// Representa un documento real (`.pdf` o `.txt`) almacenado dentro de un módulo.
class DocumentFile {
  final String name;
  final String path;

  /// Extensión en minúsculas sin punto: `pdf` o `txt`.
  final String extension;

  final int sizeBytes;
  final DateTime modifiedAt;

  /// Vista previa corta del texto (solo para archivos `.txt`, útil en vista Canvas).
  final String? textPreview;

  const DocumentFile({
    required this.name,
    required this.path,
    required this.extension,
    required this.sizeBytes,
    required this.modifiedAt,
    this.textPreview,
  });

  bool get isPdf => extension == 'pdf';
  bool get isTxt => extension == 'txt';

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    final double kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final double mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}
