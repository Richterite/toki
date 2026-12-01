import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Compact floating control: white surface, hairline border, fully rounded.
/// [compact] shows only the icon; [label] then becomes the tooltip / a11y label.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.compact = false,
    this.active = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool compact;

  /// Toggle is on: icon in the focus accent.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final iconOnly = compact && icon != null;
    final pill = Material(
      color: Palette.surface,
      shape: const StadiumBorder(side: pillBorder),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: iconOnly ? 9 : 14,
            vertical: 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null)
                Icon(
                  icon,
                  size: 18,
                  color: active ? Palette.accent : Palette.primary,
                ),
              if (!iconOnly) ...[
                if (icon != null) const SizedBox(width: 6),
                Text(
                  label,
                  style: PaletteText.meta.copyWith(color: Palette.primary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, child: pill) : pill;
  }
}
