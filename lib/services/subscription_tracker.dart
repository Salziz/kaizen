import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/pricing.dart';
import 'shortlist_generator.dart';
import 'stack_summary.dart' show formatMoneyAmount;

/// One tool someone has started paying for (or using on a free plan),
/// tracked after they commit to a stack.
class TrackedSubscription {
  const TrackedSubscription({
    required this.id,
    required this.projectTitle,
    required this.toolName,
    required this.monthlyCost,
    required this.currency,
    required this.priceWhenTracked,
    this.planName,
    this.billingDay,
    this.freeLimit,
    this.freeLimitUnit,
    this.usageAmount,
  });

  final String id;
  final String projectTitle;
  final String toolName;
  final String? planName;

  /// What the person pays a month. Null when the cost is unknown or
  /// usage-based and they haven't entered it.
  final double? monthlyCost;
  final String currency;

  /// The catalogue price for this plan when it was tracked, so a later
  /// catalogue change can be spotted. Null when the catalogue had none.
  final double? priceWhenTracked;

  /// Day of the month the plan renews (1 to 31). Null = not entered.
  final int? billingDay;

  /// A free-plan limit the person wants watched, e.g. 500 (MB).
  final double? freeLimit;
  final String? freeLimitUnit;

  /// How much of [freeLimit] they've used, as they last entered it.
  final double? usageAmount;

  bool get isFree => monthlyCost == 0;

  /// Share of the free limit used, 0 to 1+, or null if not tracked.
  double? get limitUsed {
    final limit = freeLimit, used = usageAmount;
    if (limit == null || used == null || limit <= 0) return null;
    return used / limit;
  }

  TrackedSubscription copyWith({
    String? planName,
    double? monthlyCost,
    double? priceWhenTracked,
    int? billingDay,
    double? freeLimit,
    String? freeLimitUnit,
    double? usageAmount,
  }) => TrackedSubscription(
    id: id,
    projectTitle: projectTitle,
    toolName: toolName,
    planName: planName ?? this.planName,
    monthlyCost: monthlyCost ?? this.monthlyCost,
    currency: currency,
    priceWhenTracked: priceWhenTracked ?? this.priceWhenTracked,
    billingDay: billingDay ?? this.billingDay,
    freeLimit: freeLimit ?? this.freeLimit,
    freeLimitUnit: freeLimitUnit ?? this.freeLimitUnit,
    usageAmount: usageAmount ?? this.usageAmount,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'projectTitle': projectTitle,
    'toolName': toolName,
    'planName': planName,
    'monthlyCost': monthlyCost,
    'currency': currency,
    'priceWhenTracked': priceWhenTracked,
    'billingDay': billingDay,
    'freeLimit': freeLimit,
    'freeLimitUnit': freeLimitUnit,
    'usageAmount': usageAmount,
  };

  factory TrackedSubscription.fromJson(Map<String, dynamic> json) {
    double? num_(Object? v) => v is num ? v.toDouble() : null;
    return TrackedSubscription(
      id: json['id'] as String,
      projectTitle: json['projectTitle'] as String? ?? '',
      toolName: json['toolName'] as String,
      planName: json['planName'] as String?,
      monthlyCost: num_(json['monthlyCost']),
      currency: json['currency'] as String? ?? 'USD',
      priceWhenTracked: num_(json['priceWhenTracked']),
      billingDay: (json['billingDay'] as num?)?.toInt(),
      freeLimit: num_(json['freeLimit']),
      freeLimitUnit: json['freeLimitUnit'] as String?,
      usageAmount: num_(json['usageAmount']),
    );
  }
}

/// Turns chosen tools into tracked subscriptions, using the catalogue
/// plan at the chosen usage for each one's cost.
List<TrackedSubscription> trackChosenTools({
  required String projectTitle,
  required List<String> chosenToolNames,
  required int requestsPerMonth,
  required Map<String, ToolPriceEstimate> catalogue,
  required String Function() newId,
  SalesVolume? sales,
  AiModelPrice? aiModel,
}) {
  return [
    for (final name in chosenToolNames)
      () {
        final estimate = catalogue[name];
        final plan = estimate?.planAt(requestsPerMonth);
        final cost = estimate?.costAtRequests(
          requestsPerMonth,
          sales: sales,
          aiModel: aiModel,
        );
        // A per-token tool is billed by the chosen model, not a plan.
        final planName = estimate?.tokenPriced == true
            ? (cost == null ? null : aiModel?.name)
            : plan?.name;
        return TrackedSubscription(
          id: newId(),
          projectTitle: projectTitle,
          toolName: name,
          planName: planName,
          monthlyCost: cost,
          currency: estimate?.currency ?? 'USD',
          priceWhenTracked: plan?.monthlyAmount ?? cost,
        );
      }(),
  ];
}

/// The next date a plan renews on or after [from]. A billing day past the
/// end of a short month falls on that month's last day.
DateTime nextRenewal(int billingDay, DateTime from) {
  DateTime onDay(int year, int month) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, billingDay.clamp(1, lastDay));
  }

  final today = DateTime(from.year, from.month, from.day);
  final thisMonth = onDay(from.year, from.month);
  return thisMonth.isBefore(today)
      ? onDay(from.year, from.month + 1)
      : thisMonth;
}

class UpcomingRenewal {
  const UpcomingRenewal(this.subscription, this.date, this.daysAway);
  final TrackedSubscription subscription;
  final DateTime date;
  final int daysAway;
}

/// Paid plans with a billing day that renew within [withinDays] of [now],
/// soonest first.
List<UpcomingRenewal> upcomingRenewals(
  List<TrackedSubscription> subs,
  DateTime now, {
  int withinDays = 14,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final result = <UpcomingRenewal>[];
  for (final s in subs) {
    final day = s.billingDay;
    if (day == null || s.isFree) continue;
    final date = nextRenewal(day, today);
    final days = date.difference(today).inDays;
    if (days <= withinDays) result.add(UpcomingRenewal(s, date, days));
  }
  result.sort((a, b) => a.daysAway.compareTo(b.daysAway));
  return result;
}

class MonthlySpend {
  const MonthlySpend({
    required this.totalsByCurrency,
    required this.paidCount,
    required this.freeCount,
    required this.unknownCount,
  });

  final Map<String, double> totalsByCurrency;
  final int paidCount;
  final int freeCount;

  /// Tools whose cost isn't known. The totals leave them out, so the UI
  /// must say the total is incomplete when this is above zero.
  final int unknownCount;

  bool get isComplete => unknownCount == 0;
}

MonthlySpend monthlySpend(List<TrackedSubscription> subs) {
  final totals = <String, double>{};
  var paid = 0, free = 0, unknown = 0;
  for (final s in subs) {
    final cost = s.monthlyCost;
    if (cost == null) {
      unknown++;
    } else if (cost == 0) {
      free++;
    } else {
      paid++;
      totals[s.currency] = (totals[s.currency] ?? 0) + cost;
    }
  }
  return MonthlySpend(
    totalsByCurrency: totals,
    paidCount: paid,
    freeCount: free,
    unknownCount: unknown,
  );
}

class PriceChange {
  const PriceChange(this.subscription, this.oldPrice, this.newPrice);
  final TrackedSubscription subscription;
  final double oldPrice;
  final double newPrice;

  String get message {
    final name = '${subscription.toolName} ${subscription.planName ?? ''}'
        .trim();
    return '$name went from \$${formatMoneyAmount(oldPrice)} to '
        '\$${formatMoneyAmount(newPrice)} a month.';
  }
}

/// Tracked plans whose catalogue price differs from the price when they
/// were tracked. Plans the catalogue no longer lists are skipped, not
/// reported as a change.
List<PriceChange> priceChanges(
  List<TrackedSubscription> subs,
  Map<String, ToolPriceEstimate> catalogue,
) {
  final changes = <PriceChange>[];
  for (final s in subs) {
    final old = s.priceWhenTracked;
    final estimate = catalogue[s.toolName];
    if (old == null || estimate == null) continue;
    double? now;
    if (s.planName != null && estimate.plans.isNotEmpty) {
      now = estimate.plans
          .where((p) => p.name == s.planName)
          .map((p) => p.monthlyAmount)
          .firstOrNull;
    } else if (estimate.plans.isEmpty && !estimate.isPriceUnknown) {
      now = estimate.monthlyAmount;
    }
    if (now != null && (now - old).abs() > 0.005) {
      changes.add(PriceChange(s, old, now));
    }
  }
  return changes;
}

/// Free-plan limits at or above [threshold] used, highest first.
List<TrackedSubscription> nearFreeLimit(
  List<TrackedSubscription> subs, {
  double threshold = 0.8,
}) {
  final near = subs.where((s) => (s.limitUsed ?? 0) >= threshold).toList();
  near.sort((a, b) => b.limitUsed!.compareTo(a.limitUsed!));
  return near;
}

/// Saves tracked subscriptions on the device.
class SubscriptionStore {
  SubscriptionStore({SharedPreferencesAsync? prefs}) : _prefsOverride = prefs;

  static const _key = 'tracked_subscriptions_v1';
  final SharedPreferencesAsync? _prefsOverride;
  late final SharedPreferencesAsync _prefs =
      _prefsOverride ?? SharedPreferencesAsync();

  Future<List<TrackedSubscription>> load() async {
    final raw = await _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return [
        for (final item in list)
          if (item is Map<String, dynamic>) TrackedSubscription.fromJson(item),
      ];
    } on FormatException {
      return [];
    } on TypeError {
      return [];
    }
  }

  Future<void> save(List<TrackedSubscription> subs) =>
      _prefs.setString(_key, jsonEncode([for (final s in subs) s.toJson()]));
}
