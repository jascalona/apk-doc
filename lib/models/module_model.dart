import 'package:material_ui/material_ui.dart';

/// Opción disponible para el selector visual de íconos al crear un módulo.
class ModuleIconOption {
  final String key;
  final String label;
  final IconData icon;

  const ModuleIconOption({
    required this.key,
    required this.label,
    required this.icon,
  });
}

/// Catálogo fijo de íconos soportados.
/// Guardamos la clave de texto (`key`) en `module.json` para que Flutter pueda
/// reconstruir el ícono exacto sin depender de códigos internos de fuentes.
abstract final class ModuleIcons {
  static const List<ModuleIconOption> available = [
    ModuleIconOption(key: 'ac_unit', label: 'Clima / A/C', icon: Icons.ac_unit),
    ModuleIconOption(key: 'memory', label: 'Electrónica', icon: Icons.memory),
    ModuleIconOption(key: 'build', label: 'Mecánica', icon: Icons.build),
    ModuleIconOption(
      key: 'electrical_services',
      label: 'Electricidad',
      icon: Icons.electrical_services,
    ),
    ModuleIconOption(
      key: 'directions_car',
      label: 'Motor / Auto',
      icon: Icons.directions_car,
    ),
    ModuleIconOption(
      key: 'engineering',
      label: 'Ingeniería',
      icon: Icons.engineering,
    ),
    ModuleIconOption(
      key: 'plumbing',
      label: 'Hidráulica',
      icon: Icons.plumbing,
    ),
    ModuleIconOption(
      key: 'computer',
      label: 'Sistemas',
      icon: Icons.computer,
    ),
    ModuleIconOption(
      key: 'menu_book',
      label: 'Manuales',
      icon: Icons.menu_book,
    ),
    ModuleIconOption(key: 'folder', label: 'General', icon: Icons.folder),
  ];

  static IconData fromKey(String key) {
    for (final ModuleIconOption option in available) {
      if (option.key == key) return option.icon;
    }
    return Icons.folder;
  }
}

/// Representa un módulo de conocimiento respaldado por una carpeta real
/// dentro del sistema de archivos del dispositivo.
class DocModule {
  /// Nombre real de la carpeta en disco (ej. `aire_acondicionado`).
  final String folderName;

  /// Ruta absoluta a la carpeta del módulo en el dispositivo.
  final String directoryPath;

  /// Nombre visible elegido por el usuario (ej. `Aire Acondicionado`).
  final String name;

  /// Clave de texto del ícono guardada en `module.json`.
  final String iconKey;

  /// Cantidad de documentos soportados (`.pdf` y `.txt`) dentro de la carpeta.
  final int fileCount;

  /// Última fecha de modificación del módulo o sus documentos.
  final DateTime updatedAt;

  const DocModule({
    required this.folderName,
    required this.directoryPath,
    required this.name,
    required this.iconKey,
    required this.fileCount,
    required this.updatedAt,
  });

  IconData get icon => ModuleIcons.fromKey(iconKey);

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'iconKey': iconKey,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
}
