import 'package:flutter/material.dart';

/// Shared layout for the two command bars.
///
/// **Wrap, not a horizontal ListView.** On a 360dp phone neither the accessory
/// keys nor the preset commands fit one row, and a horizontally scrolling bar
/// hides the overflow behind a gesture with no affordance — the buttons are
/// present but unreachable, which reads as "the UI is cut off". Wrapping keeps
/// every button on screen at every width, and costs only vertical space the
/// terminal above can spare.
class ChipBar extends StatelessWidget {
  const ChipBar({super.key, required this.builder});

  /// Built against the measured width so chips can size themselves down rather
  /// than clip. See [ChipMetrics].
  final List<Widget> Function(ChipMetrics metrics) builder;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final metrics = ChipMetrics.forWidth(constraints.maxWidth);
          return Padding(
            padding: EdgeInsets.all(metrics.gap),
            child: Wrap(
              spacing: metrics.gap,
              runSpacing: metrics.gap,
              children: builder(metrics),
            ),
          );
        },
      ),
    );
  }
}

/// Chip sizing chosen from the *measured* bar width, not from a hardcoded
/// constant, so the same code fits a small phone, a tablet and a landscape
/// split-screen window.
final class ChipMetrics {
  const ChipMetrics({
    required this.horizontalPadding,
    required this.fontSize,
    required this.gap,
  });

  final double horizontalPadding;
  final double fontSize;
  final double gap;

  /// Breakpoints are logical pixels of available bar width. 340 covers the
  /// smallest phones still shipping (and split-screen); 420 covers the common
  /// 360–412dp range.
  static ChipMetrics forWidth(double width) {
    if (width < 340) {
      return const ChipMetrics(horizontalPadding: 8, fontSize: 11, gap: 4);
    }
    if (width < 420) {
      return const ChipMetrics(horizontalPadding: 10, fontSize: 12, gap: 5);
    }
    return const ChipMetrics(horizontalPadding: 14, fontSize: 13, gap: 6);
  }
}

/// One tappable chip. Shared so the preset bar and the key bar cannot drift into
/// two different sizes on the same screen.
class BarChip extends StatelessWidget {
  const BarChip({
    super.key,
    required this.label,
    required this.onTap,
    required this.metrics,
    this.selected = false,
    this.danger = false,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final ChipMetrics metrics;
  final bool selected;
  final bool danger;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = switch ((selected, danger)) {
      (true, _) => scheme.onPrimary,
      (_, true) => scheme.error,
      _ => scheme.onSurface,
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        // A minimum height rather than a fixed one: at large system text scales
        // the label must be allowed to make the chip taller instead of clipping.
        constraints: const BoxConstraints(minHeight: 36),
        padding: EdgeInsets.symmetric(horizontal: metrics.horizontalPadding),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : scheme.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: danger ? scheme.error : scheme.outlineVariant,
          ),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: metrics.fontSize + 2, color: foreground),
              SizedBox(width: metrics.gap),
            ],
            Text(
              label,
              style: TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                fontSize: metrics.fontSize,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
