import 'package:material_ui/material_ui.dart';

/// Opción disponible para el selector visual de íconos al crear o editar un módulo.
class ModuleIconOption {
  final String key;
  final String label;
  final String category;
  final IconData icon;

  const ModuleIconOption({
    required this.key,
    required this.label,
    required this.category,
    required this.icon,
  });
}

/// Catálogo amplio de íconos organizados por categoría.
/// Guardamos la clave de texto (`key`) en `module.json` para reconstruir el ícono
/// exacto de forma segura incluso al exportar y restaurar respaldos `.zip`.
abstract final class ModuleIcons {
  static const List<String> categories = [
    'Todos',
    'Clima y Hogar',
    'Electrónica',
    'Mecánica',
    'Software',
    'General',
  ];

  static const List<ModuleIconOption> available = [
    // Clima y Hogar
    ModuleIconOption(
      key: 'ac_unit',
      label: 'Clima / A/C',
      category: 'Clima y Hogar',
      icon: Icons.ac_unit,
    ),
    ModuleIconOption(
      key: 'thermostat',
      label: 'Refrigeración',
      category: 'Clima y Hogar',
      icon: Icons.thermostat,
    ),
    ModuleIconOption(
      key: 'plumbing',
      label: 'Hidráulica',
      category: 'Clima y Hogar',
      icon: Icons.plumbing,
    ),
    ModuleIconOption(
      key: 'solar_power',
      label: 'Energía Solar',
      category: 'Clima y Hogar',
      icon: Icons.solar_power,
    ),
    ModuleIconOption(
      key: 'home_repair_service',
      label: 'Mantenimiento',
      category: 'Clima y Hogar',
      icon: Icons.home_repair_service,
    ),
    ModuleIconOption(
      key: 'water_drop',
      label: 'Fontanería',
      category: 'Clima y Hogar',
      icon: Icons.water_drop,
    ),

    // Electrónica y Electricidad
    ModuleIconOption(
      key: 'memory',
      label: 'Electrónica',
      category: 'Electrónica',
      icon: Icons.memory,
    ),
    ModuleIconOption(
      key: 'electrical_services',
      label: 'Electricidad',
      category: 'Electrónica',
      icon: Icons.electrical_services,
    ),
    ModuleIconOption(
      key: 'bolt',
      label: 'Alta Tensión',
      category: 'Electrónica',
      icon: Icons.bolt,
    ),
    ModuleIconOption(
      key: 'developer_board',
      label: 'Placas / PCB',
      category: 'Electrónica',
      icon: Icons.developer_board,
    ),
    ModuleIconOption(
      key: 'sensors',
      label: 'Sensores / IoT',
      category: 'Electrónica',
      icon: Icons.sensors,
    ),
    ModuleIconOption(
      key: 'battery_charging_full',
      label: 'Baterías',
      category: 'Electrónica',
      icon: Icons.battery_charging_full,
    ),

    // Mecánica y Automotriz
    ModuleIconOption(
      key: 'build',
      label: 'Mecánica',
      category: 'Mecánica',
      icon: Icons.build,
    ),
    ModuleIconOption(
      key: 'directions_car',
      label: 'Motor / Auto',
      category: 'Mecánica',
      icon: Icons.directions_car,
    ),
    ModuleIconOption(
      key: 'two_wheeler',
      label: 'Motos',
      category: 'Mecánica',
      icon: Icons.two_wheeler,
    ),
    ModuleIconOption(
      key: 'engineering',
      label: 'Ingeniería',
      category: 'Mecánica',
      icon: Icons.engineering,
    ),
    ModuleIconOption(
      key: 'precision_manufacturing',
      label: 'Maquinaria',
      category: 'Mecánica',
      icon: Icons.precision_manufacturing,
    ),
    ModuleIconOption(
      key: 'handyman',
      label: 'Herramientas',
      category: 'Mecánica',
      icon: Icons.handyman,
    ),

    // Software y Sistemas
    ModuleIconOption(
      key: 'computer',
      label: 'Sistemas',
      category: 'Software',
      icon: Icons.computer,
    ),
    ModuleIconOption(
      key: 'code',
      label: 'Programación',
      category: 'Software',
      icon: Icons.code,
    ),
    ModuleIconOption(
      key: 'phone_android',
      label: 'Móviles / App',
      category: 'Software',
      icon: Icons.phone_android,
    ),
    ModuleIconOption(
      key: 'terminal',
      label: 'Linux / CLI',
      category: 'Software',
      icon: Icons.terminal,
    ),
    ModuleIconOption(
      key: 'router',
      label: 'Redes',
      category: 'Software',
      icon: Icons.router,
    ),
    ModuleIconOption(
      key: 'storage',
      label: 'Servidores',
      category: 'Software',
      icon: Icons.storage,
    ),
    ModuleIconOption(
      key: 'security',
      label: 'Seguridad',
      category: 'Software',
      icon: Icons.security,
    ),
    ModuleIconOption(
      key: 'cloud',
      label: 'Nube / Cloud',
      category: 'Software',
      icon: Icons.cloud,
    ),

    // Estudio, Documentación y General
    ModuleIconOption(
      key: 'menu_book',
      label: 'Manuales',
      category: 'General',
      icon: Icons.menu_book,
    ),
    ModuleIconOption(
      key: 'school',
      label: 'Cursos',
      category: 'General',
      icon: Icons.school,
    ),
    ModuleIconOption(
      key: 'architecture',
      label: 'Planos',
      category: 'General',
      icon: Icons.architecture,
    ),
    ModuleIconOption(
      key: 'science',
      label: 'Laboratorio',
      category: 'General',
      icon: Icons.science,
    ),
    ModuleIconOption(
      key: 'calculate',
      label: 'Cálculos',
      category: 'General',
      icon: Icons.calculate,
    ),
    ModuleIconOption(
      key: 'receipt_long',
      label: 'Protocolos',
      category: 'General',
      icon: Icons.receipt_long,
    ),
    ModuleIconOption(
      key: 'inventory_2',
      label: 'Inventario',
      category: 'General',
      icon: Icons.inventory_2,
    ),
    ModuleIconOption(
      key: 'medical_services',
      label: 'Salud / Aux.',
      category: 'General',
      icon: Icons.medical_services,
    ),
    ModuleIconOption(
      key: 'photo_camera',
      label: 'Audio / Video',
      category: 'General',
      icon: Icons.photo_camera,
    ),
    ModuleIconOption(
      key: 'folder',
      label: 'General',
      category: 'General',
      icon: Icons.folder,
    ),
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
