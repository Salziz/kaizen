/// Building blocks for catalogue prices that change with usage.
///
/// Every figure here comes from a provider's published pricing page (or,
/// for AI models, OpenRouter's public model list). Nothing is interpolated:
/// a usage level no plan covers reads as unknown.
library;

/// One self-serve plan of a tool, e.g. Supabase "Pro" at $25/month.
class PricePlan {
  const PricePlan({
    required this.name,
    required this.monthlyAmount,
    required this.includes,
    this.maxRequests,
  });

  final String name;

  /// Fixed monthly price of the plan in the tool's currency.
  final double monthlyAmount;

  /// The provider's own limits in plain words, e.g. "500 MB database,
  /// 50,000 monthly active users". Shown to the user beside the plan.
  final String includes;

  /// The highest rung of Kaizen's usage ladder (requests a month) this plan
  /// is taken to cover. Null means no ladder rung exceeds it. Providers meter
  /// in their own units (users, events, compute seconds), so this is a stated
  /// assumption that the catalogue's `basis` explains.
  final int? maxRequests;

  bool covers(int requestsPerMonth) =>
      maxRequests == null || requestsPerMonth <= maxRequests!;

  factory PricePlan.fromJson(Map<String, dynamic> json) => PricePlan(
        name: json['name'] as String,
        monthlyAmount: (json['monthlyAmount'] as num).toDouble(),
        includes: json['includes'] as String? ?? '',
        maxRequests: json['maxRequests'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'monthlyAmount': monthlyAmount,
        'includes': includes,
        'maxRequests': maxRequests,
      };
}

/// A fee charged on each sale, e.g. Stripe's 2.9% + $0.30.
class TransactionFee {
  const TransactionFee({required this.percent, required this.fixedPerSale});

  /// Fraction of the sale value, e.g. 0.029 for 2.9%.
  final double percent;

  /// Flat amount per sale, e.g. 0.30.
  final double fixedPerSale;

  double costFor(SalesVolume sales) =>
      sales.salesPerMonth * (sales.averageSale * percent + fixedPerSale);

  String get label {
    final pct = (percent * 100)
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    return '$pct% + \$${fixedPerSale.toStringAsFixed(2)} per sale';
  }

  factory TransactionFee.fromJson(Map<String, dynamic> json) => TransactionFee(
        percent: (json['percent'] as num).toDouble(),
        fixedPerSale: (json['fixedPerSale'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'percent': percent,
        'fixedPerSale': fixedPerSale,
      };
}

/// What the user told Kaizen about expected sales, so per-sale fees can be
/// worked out instead of reading as unknown.
class SalesVolume {
  const SalesVolume({required this.salesPerMonth, required this.averageSale});

  final int salesPerMonth;

  /// Average value of one sale, in the same currency as the fee.
  final double averageSale;

  double get monthlyValue => salesPerMonth * averageSale;

  bool get isValid =>
      salesPerMonth >= 0 && averageSale >= 0 && averageSale.isFinite;
}

/// Per-token prices of one AI model, as OpenRouter publishes them.
class AiModelPrice {
  const AiModelPrice({
    required this.id,
    required this.name,
    required this.inputPerToken,
    required this.outputPerToken,
  });

  /// OpenRouter model id, e.g. "meta-llama/llama-3.3-70b-instruct".
  final String id;
  final String name;

  /// USD per input (prompt) token.
  final double inputPerToken;

  /// USD per output (completion) token.
  final double outputPerToken;

  /// Kaizen's stated assumption for one request to an AI model.
  static const inputTokensPerRequest = 1000;
  static const outputTokensPerRequest = 300;

  static const assumptionLabel =
      'about 1,000 input and 300 output tokens per request';

  double costPerRequest() =>
      inputTokensPerRequest * inputPerToken +
      outputTokensPerRequest * outputPerToken;

  double costAt(int requestsPerMonth) => requestsPerMonth * costPerRequest();

  /// Price per million tokens, the unit providers usually quote.
  double get inputPerMillion => inputPerToken * 1000000;
  double get outputPerMillion => outputPerToken * 1000000;
}
