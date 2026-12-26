import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../models/router_models.dart';

/// Displays a vivid floating snackbar notification.
void showVividSnack(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      backgroundColor: isError ? VividPalette.rose : VividPalette.emerald,
      content: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
            color: isError ? Colors.white : const Color(0xFF042614),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError ? Colors.white : const Color(0xFF042614),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      duration: Duration(seconds: isError ? 4 : 3),
    ),
  );
}

/// Material You expressive gradient container card.
class VividGradientCard extends StatelessWidget {
  final Gradient gradient;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const VividGradientCard({
    super.key,
    required this.gradient,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = 28,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final effectiveGradient = identical(gradient, VividPalette.heroGradient)
        ? VividPalette.dynamicHeroGradient(scheme)
        : gradient;
    final shadowBase = effectiveGradient is LinearGradient
        ? effectiveGradient.colors.first
        : scheme.primary;
    return Container(
      decoration: BoxDecoration(
        gradient: effectiveGradient,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: shadowBase.withValues(alpha: 0.24),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Compact pill status badge with vivid border & tint.
class VividBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool solid;

  const VividBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.solid = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: solid ? color : color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: solid ? Colors.transparent : color.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 14,
              color: solid ? Colors.white : color,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: solid ? Colors.white : color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Modern section header with a vivid color bar accent.
class SectionHeader extends StatelessWidget {
  final String title;
  final Color accent;
  final Widget? trailing;

  const SectionHeader({
    super.key,
    required this.title,
    this.accent = VividPalette.crimson,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 5,
            height: 20,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Animated gradient progress bar for DSL speeds.
class SpeedProgressBar extends StatelessWidget {
  final double currentMbps;
  final double maxMbps;
  final Gradient gradient;

  const SpeedProgressBar({
    super.key,
    required this.currentMbps,
    required this.maxMbps,
    required this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = maxMbps > 0 ? (currentMbps / maxMbps).clamp(0.04, 1.0) : 0.0;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 10,
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.07),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 550),
                curve: Curves.easeOutCubic,
                width: constraints.maxWidth * ratio,
                decoration: BoxDecoration(
                  gradient: gradient,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Vivid 4-bar signal indicator.
class SignalBars extends StatelessWidget {
  final int bars; // 0..4
  final bool isLan;

  const SignalBars({super.key, required this.bars, this.isLan = false});

  @override
  Widget build(BuildContext context) {
    if (isLan) {
      return const Icon(Icons.settings_ethernet_rounded,
          color: VividPalette.cyan, size: 18);
    }
    final activeColor = bars >= 3
        ? VividPalette.emerald
        : bars == 2
            ? VividPalette.amber
            : VividPalette.rose;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(4, (i) {
        final active = i < bars;
        return Container(
          width: 3.5,
          height: 5.0 + (i * 3.2),
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: active
                ? activeColor
                : Colors.grey.withValues(alpha: 0.30),
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }
}

Color healthColor(LineHealthLevel level) {
  switch (level) {
    case LineHealthLevel.excellent:
      return VividPalette.emerald;
    case LineHealthLevel.good:
      return VividPalette.cyan;
    case LineHealthLevel.fair:
      return VividPalette.amber;
    case LineHealthLevel.poor:
    case LineHealthLevel.down:
      return VividPalette.rose;
  }
}
