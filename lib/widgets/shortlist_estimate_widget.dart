import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/usage_level.dart';
import '../services/ai_model_prices.dart';
import '../services/catalogue_repository.dart';
import '../services/project_estimate.dart';
import '../services/shortlist_generator.dart';
import '../services/stack_diagram.dart';
import '../services/stack_summary.dart';
import '../services/subscription_tracker.dart';
import '../screens/stack_diagram_screen.dart';
import '../theme/kaizen_theme.dart';
import 'k_widgets.dart';

/// Hands a finished stack summary to the platform share sheet. Injected so
/// widget tests can capture the text without a real share sheet.
typedef ShareSummary = Future<void> Function(String summary);

/// Loads priced AI models. Injected so tests don't touch the network.
typedef LoadAiModels = Future<List<AiModelPrice>> Function();

/// Interactive UI delivering TFS-007 (The Number).
///
/// Fulfills user-facing acceptance criteria:
/// - AC01: Mark one or more tools in the shortlist
/// - AC02: View upfront estimate for project with plain-words basis
/// - AC03: Moving along usage ladder (Starter/Growth/Scale) updates the total
/// - AC04: All figures are catalogue-held; unknown reads as "Unknown", never as a number;
///         carries one-time vs recurring attribute from the catalogue
/// - AC05: Empty selection shows clear prompt explaining what choosing will produce,
///         never treating an empty selection as a real $0 estimate
/// - AC06: Comprehensive breakdown per tool and total, including verification dates
class ShortlistEstimateWidget extends StatefulWidget {
  const ShortlistEstimateWidget({
    super.key,
    required this.shortlist,
    this.catalogue,
    this.projectTitle = 'My project',
    this.onShareSummary,
    this.loadAiModels,
    this.subscriptionStore,
    this.onEstimateChanged,
    this.initiallyChosen = const [],
  });

  /// Tools ticked last time; those in this shortlist start ticked.
  final List<String> initiallyChosen;

  /// Told the ticked tools (in shortlist order) and the monthly total
  /// (null when unknown) whenever either changes, e.g. to update the
  /// project card.
  final void Function(List<String> tools, double? monthlyTotal)?
  onEstimateChanged;

  /// Where "Track these tools" saves. Defaults to the device store.
  final SubscriptionStore? subscriptionStore;

  final ShortlistResult shortlist;

  /// Prices to use. Defaults to the app's current catalogue (hosted copy
  /// when it has loaded, otherwise the built-in one).
  final Map<String, ToolPriceEstimate>? catalogue;

  /// Defaults to live prices from OpenRouter.
  final LoadAiModels? loadAiModels;

  /// Used as the heading of the shared stack summary.
  final String projectTitle;

  /// When null, the share button is hidden.
  final ShareSummary? onShareSummary;

  @override
  State<ShortlistEstimateWidget> createState() =>
      _ShortlistEstimateWidgetState();
}

class _ShortlistEstimateWidgetState extends State<ShortlistEstimateWidget> {
  // AC05: Starts empty so no estimate is displayed until the user chooses tools.
  final Set<String> _markedTools = <String>{};
  final Set<String> _expandedTools = <String>{};
  UsageLevel _selectedLevel = UsageLevel.growth;
  final TextEditingController _salesController = TextEditingController();
  final TextEditingController _averageSaleController = TextEditingController();
  Future<List<AiModelPrice>>? _aiModels;
  AiModelPrice? _aiModel;
  bool _aiModelIsDefault = false;

  Map<String, ToolPriceEstimate> get _catalogue =>
      widget.catalogue ?? CatalogueRepository.instance.catalogue;

  @override
  void initState() {
    super.initState();
    final names = widget.shortlist.recommendations.map((r) => r.name).toSet();
    _markedTools.addAll(widget.initiallyChosen.where(names.contains));
  }

  @override
  void dispose() {
    _salesController.dispose();
    _averageSaleController.dispose();
    super.dispose();
  }

  /// The user's stated sales, or null until both fields hold valid numbers.
  SalesVolume? get _sales {
    final count = int.tryParse(
      _salesController.text.replaceAll(',', '').trim(),
    );
    final average = double.tryParse(
      _averageSaleController.text.replaceAll(',', '').trim(),
    );
    if (count == null || average == null) return null;
    final sales = SalesVolume(salesPerMonth: count, averageSale: average);
    return sales.isValid ? sales : null;
  }

  bool get _needsSales =>
      _markedTools.any((name) => _catalogue[name]?.transactionFee != null);

  bool get _needsAiModel =>
      _markedTools.any((name) => _catalogue[name]?.tokenPriced == true);

  Future<List<AiModelPrice>> _loadAiModels() {
    return _aiModels ??=
        (widget.loadAiModels ?? AiModelPriceService.instance.models)().then((
          models,
        ) {
          // Start from a sensible model so the cost is never left Unknown
          // just because nobody has picked one yet.
          if (mounted && _aiModel == null) {
            final fallback = pickDefaultAiModel(models);
            if (fallback != null) {
              setState(() {
                _aiModel = fallback;
                _aiModelIsDefault = true;
              });
            }
          }
          return models;
        });
  }

  void _toggleTool(String toolName) {
    setState(() {
      if (_markedTools.contains(toolName)) {
        _markedTools.remove(toolName);
      } else {
        _markedTools.add(toolName);
      }
    });
  }

  String _currencySymbol(String currency) {
    return switch (currency) {
      'USD' => '\$',
      'EUR' => '€',
      'GBP' => '£',
      _ => '$currency ',
    };
  }

  String _formatContributionCost(ToolContribution contribution) {
    if (contribution.monthlyCost == null) {
      return 'Unknown';
    }
    final symbol = _currencySymbol(contribution.currency);
    final amount = contribution.monthlyCost!;
    final amountStr = formatMoneyAmount(amount);
    final unit = contribution.isRecurring ? '/month' : '';
    return '$symbol$amountStr$unit';
  }

  @override
  Widget build(BuildContext context) {
    final recommendations = widget.shortlist.recommendations;
    final budgetAcknowledgment = widget.shortlist.budgetAcknowledgment;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (budgetAcknowledgment != null &&
            budgetAcknowledgment.trim().isNotEmpty) ...[
          Text(
            budgetAcknowledgment,
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              color: KColors.muted,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text('Recommended shortlist', style: kDisplay.copyWith(fontSize: 18)),
        if (widget.shortlist.pickedBy != null) ...[
          const SizedBox(height: 6),
          KPill(
            widget.shortlist.pickedBy == 'AI'
                ? 'Picked by AI for your prompt'
                : 'Picked by ${widget.shortlist.pickedBy}',
            key: const Key('picked_by_label'),
            background: widget.shortlist.pickedBy == 'AI'
                ? KColors.accent
                : KColors.warningBg,
            foreground: widget.shortlist.pickedBy == 'AI'
                ? KColors.onAccent
                : KColors.warningFg,
          ),
        ],
        const SizedBox(height: 8),
        const Text(
          'Tick the tools you want to see the cost:',
          style: TextStyle(fontSize: 13, color: KColors.muted),
        ),
        const SizedBox(height: 10),
        ...recommendations.map((tool) => _buildToolTile(tool)),
        const SizedBox(height: 16),
        _buildEstimateSection(),
      ],
    );
  }

  Widget _buildToolTile(ToolRecommendation tool) {
    final isMarked = _markedTools.contains(tool.name);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: KColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMarked ? KColors.accent : KColors.border,
          width: isMarked ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        key: Key('tool_tile_${tool.name}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => _toggleTool(tool.name),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CategoryBadge(
                category: tool.category.isNotEmpty
                    ? tool.category
                    : (_catalogue[tool.name]?.category ?? ''),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: KColors.text,
                      ),
                    ),
                    if (tool.category.isNotEmpty)
                      Text(
                        tool.category,
                        style: const TextStyle(
                          fontSize: 12,
                          color: KColors.muted,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      tool.rationale,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.35,
                        color: Color(0xFFD4D4D8),
                      ),
                    ),
                    if (tool.tradeoff.isNotEmpty ||
                        tool.budgetAssessment.isNotEmpty)
                      GestureDetector(
                        key: Key('tool_more_${tool.name}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() {
                          if (!_expandedTools.remove(tool.name)) {
                            _expandedTools.add(tool.name);
                          }
                        }),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 2),
                          child: Text(
                            _expandedTools.contains(tool.name)
                                ? 'Less'
                                : 'Trade-off and budget',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: KColors.accent,
                            ),
                          ),
                        ),
                      ),
                    if (_expandedTools.contains(tool.name) &&
                        tool.tradeoff.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        'Tradeoff: ${tool.tradeoff}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: Color(0xFFA1A1AA),
                        ),
                      ),
                    ],
                    if (_expandedTools.contains(tool.name) &&
                        tool.budgetAssessment.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        tool.budgetAssessment,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF71717A),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Checkbox(
                key: Key('tool_checkbox_${tool.name}'),
                value: isMarked,
                shape: const CircleBorder(),
                activeColor: KColors.accent,
                checkColor: KColors.onAccent,
                side: const BorderSide(color: KColors.faint, width: 1.5),
                onChanged: (_) => _toggleTool(tool.name),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEstimateSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF17191F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2D35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(
                Icons.calculate_outlined,
                size: 20,
                color: Color(0xFFC6F432),
              ),
              SizedBox(width: 8),
              Text(
                'Upfront Cost Estimate',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_markedTools.isEmpty) ...[
            // AC05: Empty selection must not invoke buildProjectEstimate
            // and must not treat empty selection as a real $0 estimate.
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'No tools marked',
                    key: Key('empty_selection_heading'),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                      color: Color(0xFFFBBF24),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Mark one or more tools above to calculate your project estimate. '
                    'Choosing tools will show an upfront monthly cost breakdown and '
                    'total based on your assumed usage.',
                    key: Key('empty_selection_message'),
                    style: TextStyle(fontSize: 12.5, color: Color(0xFFA1A1AA)),
                  ),
                ],
              ),
            ),
          ] else ...[
            _buildEstimateDetails(),
          ],
        ],
      ),
    );
  }

  Widget _buildEstimateDetails() {
    final estimate = buildProjectEstimate(
      chosenToolNames: _markedTools.toList(),
      usageLevel: _selectedLevel,
      catalogue: _catalogue,
      sales: _sales,
      aiModel: _aiModel,
    );
    _reportEstimate(estimate.total);

    final isAllRecurring =
        estimate.contributions.isNotEmpty &&
        estimate.contributions.every((c) => c.isRecurring);
    final isAllOneTime =
        estimate.contributions.isNotEmpty &&
        estimate.contributions.every((c) => !c.isRecurring);
    final totalCadence = isAllRecurring
        ? 'recurring'
        : isAllOneTime
        ? 'one-time'
        : 'mixed cadence';
    final totalUnit = isAllRecurring ? ' / month' : '';
    final totalCurrencySymbol = _currencySymbol(estimate.currency ?? 'USD');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Usage level selector (AC03)
        const Text(
          'Requests a month:',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFFA1A1AA),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: UsageLevel.values.map((level) {
            final isSelected = level == _selectedLevel;
            final label = switch (level) {
              UsageLevel.starter => '1k',
              UsageLevel.growth => '10k',
              UsageLevel.scale => '100k',
            };
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: ChoiceChip(
                  key: Key('usage_rung_${level.name}'),
                  label: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isSelected
                            ? Colors.black
                            : const Color(0xFFA1A1AA),
                      ),
                    ),
                  ),
                  selected: isSelected,
                  // The tick made "Growth (10k)" too wide to fit a phone.
                  showCheckmark: false,
                  selectedColor: const Color(0xFFC6F432),
                  backgroundColor: const Color(0xFF1E2128),
                  side: BorderSide(
                    color: isSelected
                        ? const Color(0xFFC6F432)
                        : const Color(0xFF2A2D35),
                  ),
                  onSelected: (_) {
                    setState(() => _selectedLevel = level);
                  },
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        // Plain-words basis (AC02)
        Text(
          estimate.usageAssumptionLabel,
          key: const Key('usage_assumption_label'),
          style: const TextStyle(
            fontSize: 12.5,
            fontStyle: FontStyle.italic,
            color: Color(0xFFA1A1AA),
          ),
        ),
        const Divider(height: 20, color: Color(0xFF2A2D35)),
        if (_needsSales) _buildSalesInputs(),
        if (_needsAiModel) _buildAiModelPicker(),
        // Per-tool breakdown (AC04 & AC06)
        Text(
          'Tool contributions (${estimate.contributions.length}):',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        ...estimate.contributions.map((contribution) {
          final costText = _formatContributionCost(contribution);
          final cadenceText = contribution.isRecurring
              ? 'recurring'
              : 'one-time';

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        contribution.toolName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '$costText ($cadenceText)',
                      textAlign: TextAlign.right,
                      key: Key('contribution_cost_${contribution.toolName}'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: contribution.monthlyCost != null
                            ? const Color(0xFFC6F432)
                            : const Color(0xFFFBBF24),
                      ),
                    ),
                  ],
                ),
                if (contribution.planName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Plan: ${contribution.planName}',
                      key: Key('contribution_plan_${contribution.toolName}'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFD4D4D8),
                      ),
                    ),
                  ),
                if (contribution.costBasis != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      contribution.costBasis!,
                      key: Key('contribution_basis_${contribution.toolName}'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFA1A1AA),
                      ),
                    ),
                  ),
                if (contribution.knownLimitation != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      contribution.knownLimitation!,
                      key: Key(
                        'contribution_limitation_${contribution.toolName}',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFFB923C),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    contribution.lastChecked.isNotEmpty
                        ? 'Price verified: ${contribution.lastChecked}'
                        : 'Price unverified',
                    key: Key('contribution_verified_${contribution.toolName}'),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF71717A),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
        const Divider(height: 20, color: Color(0xFF2A2D35)),
        // Grand total (AC02, AC03, AC04)
        // Label above the figure, so a long total never runs off the card.
        const Text(
          'Total project estimate',
          style: TextStyle(fontSize: 13, color: KColors.muted),
        ),
        const SizedBox(height: 2),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 8,
          children: [
            if (estimate.total != null)
              Text(
                '$totalCurrencySymbol${formatMoneyAmount(estimate.total!)}$totalUnit',
                key: const Key('project_estimate_total'),
                style: kDisplay.copyWith(fontSize: 28, color: KColors.accent),
              )
            else
              Text(
                'Unknown',
                key: const Key('project_estimate_total'),
                style: kDisplay.copyWith(
                  fontSize: 28,
                  color: const Color(0xFFFBBF24),
                ),
              ),
            if (estimate.total != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  '${estimate.currency ?? 'USD'}, $totalCadence',
                  key: const Key('project_estimate_cadence'),
                  style: const TextStyle(fontSize: 12, color: KColors.muted),
                ),
              ),
          ],
        ),
        if (estimate.total == null) ...[
          const SizedBox(height: 4),
          const Text(
            'Total cannot be calculated because pricing for one or more chosen tools is unknown at this usage level.',
            key: Key('project_estimate_caveat'),
            style: TextStyle(
              fontSize: 11.5,
              fontStyle: FontStyle.italic,
              color: Color(0xFFA1A1AA),
            ),
          ),
        ],
        if (widget.onShareSummary != null) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('share_stack_button'),
              onPressed: _shareSummary,
              icon: const Icon(Icons.ios_share, size: 18),
              label: const Text('Share this stack'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFC6F432),
                side: const BorderSide(color: Color(0xFFC6F432)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: const StadiumBorder(),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('view_diagram_button'),
                onPressed: _openDiagram,
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: const Text('See diagram'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: KColors.text,
                  side: const BorderSide(color: KColors.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: const StadiumBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                key: const Key('track_stack_button'),
                onPressed: _trackChosen,
                icon: const Icon(Icons.notifications_active_outlined, size: 18),
                label: const Text('Track tools'),
                style: FilledButton.styleFrom(
                  backgroundColor: KColors.accent,
                  foregroundColor: KColors.onAccent,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String? _lastReported;

  void _reportEstimate(double? total) {
    final callback = widget.onEstimateChanged;
    if (callback == null) return;
    final tools = _chosenInOrder;
    // Nothing ticked yet and nothing reported: don't wipe saved ticks.
    if (tools.isEmpty && _lastReported == null) return;
    final key = '${tools.join('|')}=$total';
    if (key == _lastReported) return;
    _lastReported = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback(tools, total);
    });
  }

  List<String> get _chosenInOrder => widget.shortlist.recommendations
      .map((r) => r.name)
      .where(_markedTools.contains)
      .toList();

  void _openDiagram() {
    // Otherwise the model search field takes focus again on the way back.
    FocusManager.instance.primaryFocus?.unfocus();
    final diagram = buildStackDiagram(
      appLabel: widget.projectTitle,
      shortlist: widget.shortlist,
      chosenToolNames: _chosenInOrder,
      usageLevel: _selectedLevel,
      catalogue: _catalogue,
      sales: _sales,
      aiModel: _aiModel,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StackDiagramScreen(
          diagram: diagram,
          usageLabel: diagram.estimate.usageAssumptionLabel,
          onShareMermaid: widget.onShareSummary,
          onTrack: () async {
            await _trackChosen();
          },
        ),
      ),
    );
  }

  Future<void> _trackChosen() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final store = widget.subscriptionStore ?? SubscriptionStore();
    final existing = await store.load();
    final already = {
      for (final s in existing)
        if (s.projectTitle == widget.projectTitle) s.toolName,
    };
    var n = DateTime.now().microsecondsSinceEpoch;
    final added = trackChosenTools(
      projectTitle: widget.projectTitle,
      chosenToolNames: _chosenInOrder
          .where((t) => !already.contains(t))
          .toList(),
      requestsPerMonth: _selectedLevel.requestsPerMonth,
      catalogue: _catalogue,
      newId: () => '${n++}',
      sales: _sales,
      aiModel: _aiModel,
    );
    await store.save([...existing, ...added]);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          added.isEmpty
              ? 'Already tracking these tools.'
              : 'Tracking ${added.length} tool${added.length == 1 ? '' : 's'}. '
                    'See them under Subscriptions.',
        ),
      ),
    );
  }

  Future<void> _shareSummary() async {
    final share = widget.onShareSummary;
    if (share == null || _markedTools.isEmpty) {
      return;
    }
    // Keep the shortlist's order, not the order tools were tapped.
    final chosen = widget.shortlist.recommendations
        .map((r) => r.name)
        .where(_markedTools.contains)
        .toList();
    final summary = buildStackSummary(
      projectTitle: widget.projectTitle,
      shortlist: widget.shortlist,
      chosenToolNames: chosen,
      usageLevel: _selectedLevel,
      catalogue: _catalogue,
      sales: _sales,
      aiModel: _aiModel,
    );
    await share(summary);
  }

  Widget _buildSalesInputs() {
    InputDecoration decoration(String label, String hint, {String? prefix}) =>
        InputDecoration(
          labelText: label,
          hintText: hint,
          prefixText: prefix,
          isDense: true,
          labelStyle: const TextStyle(color: Color(0xFFA1A1AA), fontSize: 12),
          hintStyle: const TextStyle(color: Color(0xFF52525B)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF2A2D35)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFC6F432)),
          ),
        );

    return Container(
      key: const Key('sales_inputs'),
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your expected sales (for per-sale fees):',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFFA1A1AA),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('sales_per_month_field'),
                  controller: _salesController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9,]')),
                  ],
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: decoration('Sales a month', 'e.g. 500'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('average_sale_field'),
                  controller: _averageSaleController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: decoration(
                    'Average sale',
                    'e.g. 20',
                    prefix: r'$ ',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAiModelPicker() {
    return Container(
      key: const Key('ai_model_picker'),
      margin: const EdgeInsets.only(bottom: 14),
      child: FutureBuilder<List<AiModelPrice>>(
        future: _loadAiModels(),
        builder: (context, snapshot) {
          const labelStyle = TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFFA1A1AA),
          );
          if (snapshot.connectionState != ConnectionState.done) {
            return const Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text('Loading live AI model prices…', style: labelStyle),
              ],
            );
          }
          if (snapshot.hasError || (snapshot.data?.isEmpty ?? true)) {
            return Row(
              children: [
                const Expanded(
                  child: Text(
                    "Couldn't load live AI model prices, so this cost stays "
                    'Unknown.',
                    key: Key('ai_models_error'),
                    style: TextStyle(fontSize: 11.5, color: Color(0xFFFB923C)),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _aiModels = null),
                  child: const Text('Retry'),
                ),
              ],
            );
          }
          final models = snapshot.data!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI model (live prices from OpenRouter):',
                style: labelStyle,
              ),
              const SizedBox(height: 8),
              Autocomplete<AiModelPrice>(
                key: const Key('ai_model_field'),
                initialValue: TextEditingValue(text: _aiModel?.name ?? ''),
                displayStringForOption: (model) => model.name,
                optionsBuilder: (value) {
                  final query = value.text.trim().toLowerCase();
                  // The field starts out holding the chosen model's name;
                  // that should list every model, not just itself.
                  final showAll =
                      query.isEmpty || query == _aiModel?.name.toLowerCase();
                  final matches = showAll
                      ? models
                      : models.where(
                          (m) =>
                              m.name.toLowerCase().contains(query) ||
                              m.id.toLowerCase().contains(query),
                        );
                  return matches.take(30);
                },
                onSelected: (model) {
                  // Close the keyboard and the list once a model is picked.
                  FocusManager.instance.primaryFocus?.unfocus();
                  setState(() {
                    _aiModel = model;
                    _aiModelIsDefault = false;
                  });
                },
                fieldViewBuilder:
                    (context, controller, focusNode, onFieldSubmitted) {
                      return TextField(
                        controller: controller,
                        focusNode: focusNode,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          hintText:
                              'Search ${models.length} models, e.g. llama',
                          hintStyle: const TextStyle(color: Color(0xFF52525B)),
                          isDense: true,
                          prefixIcon: const Icon(
                            Icons.search,
                            size: 18,
                            color: Color(0xFF71717A),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: Color(0xFF2A2D35),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: Color(0xFFC6F432),
                            ),
                          ),
                        ),
                      );
                    },
                optionsViewBuilder: (context, onSelected, options) {
                  return Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      color: const Color(0xFF1E2128),
                      elevation: 4,
                      borderRadius: BorderRadius.circular(8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxHeight: 240,
                          maxWidth: 320,
                        ),
                        child: ListView(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          children: [
                            for (final model in options)
                              ListTile(
                                dense: true,
                                title: Text(
                                  model.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                                subtitle: Text(
                                  '\$${_perMillion(model.inputPerMillion)} in · '
                                  '\$${_perMillion(model.outputPerMillion)} out '
                                  'per 1M tokens',
                                  style: const TextStyle(
                                    color: Color(0xFFA1A1AA),
                                    fontSize: 11,
                                  ),
                                ),
                                onTap: () => onSelected(model),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 4),
              if (_aiModelIsDefault && _aiModel != null)
                Text(
                  'Priced with ${_aiModel!.name} for now. Search to compare '
                  'another model.',
                  key: const Key('ai_model_default_note'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFFA1A1AA),
                  ),
                ),
              const Text(
                'Assumes ${AiModelPrice.assumptionLabel}.',
                style: TextStyle(fontSize: 11, color: Color(0xFF71717A)),
              ),
            ],
          );
        },
      ),
    );
  }

  String _perMillion(double value) => value >= 1 || value == 0
      ? value.toStringAsFixed(2)
      : value.toStringAsFixed(3);
}
