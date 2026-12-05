import '../models/usage_level.dart';
import 'project_estimate.dart';
import 'shortlist_generator.dart';
import 'stack_summary.dart' show formatMoneyAmount;

/// The layers a stack diagram groups tools into, top to bottom.
enum DiagramLayer {
  hosting('Hosting and builds'),
  ai('AI'),
  data('Data and files'),
  usersAndMoney('Users and payments'),
  messaging('Messaging'),
  monitoring('Monitoring and extras');

  const DiagramLayer(this.label);
  final String label;
}

/// Which layer a catalogue category belongs to. Unknown categories go to
/// [DiagramLayer.monitoring] so a new tool still shows up.
DiagramLayer layerForCategory(String category) {
  final c = category.toLowerCase();
  bool has(List<String> words) => words.any(c.contains);
  if (has(['hosting', 'deploy', 'mobile builds', 'storefront'])) {
    return DiagramLayer.hosting;
  }
  if (has(['ai model', 'vector'])) return DiagramLayer.ai;
  if (has([
    'database',
    'backend',
    'file',
    'images',
    'content',
    'realtime',
    'search',
  ])) {
    return DiagramLayer.data;
  }
  if (has(['auth', 'payment', 'subscription'])) {
    return DiagramLayer.usersAndMoney;
  }
  if (has(['email', 'push', 'chat'])) return DiagramLayer.messaging;
  return DiagramLayer.monitoring;
}

class DiagramNode {
  const DiagramNode({
    required this.toolName,
    required this.category,
    required this.costLabel,
    this.planName,
    this.monthlyCost,
  });

  final String toolName;
  final String category;
  final String? planName;
  final double? monthlyCost;

  /// "$20/mo", "Free", or "Unknown". Never a guessed number.
  final String costLabel;
}

class DiagramGroup {
  const DiagramGroup(this.layer, this.nodes);
  final DiagramLayer layer;
  final List<DiagramNode> nodes;
}

class StackDiagram {
  const StackDiagram({
    required this.appLabel,
    required this.groups,
    required this.estimate,
  });

  final String appLabel;
  final List<DiagramGroup> groups;
  final ProjectEstimate estimate;

  /// "$22.20/mo", or "Unknown" when any tool's cost is unknown.
  String get totalLabel {
    final total = estimate.total;
    if (total == null) return 'Unknown';
    return '\$${formatMoneyAmount(total)}/mo';
  }

  /// The diagram as Mermaid flowchart text, which GitHub, Notion and many
  /// diagram tools draw for free.
  String toMermaid() {
    final b = StringBuffer('flowchart TD\n');
    b.writeln('  app["${_escape(appLabel)}"]');
    var i = 0;
    for (final group in groups) {
      final groupId = 'g${group.layer.index}';
      b.writeln('  subgraph $groupId["${_escape(group.layer.label)}"]');
      final ids = <String>[];
      for (final node in group.nodes) {
        final id = 't${i++}';
        ids.add(id);
        final plan = node.planName == null ? '' : ' ${node.planName}';
        b.writeln(
          '    $id["${_escape(node.toolName)}$plan<br/>${_escape(node.costLabel)}"]',
        );
      }
      b.writeln('  end');
      for (final id in ids) {
        b.writeln('  app --> $id');
      }
    }
    return b.toString();
  }

  static String _escape(String s) => s.replaceAll('"', "'");
}

/// Builds the diagram for the chosen tools at one usage level. Costs come
/// from [buildProjectEstimate], so they match the estimate card exactly.
StackDiagram buildStackDiagram({
  required String appLabel,
  required ShortlistResult shortlist,
  required List<String> chosenToolNames,
  required UsageLevel usageLevel,
  required Map<String, ToolPriceEstimate> catalogue,
  SalesVolume? sales,
  AiModelPrice? aiModel,
}) {
  final estimate = buildProjectEstimate(
    chosenToolNames: chosenToolNames,
    usageLevel: usageLevel,
    catalogue: catalogue,
    sales: sales,
    aiModel: aiModel,
  );
  final byLayer = <DiagramLayer, List<DiagramNode>>{};
  for (final c in estimate.contributions) {
    final fromShortlist = shortlist.recommendations
        .where((r) => r.name == c.toolName)
        .map((r) => r.category)
        .firstOrNull;
    final category = (fromShortlist != null && fromShortlist.isNotEmpty)
        ? fromShortlist
        : (catalogue[c.toolName]?.category ?? '');
    final cost = c.monthlyCost;
    final costLabel = cost == null || c.hasKnownLimitation
        ? 'Unknown'
        : cost == 0
        ? 'Free'
        : '\$${formatMoneyAmount(cost)}${c.isRecurring ? '/mo' : ' once'}';
    byLayer
        .putIfAbsent(layerForCategory(category), () => [])
        .add(
          DiagramNode(
            toolName: c.toolName,
            category: category,
            planName: c.planName,
            monthlyCost: cost,
            costLabel: costLabel,
          ),
        );
  }
  final title = appLabel.trim().isEmpty ? 'Your app' : appLabel.trim();
  return StackDiagram(
    appLabel: title,
    groups: [
      for (final layer in DiagramLayer.values)
        if (byLayer[layer] != null) DiagramGroup(layer, byLayer[layer]!),
    ],
    estimate: estimate,
  );
}
