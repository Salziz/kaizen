import 'package:flutter/material.dart';

import '../services/stack_diagram.dart';
import '../theme/kaizen_theme.dart';
import '../widgets/k_widgets.dart';

/// Draws the chosen stack: the app at the top, a trunk line, and each
/// layer's tools branching off it with their monthly cost.
class StackDiagramScreen extends StatelessWidget {
  const StackDiagramScreen({
    super.key,
    required this.diagram,
    required this.usageLabel,
    this.onShareMermaid,
    this.onTrack,
  });

  final StackDiagram diagram;

  /// e.g. "assumes around 10,000 requests a month".
  final String usageLabel;
  final Future<void> Function(String mermaid)? onShareMermaid;
  final Future<void> Function()? onTrack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(diagram.appLabel, style: kDisplay.copyWith(fontSize: 18)),
      ),
      body: ListView(
        key: const Key('stack_diagram'),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text('Your stack', style: kDisplay.copyWith(fontSize: 28)),
          const SizedBox(height: 4),
          Text(
            'Costs ${usageLabel.replaceFirst('assumes', 'assume')}.',
            style: const TextStyle(color: KColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 20),
          _AppNode(label: diagram.appLabel),
          for (var g = 0; g < diagram.groups.length; g++)
            _LayerBranch(
              group: diagram.groups[g],
              isLast: g == diagram.groups.length - 1,
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: KColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: KColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(color: KColors.muted, fontSize: 13),
                    ),
                    Text(
                      diagram.totalLabel,
                      key: const Key('diagram_total'),
                      style: kDisplay.copyWith(fontSize: 22),
                    ),
                  ],
                ),
              ),
              if (onShareMermaid != null)
                OutlinedButton(
                  key: const Key('export_mermaid_button'),
                  onPressed: () => onShareMermaid!(diagram.toMermaid()),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: KColors.text,
                    side: const BorderSide(color: KColors.border),
                    shape: const StadiumBorder(),
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Export'),
                ),
              if (onTrack != null) ...[
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('diagram_track_button'),
                  onPressed: onTrack,
                  style: FilledButton.styleFrom(
                    backgroundColor: KColors.accent,
                    foregroundColor: KColors.onAccent,
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Track it'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AppNode extends StatelessWidget {
  const _AppNode({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: KColors.accent,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        const Icon(Icons.phone_iphone, color: KColors.onAccent, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: KFonts.display,
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: KColors.onAccent,
            ),
          ),
        ),
      ],
    ),
  );
}

const _line = Color(0xFF4B4F58);

/// One layer: the trunk continues down the left, and each tool hangs off
/// it with a short horizontal connector.
class _LayerBranch extends StatelessWidget {
  const _LayerBranch({required this.group, required this.isLast});
  final DiagramGroup group;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final (_, fg) = layerColors(group.layer);
    final rows = <Widget>[
      Padding(
        padding: const EdgeInsets.only(left: 36, top: 16, bottom: 8),
        child: Text(
          group.layer.label.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: fg,
          ),
        ),
      ),
      for (final node in group.nodes)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              const SizedBox(width: 18),
              Container(width: 18, height: 2, color: _line),
              Expanded(child: _ToolNode(node: node)),
            ],
          ),
        ),
    ];
    return Stack(
      children: [
        Positioned(
          left: 17,
          top: 0,
          bottom: isLast ? 34 : 0,
          child: Container(width: 2, color: _line),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows),
      ],
    );
  }
}

class _ToolNode extends StatelessWidget {
  const _ToolNode({required this.node});
  final DiagramNode node;

  @override
  Widget build(BuildContext context) {
    final title = node.planName == null
        ? node.toolName
        : '${node.toolName} ${node.planName}';
    return Container(
      key: Key('diagram_node_${node.toolName}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KColors.border),
      ),
      child: Row(
        children: [
          CategoryBadge(category: node.category, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: KColors.text,
                  ),
                ),
                if (node.category.isNotEmpty)
                  Text(
                    node.category,
                    style: const TextStyle(fontSize: 12, color: KColors.muted),
                  ),
              ],
            ),
          ),
          Text(
            node.costLabel,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: node.costLabel == 'Unknown'
                  ? KColors.warningFg
                  : KColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
