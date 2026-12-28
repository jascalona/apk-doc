import 'package:material_ui/material_ui.dart';

/// Utilidades de diseño responsivo optimizadas para teléfonos Android y
/// tablets de 11 pulgadas 2.5K (ej. Xiaomi Pad 2: 2560×1600 en horizontal y vertical).
abstract final class ResponsiveLayout {
  /// A partir de 780 dp de ancho (tablet 11" horizontal), el Sidebar se fija
  /// permanentemente a la izquierda y el área derecha actúa como espacio de trabajo.
  static const double dockedSidebarBreakpoint = 780;

  /// A partir de 600 dp (tablet vertical o pantalla dividida), se amplía el espaciado
  /// y se muestran más columnas.
  static const double tabletBreakpoint = 600;

  static bool useDockedSidebar(double width) =>
      width >= dockedSidebarBreakpoint;

  static bool isTabletWidth(double width) => width >= tabletBreakpoint;

  /// Calcula automáticamente el número ideal de columnas según el ancho disponible.
  static int gridColumnsForWidth(
    double availableWidth, {
    double minItemWidth = 190,
    int minColumns = 2,
    int maxColumns = 5,
  }) {
    final int computed = (availableWidth / minItemWidth).floor();
    return computed.clamp(minColumns, maxColumns);
  }

  /// Margen horizontal cómodo según tamaño de pantalla.
  static double horizontalPadding(double width) {
    if (width >= 1000) return 28;
    if (width >= tabletBreakpoint) return 24;
    return 18;
  }

  /// Verifica el ancho real actual del MediaQuery.
  static bool isWideScreen(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= dockedSidebarBreakpoint;
}
