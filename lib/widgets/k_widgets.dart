import 'package:flutter/material.dart';

import '../services/stack_diagram.dart';
import '../theme/kaizen_theme.dart';

/// Background and foreground colours for a diagram layer.
(Color, Color) layerColors(DiagramLayer layer) => switch (layer) {
  DiagramLayer.hosting => (KColors.hostBg, KColors.hostFg),
  DiagramLayer.ai => (KColors.aiBg, KColors.aiFg),
  DiagramLayer.data => (KColors.dataBg, KColors.dataFg),
  DiagramLayer.usersAndMoney => (KColors.moneyBg, KColors.moneyFg),
  DiagramLayer.messaging => (KColors.msgBg, KColors.msgFg),
  DiagramLayer.monitoring => (KColors.otherBg, KColors.otherFg),
};

IconData layerIcon(DiagramLayer layer) => switch (layer) {
  DiagramLayer.hosting => Icons.cloud_outlined,
  DiagramLayer.ai => Icons.auto_awesome_outlined,
  DiagramLayer.data => Icons.storage_outlined,
  DiagramLayer.usersAndMoney => Icons.lock_person_outlined,
  DiagramLayer.messaging => Icons.mail_outline,
  DiagramLayer.monitoring => Icons.insights_outlined,
};

/// A rounded square icon tinted by the tool's category.
class CategoryBadge extends StatelessWidget {
  const CategoryBadge({super.key, required this.category, this.size = 40});

  final String category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final layer = layerForCategory(category);
    final (bg, fg) = layerColors(layer);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(layerIcon(layer), color: fg, size: size * 0.5),
    );
  }
}

/// A small rounded label.
class KPill extends StatelessWidget {
  const KPill(
    this.text, {
    super.key,
    this.background = KColors.accent,
    this.foreground = KColors.onAccent,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: foreground,
      ),
    ),
  );
}

/// The standard card: surface colour, thin border, rounded corners.
class KCard extends StatelessWidget {
  const KCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color = KColors.surface,
    this.borderColor = KColors.border,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: borderColor),
    ),
    child: child,
  );
}

const kDisplay = TextStyle(
  fontFamily: KFonts.display,
  fontWeight: FontWeight.w700,
  color: KColors.text,
);
