import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:orderpulse_flutter/core/theme/app_theme.dart';
import 'package:orderpulse_flutter/core/widgets/status_badge.dart';
import 'package:orderpulse_flutter/features/insights/domain/shift_csv_exporter.dart';
import 'package:orderpulse_flutter/features/insights/domain/shift_insights.dart';
import 'package:orderpulse_flutter/features/orders/domain/order.dart';

/// Modal sheet previewing the RFC-4180 formula-safe shift report CSV with 1-tap clipboard copy.
class ShiftCsvExportSheet extends StatelessWidget {
  const ShiftCsvExportSheet({
    super.key,
    required this.orders,
    required this.now,
    this.insights,
  });

  final List<Order> orders;
  final DateTime now;
  final ShiftInsights? insights;

  static Future<void> show(
    BuildContext context, {
    required List<Order> orders,
    required DateTime now,
    ShiftInsights? insights,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ShiftCsvExportSheet(
        orders: orders,
        now: now,
        insights: insights,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kds = KdsColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.84;
    final resolvedInsights =
        insights ?? ShiftInsightsCalculator.compute(orders, now);
    final csvContent = ShiftCsvExporter.export(
      orders: orders,
      now: now,
      insights: resolvedInsights,
    );
    final previewContent = csvContent.replaceAll('\r\n', '\n');

    final monoStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Roboto'],
      fontSize: 11.5,
      height: 1.4,
      color: kds.textPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.table_view_rounded,
                  size: 20,
                  color: kds.brandAccent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Shift CSV Export',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: kds.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: kds.statusReadyContainer,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: kds.statusReady.withValues(alpha: 0.65),
                    ),
                  ),
                  child: Text(
                    'RFC-4180 • Safe',
                    style: tabularStyle(
                      textTheme.labelSmall?.copyWith(
                        color: kds.onStatusReadyContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${orders.length} ticket(s) • ${formatVnd(resolvedInsights.grossRevenueVnd)} revenue • Formula prefixes neutralized',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: tabularStyle(
                textTheme.bodySmall?.copyWith(color: kds.textSecondary),
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kds.cardElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kds.border),
                ),
                child: SingleChildScrollView(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SelectableText(
                      previewContent,
                      key: const ValueKey('shift_csv_preview_text'),
                      style: monoStyle,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                    child: const Text(
                      'Close',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('copy_shift_csv_button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      final nav = Navigator.of(context);
                      await Clipboard.setData(ClipboardData(text: csvContent));
                      if (nav.canPop()) {
                        nav.pop();
                      }
                      messenger?.showSnackBar(
                        SnackBar(
                          content: Text(
                            'Shift CSV (${orders.length} rows) copied to clipboard.',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text(
                      'Copy CSV',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
