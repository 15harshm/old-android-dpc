import 'package:flutter/material.dart';

import '../config/prime_theme.dart';

// ═════════════════════════════════════════════════════════════════════════════
//  Prime Locker Pro — shared UI building blocks (customer DPC app, renewjss only).
//  Luxury dark-navy + gold look matched to the client's kiosk reference. Gated by
//  AppConfig.isPrimeLocker at every call site, so no other flavor is affected.
// ═════════════════════════════════════════════════════════════════════════════

/// Full-screen navy gradient background.
class PlBackground extends StatelessWidget {
  final Widget child;
  const PlBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(gradient: PL.pageGradient),
        child: child,
      );
}

/// "PRIME LOCKER PRO" wordmark — white with a gold "PRO".
class PlWordmark extends StatelessWidget {
  final double size;
  const PlWordmark({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(children: [
        TextSpan(
          text: 'PRIME LOCKER ',
          style: PL.font(
              size: size,
              weight: FontWeight.w800,
              color: PL.textWhite,
              letterSpacing: 0.5),
        ),
        TextSpan(
          text: 'PRO',
          style: PL.font(
              size: size,
              weight: FontWeight.w800,
              color: PL.gold,
              letterSpacing: 0.5),
        ),
      ]),
    );
  }
}

/// Gold gradient rounded tile holding a glyph (used as the brand mark / icons).
class PlGoldIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final double radius;
  const PlGoldIcon(
      {super.key, required this.icon, this.size = 44, this.radius = 12});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: PL.goldGradient,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: PL.goldGlow(a: 0.35, blur: 12),
        ),
        child: Icon(icon, color: PL.onGold, size: size * 0.54),
      );
}

/// Brand hero header: logo mark + "PRIME LOCKER PRO" + optional status / subtitle.
class PlHero extends StatelessWidget {
  final String? statusText; // e.g. "KIOSK MODE ACTIVE"
  final Color statusDotColor;
  final Widget? trailing; // e.g. a sync button
  final String? title; // big heading
  final String? subtitle;
  final VoidCallback? onLogoLongPress; // hidden remove-DPC gesture

  const PlHero({
    super.key,
    this.statusText,
    this.statusDotColor = PL.green,
    this.trailing,
    this.title,
    this.subtitle,
    this.onLogoLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).viewPadding.top;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: PL.headerGradient,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        border: Border(
          bottom: BorderSide(color: PL.goldBorder, width: 1.2),
        ),
      ),
      padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onLongPress: onLogoLongPress,
                behavior: HitTestBehavior.opaque,
                child: const PlGoldIcon(icon: Icons.lock_rounded, size: 44),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PlWordmark(size: 18),
                    if (statusText != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusDotColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                    color:
                                        statusDotColor.withValues(alpha: 0.7),
                                    blurRadius: 6)
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(statusText!,
                              style: PL.font(
                                  size: 11,
                                  weight: FontWeight.w600,
                                  color: PL.textMuted,
                                  letterSpacing: 1.0)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          if (title != null) ...[
            const SizedBox(height: 20),
            Text(title!,
                style: PL.font(
                    size: 26, weight: FontWeight.w800, color: PL.textWhite)),
          ],
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!,
                style: PL.font(size: 13, color: PL.textMuted, height: 1.35)),
          ],
        ],
      ),
    );
  }
}

/// Round translucent gold-bordered icon button (hero trailing).
class PlGlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool busy;
  final double size;
  const PlGlassIconButton(
      {super.key,
      required this.icon,
      this.onTap,
      this.busy = false,
      this.size = 42});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.04),
            border: Border.all(color: PL.goldBorder.withValues(alpha: 0.7)),
          ),
          child: busy
              ? Padding(
                  padding: EdgeInsets.all(size * 0.28),
                  child: const CircularProgressIndicator(
                      color: PL.gold, strokeWidth: 2),
                )
              : Icon(icon, color: PL.textGold, size: size * 0.5),
        ),
      );
}

/// Dark card with a hairline gold border.
class PlCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final double radius;
  const PlCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.radius = PL.rCard,
  });

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        decoration: PL.cardDecoration(radius: radius),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(radius),
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

/// Section title: a gold bar + uppercase tracked label with a leading icon.
class PlSectionTitle extends StatelessWidget {
  final String text;
  final IconData? icon;
  const PlSectionTitle(this.text, {super.key, this.icon});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                gradient: PL.goldGradient,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 8),
            if (icon != null) ...[
              Icon(icon, color: PL.textGold, size: 16),
              const SizedBox(width: 6),
            ],
            Text(text.toUpperCase(),
                style: PL.font(
                    size: 12.5,
                    weight: FontWeight.w700,
                    color: PL.textGold,
                    letterSpacing: 1.2)),
          ],
        ),
      );
}

/// Full-width gold gradient button with an icon + label (dark text).
class PlGoldButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final double height;
  const PlGoldButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.loading = false,
    this.height = 54,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Opacity(
      opacity: enabled || loading ? 1 : 0.5,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: PL.goldGradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: enabled ? PL.goldGlow(a: 0.4, blur: 16) : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: BorderRadius.circular(14),
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          color: PL.onGold, strokeWidth: 2.4),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, color: PL.onGold, size: 22),
                          const SizedBox(width: 10),
                        ],
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(label,
                                maxLines: 1,
                                style: PL.font(
                                    size: 16,
                                    weight: FontWeight.w800,
                                    color: PL.onGold,
                                    letterSpacing: 0.5)),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small gold / coloured status pill.
class PlPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  const PlPill(
      {super.key, required this.label, this.icon, this.color = PL.gold});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 5),
            ],
            Text(label,
                style: PL.font(size: 11.5, weight: FontWeight.w600, color: color)),
          ],
        ),
      );
}

/// Label → value row with a leading gold icon.
class PlInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const PlInfoRow(
      {super.key, required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: PL.textGold),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: Text(label,
                  style: PL.font(size: 13, color: PL.textMuted)),
            ),
            Expanded(
              flex: 6,
              child: Text(
                value.isEmpty ? '—' : value,
                textAlign: TextAlign.end,
                style:
                    PL.font(size: 14, weight: FontWeight.w700, color: PL.textWhite),
              ),
            ),
          ],
        ),
      );
}
