import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/catalogue_repository.dart';
import '../services/shortlist_generator.dart';
import '../services/stack_summary.dart' show formatMoneyAmount;
import '../services/subscription_tracker.dart';
import '../theme/kaizen_theme.dart';
import '../widgets/k_widgets.dart';

/// Everything the person is tracking: monthly spend, alerts, renewals
/// coming up, and each tool, editable.
class SubscriptionsScreen extends StatefulWidget {
  const SubscriptionsScreen({super.key, this.store, this.catalogue, this.now});

  final SubscriptionStore? store;
  final Map<String, ToolPriceEstimate>? catalogue;

  /// Injected in tests.
  final DateTime Function()? now;

  @override
  State<SubscriptionsScreen> createState() => SubscriptionsScreenState();
}

class SubscriptionsScreenState extends State<SubscriptionsScreen> {
  late final SubscriptionStore _store = widget.store ?? SubscriptionStore();
  List<TrackedSubscription>? _subs;

  Map<String, ToolPriceEstimate> get _catalogue =>
      widget.catalogue ?? CatalogueRepository.instance.catalogue;

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// Reloads from the device; called when the tab is shown again.
  Future<void> reload() async {
    final subs = await _store.load();
    if (mounted) setState(() => _subs = subs);
  }

  Future<void> _save(List<TrackedSubscription> subs) async {
    setState(() => _subs = subs);
    await _store.save(subs);
  }

  @override
  Widget build(BuildContext context) {
    final subs = _subs;
    return SafeArea(
      child: subs == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  const Text(
                    'All projects',
                    style: TextStyle(color: KColors.muted, fontSize: 13),
                  ),
                  Text('Subscriptions', style: kDisplay.copyWith(fontSize: 28)),
                  const SizedBox(height: 16),
                  if (subs.isEmpty) _empty() else ..._content(subs),
                ],
              ),
            ),
    );
  }

  Widget _empty() => const KCard(
    key: Key('subscriptions_empty'),
    padding: EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.receipt_long_outlined, color: KColors.accent, size: 28),
        SizedBox(height: 12),
        Text(
          'Nothing tracked yet',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: KColors.text,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Open a project, mark the tools you are going with, and tap '
          '"Track these tools". Kaizen then keeps an eye on what they cost, '
          'when they renew and when a price changes.',
          style: TextStyle(color: KColors.muted, fontSize: 14, height: 1.4),
        ),
      ],
    ),
  );

  List<Widget> _content(List<TrackedSubscription> subs) {
    final now = (widget.now ?? DateTime.now)();
    final spend = monthlySpend(subs);
    final renewals = upcomingRenewals(subs, now);
    final changes = priceChanges(subs, _catalogue);
    final near = nearFreeLimit(subs);
    final totals = spend.totalsByCurrency.entries
        .map(
          (e) =>
              '${e.key == 'USD' ? '\$' : '${e.key} '}'
              '${formatMoneyAmount(e.value)}',
        )
        .join(' + ');

    return [
      Container(
        key: const Key('monthly_spend_card'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: KColors.accent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Spending a month',
              style: TextStyle(color: KColors.accentDeep, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              totals.isEmpty ? '\$0' : totals,
              key: const Key('monthly_spend_total'),
              style: kDisplay.copyWith(fontSize: 34, color: KColors.onAccent),
            ),
            const SizedBox(height: 4),
            Text(
              [
                '${spend.paidCount} paid',
                '${spend.freeCount} on free plans',
                if (spend.unknownCount > 0)
                  '${spend.unknownCount} not counted (cost unknown)',
              ].join(' · '),
              style: const TextStyle(color: KColors.accentDeep, fontSize: 13),
            ),
          ],
        ),
      ),
      for (final s in near) ...[
        const SizedBox(height: 12),
        _alert(
          key: Key('limit_alert_${s.toolName}'),
          icon: Icons.warning_amber_rounded,
          title:
              '${s.toolName} is at ${(s.limitUsed! * 100).round()}% of its free plan',
          body:
              '${formatMoneyAmount(s.usageAmount!)} of ${formatMoneyAmount(s.freeLimit!)}'
              '${s.freeLimitUnit == null ? '' : ' ${s.freeLimitUnit}'} used.',
        ),
      ],
      for (final c in changes) ...[
        const SizedBox(height: 12),
        _alert(
          key: Key('price_alert_${c.subscription.toolName}'),
          icon: Icons.trending_up,
          title: 'Price change',
          body: c.message,
          action: TextButton(
            onPressed: () => _save([
              for (final s in subs)
                s.id == c.subscription.id
                    ? s.copyWith(
                        priceWhenTracked: c.newPrice,
                        monthlyCost: c.newPrice,
                      )
                    : s,
            ]),
            child: const Text('Update my cost'),
          ),
        ),
      ],
      if (renewals.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text('Coming up', style: kDisplay.copyWith(fontSize: 16)),
        const SizedBox(height: 8),
        KCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final r in renewals)
                _row(
                  r.subscription,
                  subtitle: r.daysAway == 0
                      ? 'Renews today'
                      : r.daysAway == 1
                      ? 'Renews tomorrow'
                      : 'Renews in ${r.daysAway} days',
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 20),
      Text('Everything you track', style: kDisplay.copyWith(fontSize: 16)),
      const SizedBox(height: 8),
      KCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final s in subs)
              _row(
                s,
                subtitle: [
                  s.projectTitle,
                  if (s.billingDay != null) 'renews on day ${s.billingDay}',
                ].where((e) => e.isNotEmpty).join(' · '),
                onTap: () => _edit(s, subs),
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Tap a tool to add its billing day or a free-plan limit to watch.',
        style: TextStyle(color: KColors.faint, fontSize: 12),
      ),
    ];
  }

  Widget _alert({
    required Key key,
    required IconData icon,
    required String title,
    required String body,
    Widget? action,
  }) => KCard(
    key: key,
    color: KColors.warningBg,
    borderColor: KColors.warningBorder,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: KColors.warningFg, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFFED7AA),
                ),
              ),
              const SizedBox(height: 2),
              Text(body, style: const TextStyle(color: KColors.warningFg)),
              ?action,
            ],
          ),
        ),
      ],
    ),
  );

  String _cost(TrackedSubscription s) {
    final c = s.monthlyCost;
    if (c == null) return 'Unknown';
    if (c == 0) return 'Free';
    return '${s.currency == 'USD' ? '\$' : '${s.currency} '}${formatMoneyAmount(c)}';
  }

  Widget _row(
    TrackedSubscription s, {
    required String subtitle,
    VoidCallback? onTap,
  }) {
    final category = _catalogue[s.toolName]?.category ?? '';
    final name = s.planName == null
        ? s.toolName
        : '${s.toolName} ${s.planName}';
    return InkWell(
      key: onTap == null ? null : Key('tracked_${s.toolName}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CategoryBadge(category: category, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: KColors.text,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: KColors.muted,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              _cost(s),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: KColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(
    TrackedSubscription s,
    List<TrackedSubscription> subs,
  ) async {
    final cost = TextEditingController(
      text: s.monthlyCost == null ? '' : formatMoneyAmount(s.monthlyCost!),
    );
    final day = TextEditingController(text: s.billingDay?.toString() ?? '');
    final limit = TextEditingController(
      text: s.freeLimit == null ? '' : formatMoneyAmount(s.freeLimit!),
    );
    final unit = TextEditingController(text: s.freeLimitUnit ?? '');
    final used = TextEditingController(
      text: s.usageAmount == null ? '' : formatMoneyAmount(s.usageAmount!),
    );
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];

    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      filled: true,
      fillColor: KColors.surfaceHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: KColors.surface,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.toolName, style: kDisplay.copyWith(fontSize: 20)),
            const SizedBox(height: 16),
            TextField(
              key: const Key('edit_cost'),
              controller: cost,
              keyboardType: TextInputType.number,
              inputFormatters: digits,
              decoration: deco('What you pay a month (${s.currency})'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('edit_billing_day'),
              controller: day,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: deco('Billing day of the month (1 to 31)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('edit_used'),
                    controller: used,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: deco('Used so far'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('edit_limit'),
                    controller: limit,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: deco('Free limit'),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 80,
                  child: TextField(controller: unit, decoration: deco('Unit')),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('edit_save'),
              onPressed: () => Navigator.pop(context, 'save'),
              style: FilledButton.styleFrom(
                backgroundColor: KColors.accent,
                foregroundColor: KColors.onAccent,
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Save'),
            ),
            TextButton(
              key: const Key('edit_remove'),
              onPressed: () => Navigator.pop(context, 'remove'),
              style: TextButton.styleFrom(foregroundColor: KColors.danger),
              child: const Text('Stop tracking'),
            ),
          ],
        ),
      ),
    );

    if (result == 'remove') {
      await _save([
        for (final x in subs)
          if (x.id != s.id) x,
      ]);
    } else if (result == 'save') {
      final d = int.tryParse(day.text);
      final updated = TrackedSubscription(
        id: s.id,
        projectTitle: s.projectTitle,
        toolName: s.toolName,
        planName: s.planName,
        monthlyCost: double.tryParse(cost.text),
        currency: s.currency,
        priceWhenTracked: s.priceWhenTracked,
        billingDay: d != null && d >= 1 && d <= 31 ? d : null,
        freeLimit: double.tryParse(limit.text),
        freeLimitUnit: unit.text.trim().isEmpty ? null : unit.text.trim(),
        usageAmount: double.tryParse(used.text),
      );
      await _save([for (final x in subs) x.id == s.id ? updated : x]);
    }
    for (final c in [cost, day, limit, unit, used]) {
      c.dispose();
    }
  }
}
