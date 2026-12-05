import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../services/stack_diagram.dart';
import '../theme/kaizen_theme.dart';
import '../widgets/k_widgets.dart';

/// Draws the chosen stack: the app at the top, a trunk line, and each
/// layer's tools branching off it with their monthly cost.
/// Shares a PNG of the diagram. Injected so tests don't need a share sheet.
typedef ShareDiagramImage = Future<void> Function(Uint8List png, String name);

Future<void> _shareImageWithSheet(Uint8List png, String name) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(png, mimeType: 'image/png', name: name)],
      fileNameOverrides: [name],
      subject: 'My stack from Kaizen',
    ),
  );
}

class StackDiagramScreen extends StatefulWidget {
  const StackDiagramScreen({
    super.key,
    required this.diagram,
    required this.usageLabel,
    this.onShareMermaid,
    this.onShareImage,
    this.onTrack,
  });

  final StackDiagram diagram;

  /// e.g. "assumes around 10,000 requests a month".
  final String usageLabel;

  /// Shares the diagram as Mermaid text (for GitHub, Notion and the like).
  final Future<void> Function(String mermaid)? onShareMermaid;

  /// Defaults to the platform share sheet.
  final ShareDiagramImage? onShareImage;
  final Future<void> Function()? onTrack;

  @override
  State<StackDiagramScreen> createState() => _StackDiagramScreenState();
}

class _StackDiagramScreenState extends State<StackDiagramScreen> {
  final _boundary = GlobalKey();
  var _exporting = false;

  StackDiagram get diagram => widget.diagram;

  Future<void> _exportImage() async {
    setState(() => _exporting = true);
    try {
      final render =
          _boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) throw StateError('Could not draw the image.');
      final slug = diagram.appLabel
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');
      await (widget.onShareImage ?? _shareImageWithSheet)(
        bytes.buffer.asUint8List(),
        '${slug.isEmpty ? 'stack' : slug}-stack.png',
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Could not export the image: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onShareMermaid = widget.onShareMermaid;
    final onTrack = widget.onTrack;
    return Scaffold(
      appBar: AppBar(
        title: Text(diagram.appLabel, style: kDisplay.copyWith(fontSize: 18)),
        actions: [
          if (onShareMermaid != null)
            TextButton(
              key: const Key('export_mermaid_button'),
              onPressed: () => onShareMermaid(diagram.toMermaid()),
              child: const Text('Copy as text'),
            ),
        ],
      ),
      body: SingleChildScrollView(
        key: const Key('stack_diagram'),
        child: RepaintBoundary(
          key: _boundary,
          child: Container(
            color: KColors.background,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your stack', style: kDisplay.copyWith(fontSize: 28)),
                const SizedBox(height: 4),
                Text(
                  'Costs ${widget.usageLabel.replaceFirst('assumes', 'assume')}.',
                  style: const TextStyle(color: KColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 20),
                _AppNode(label: diagram.appLabel),
                for (var g = 0; g < diagram.groups.length; g++)
                  _LayerBranch(
                    group: diagram.groups[g],
                    isLast: g == diagram.groups.length - 1,
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(color: KColors.muted, fontSize: 14),
                    ),
                    Text(
                      diagram.totalLabel,
                      style: kDisplay.copyWith(fontSize: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Made with Kaizen',
                  style: TextStyle(color: KColors.faint, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  const Text(
                    'Total',
                    style: TextStyle(color: KColors.muted, fontSize: 13),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        diagram.totalLabel,
                        key: const Key('diagram_total'),
                        maxLines: 1,
                        softWrap: false,
                        style: kDisplay.copyWith(fontSize: 22),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('export_image_button'),
                      onPressed: _exporting ? null : _exportImage,
                      icon: const Icon(Icons.ios_share, size: 18),
                      label: const Text('Export'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: KColors.text,
                        side: const BorderSide(color: KColors.border),
                        shape: const StadiumBorder(),
                        minimumSize: const Size(0, 44),
                      ),
                    ),
                  ),
                  if (onTrack != null) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        key: const Key('diagram_track_button'),
                        onPressed: onTrack,
                        style: FilledButton.styleFrom(
                          backgroundColor: KColors.accent,
                          foregroundColor: KColors.onAccent,
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Track it'),
                      ),
                    ),
                  ],
                ],
              ),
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
