import 'package:material_ui/material_ui.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';

/// Glowing Whistle-Chat brand emblem used on Auth, Navigation Dock, and empty states.
class WhistleBrandMark extends StatelessWidget {
  const WhistleBrandMark({
    super.key,
    this.size = 48,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppTheme.brandGradient,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: [
          BoxShadow(
            color: AppTheme.brandSeed.withValues(alpha: 0.38),
            blurRadius: size * 0.42,
            offset: Offset(0, size * 0.14),
          ),
        ],
      ),
      child: Icon(
        Icons.graphic_eq_rounded,
        color: Colors.white,
        size: size * 0.56,
      ),
    );
  }
}

/// Modern gradient avatar with optional glowing online status dot.
class GradientAvatar extends StatelessWidget {
  const GradientAvatar({
    super.key,
    required this.seed,
    required this.initials,
    this.radius = 22,
    this.isGroup = false,
    this.isOnline = false,
  });

  final String seed;
  final String initials;
  final double radius;
  final bool isGroup;
  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: radius * 2,
          height: radius * 2,
          decoration: BoxDecoration(
            gradient: AppTheme.avatarGradientFor(seed),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: isGroup
              ? Icon(
                  Icons.groups_rounded,
                  color: Colors.white,
                  size: radius * 0.96,
                )
              : Text(
                  initials,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: radius * 0.64,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
        ),
        if (isOnline)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: radius * 0.56,
              height: radius * 0.56,
              decoration: BoxDecoration(
                color: AppTheme.onlineGreen,
                shape: BoxShape.circle,
                border: Border.all(color: palette.panelBg, width: 2.2),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.onlineGreen.withValues(alpha: 0.55),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Luminous gradient primary CTA button.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.height = 50,
    this.borderRadius = 16,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    return Opacity(
      opacity: disabled ? 0.55 : 1,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: AppTheme.brandGradient,
          borderRadius: BorderRadius.circular(borderRadius),
          boxShadow: disabled
              ? null
              : [
                  BoxShadow(
                    color: AppTheme.brandSeed.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(borderRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(borderRadius),
            onTap: onPressed,
            child: Center(
              child: DefaultTextStyle(
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  letterSpacing: 0.2,
                ),
                child: IconTheme(
                  data: const IconThemeData(color: Colors.white, size: 19),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle ambient glowing mesh backdrop for hero and chat surfaces.
class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      decoration: BoxDecoration(
        color: palette.canvasBg,
        gradient: RadialGradient(
          center: const Alignment(-0.85, -0.85),
          radius: 1.35,
          colors: [
            palette.ambientGlowPrimary,
            palette.canvasBg,
          ],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.95, 0.9),
            radius: 1.25,
            colors: [
              palette.ambientGlowSecondary,
              Colors.transparent,
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Compact modern icon button inside a subtle circular glass frame.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.size = 38,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colorScheme = Theme.of(context).colorScheme;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: palette.elevatedBg.withValues(alpha: 0.78),
        shape: CircleBorder(side: BorderSide(color: palette.subtleBorder)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: 19,
              color: color ?? colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
