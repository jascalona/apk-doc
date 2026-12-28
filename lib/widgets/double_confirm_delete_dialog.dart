import 'package:apk_doc/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Diálogo de **doble confirmación en 2 pasos** para evitar borrados accidentales
/// de archivos (`.pdf` / `.txt`) o módulos completos en pantallas táctiles.
///
/// - Paso 1: Confirmación inicial mostrando el elemento afectado.
/// - Paso 2: Confirmación final que exige marcar una casilla de verificación
///   antes de habilitar el botón rojo "Eliminar definitivamente".
Future<bool> showDoubleConfirmDeleteDialog({
  required BuildContext context,
  required String title,
  required String itemName,
  required String stepOneDescription,
  required String stepTwoCheckboxLabel,
}) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DoubleConfirmDeleteDialog(
      title: title,
      itemName: itemName,
      stepOneDescription: stepOneDescription,
      stepTwoCheckboxLabel: stepTwoCheckboxLabel,
    ),
  );
  return confirmed == true;
}

class _DoubleConfirmDeleteDialog extends StatefulWidget {
  final String title;
  final String itemName;
  final String stepOneDescription;
  final String stepTwoCheckboxLabel;

  const _DoubleConfirmDeleteDialog({
    required this.title,
    required this.itemName,
    required this.stepOneDescription,
    required this.stepTwoCheckboxLabel,
  });

  @override
  State<_DoubleConfirmDeleteDialog> createState() =>
      _DoubleConfirmDeleteDialogState();
}

class _DoubleConfirmDeleteDialogState
    extends State<_DoubleConfirmDeleteDialog> {
  static const Color _dangerColor = Color(0xFFC94A4A);

  int _step = 1;
  bool _understoodCheckbox = false;

  @override
  Widget build(BuildContext context) {
    final bool isStepTwo = _step == 2;

    return AlertDialog(
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: (isStepTwo ? _dangerColor : AppColors.primary).withValues(
                alpha: 0.14,
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              isStepTwo
                  ? Icons.warning_amber_rounded
                  : Icons.delete_outline_rounded,
              color: isStepTwo ? _dangerColor : AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isStepTwo ? 'Confirmación final' : widget.title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  'Paso $_step de 2',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isStepTwo ? _dangerColor : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.cardWhite,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isStepTwo
                      ? _dangerColor.withValues(alpha: 0.45)
                      : AppColors.surfaceSoft,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 18,
                    color: isStepTwo ? _dangerColor : AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.itemName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (!isStepTwo)
              Text(
                widget.stepOneDescription,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              )
            else ...[
              const Text(
                'Esta acción borrará el archivo del almacenamiento de tu dispositivo y no se podrá recuperar.',
                style: TextStyle(
                  fontSize: 13,
                  color: _dangerColor,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: AppColors.cardWhite,
                borderRadius: BorderRadius.circular(14),
                child: CheckboxListTile(
                  value: _understoodCheckbox,
                  onChanged: (value) {
                    setState(() => _understoodCheckbox = value == true);
                  },
                  activeColor: _dangerColor,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    widget.stepTwoCheckboxLabel,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        if (!isStepTwo)
          FilledButton(
            onPressed: () => setState(() => _step = 2),
            child: const Text('Sí, continuar'),
          )
        else
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _dangerColor,
              disabledBackgroundColor: _dangerColor.withValues(alpha: 0.3),
            ),
            onPressed: _understoodCheckbox
                ? () => Navigator.of(context).pop(true)
                : null,
            icon: const Icon(Icons.delete_forever_rounded, size: 18),
            label: const Text('Eliminar definitivamente'),
          ),
      ],
    );
  }
}
