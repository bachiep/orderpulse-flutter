import 'dart:math' as math;

import 'package:orderpulse_flutter/features/insights/domain/shift_insights.dart';
import 'package:orderpulse_flutter/features/orders/domain/order.dart';
import 'package:orderpulse_flutter/features/orders/domain/order_sla.dart';

/// Pure-Dart RFC-4180 CSV exporter for shift KPI summaries and ticket rows
/// with OWASP spreadsheet formula-injection neutralization.
abstract final class ShiftCsvExporter {
  static const List<String> ticketHeaders = [
    'orderId',
    'status',
    'customerName',
    'itemCount',
    'totalAmountVnd',
    'prepMinutes',
    'slaOutcome',
    'riderName',
    'createdAtIso',
  ];

  static const Set<String> _dangerousPrefixes = {
    '=',
    '+',
    '-',
    '@',
    '\t',
    '\r',
  };

  /// Prefixes a leading single quote (`'`) when [value] begins with a character
  /// that spreadsheet engines evaluate as an active formula (`=`, `+`, `-`, `@`, `\t`, `\r`).
  static String neutralizeFormulaPrefix(String value) {
    if (value.isEmpty) return value;
    if (_dangerousPrefixes.contains(value[0])) {
      return "'$value";
    }
    return value;
  }

  /// Escapes a CSV cell per RFC-4180 after optional formula-prefix neutralization.
  static String escapeCell(
    String value, {
    bool neutralizeFormula = true,
  }) {
    final safe = neutralizeFormula ? neutralizeFormulaPrefix(value) : value;
    final requiresQuotes = safe.contains(',') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r');
    if (!requiresQuotes) return safe;
    final escapedQuotes = safe.replaceAll('"', '""');
    return '"$escapedQuotes"';
  }

  /// Builds the full RFC-4180 shift report CSV including `#` summary comment headers.
  static String export({
    required List<Order> orders,
    required DateTime now,
    ShiftInsights? insights,
    String lineEnding = '\r\n',
  }) {
    final resolvedInsights =
        insights ?? ShiftInsightsCalculator.compute(orders, now);
    final lines = <String>[
      '# OrderPulse Shift Report',
      '# generatedAtIso,${now.toUtc().toIso8601String()}',
      '# totalOrders,${resolvedInsights.totalOrders},'
          'completedOrders,${resolvedInsights.completedOrders},'
          'grossRevenueVnd,${resolvedInsights.grossRevenueVnd},'
          'avgPrepMinutes,${resolvedInsights.avgPrepMinutes.toStringAsFixed(1)},'
          'onTimeSlaPercent,${resolvedInsights.onTimeSlaPercent.toStringAsFixed(1)}',
      ticketHeaders.join(','),
    ];

    for (final order in orders) {
      final row = [
        escapeCell(order.id),
        escapeCell(order.status.apiValue),
        escapeCell(order.customerName),
        '${order.totalItemCount}',
        '${order.totalAmountVnd}',
        _formatPrepMinutes(order, now),
        escapeCell(_resolveSlaOutcome(order, now)),
        escapeCell(order.riderName ?? ''),
        escapeCell(order.createdAt.toUtc().toIso8601String(),
            neutralizeFormula: false),
      ];
      lines.add(row.join(','));
    }

    return lines.join(lineEnding);
  }

  static String _formatPrepMinutes(Order order, DateTime now) {
    if (order.status == OrderStatus.rejected) {
      return '';
    }
    if (order.status == OrderStatus.ready ||
        order.status == OrderStatus.completed) {
      final finish = order.readyAt ?? order.completedAt ?? order.updatedAt;
      final minutes =
          math.max(1.0, finish.difference(order.createdAt).inSeconds / 60.0);
      return minutes.toStringAsFixed(1);
    }
    final elapsed =
        math.max(0.0, now.difference(order.createdAt).inSeconds / 60.0);
    return elapsed.toStringAsFixed(1);
  }

  static String _resolveSlaOutcome(Order order, DateTime now) {
    if (order.status == OrderStatus.rejected) {
      return 'REJECTED';
    }
    if (order.status == OrderStatus.ready ||
        order.status == OrderStatus.completed) {
      final finish = order.readyAt ?? order.completedAt ?? order.updatedAt;
      return finish.difference(order.createdAt) <=
              Duration(minutes: order.targetPrepMinutes)
          ? 'ON_TIME'
          : 'OVERDUE';
    }
    final sla = OrderSlaEvaluator.evaluate(order, now);
    return switch (sla.urgency) {
      SlaUrgency.overdue => 'OVERDUE',
      SlaUrgency.warning => 'AT_RISK',
      SlaUrgency.healthy || SlaUrgency.none => 'ON_TRACK',
    };
  }
}
