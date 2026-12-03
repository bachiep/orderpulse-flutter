import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderpulse_flutter/core/theme/app_theme.dart';
import 'package:orderpulse_flutter/features/insights/domain/shift_csv_exporter.dart';
import 'package:orderpulse_flutter/features/insights/presentation/widgets/shift_csv_export_sheet.dart';
import 'package:orderpulse_flutter/features/insights/presentation/widgets/shift_insights_view.dart';
import 'package:orderpulse_flutter/features/orders/domain/order.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 11, 18, 10, 30);

  final sampleOrders = [
    Order(
      id: 'ORD-2001',
      customerName: '=CMD|\' /C calc\'!A0',
      customerPhone: '+84901234567',
      items: const [
        OrderItem(name: 'Pho Bo Tai Nam', quantity: 2, unitPriceVnd: 72000),
      ],
      totalAmountVnd: 144000,
      status: OrderStatus.completed,
      createdAt: DateTime.utc(2026, 11, 18, 9, 0),
      updatedAt: DateTime.utc(2026, 11, 18, 9, 12),
      readyAt: DateTime.utc(2026, 11, 18, 9, 10),
      completedAt: DateTime.utc(2026, 11, 18, 9, 12),
      riderName: '+84909888777 (Hung)',
    ),
    Order(
      id: 'ORD-2002',
      customerName: 'Nguyen, "Hoang" Nam\nFloor 2',
      customerPhone: '0903 111 222',
      items: const [
        OrderItem(name: 'Com Tam Suon', quantity: 3, unitPriceVnd: 58000),
      ],
      totalAmountVnd: 174000,
      status: OrderStatus.preparing,
      createdAt: DateTime.utc(2026, 11, 18, 10, 10), // 20m elapsed -> OVERDUE
      updatedAt: DateTime.utc(2026, 11, 18, 10, 12),
      riderName: '@SUM(1,2)',
    ),
    Order(
      id: 'ORD-2003',
      customerName: '-MaliciousMinus',
      customerPhone: '0904 000 111',
      items: const [
        OrderItem(name: 'Lau Hai San', quantity: 1, unitPriceVnd: 285000),
      ],
      totalAmountVnd: 285000,
      status: OrderStatus.rejected,
      createdAt: DateTime.utc(2026, 11, 18, 9, 40),
      updatedAt: DateTime.utc(2026, 11, 18, 9, 42),
      rejectionReason: 'Out of stock',
    ),
  ];

  group('ShiftCsvExporter formula neutralization & RFC-4180 escaping', () {
    test(
      'neutralizes all OWASP spreadsheet formula prefixes (=, +, -, @, \\t, \\r)',
      () {
        expect(
          ShiftCsvExporter.escapeCell('=CMD()'),
          "'=CMD()",
        );
        expect(
          ShiftCsvExporter.escapeCell('+84901234567'),
          "'+84901234567",
        );
        expect(
          ShiftCsvExporter.escapeCell('-10+20'),
          "'-10+20",
        );
        expect(
          ShiftCsvExporter.escapeCell('@SUM(A1:A5)'),
          "'@SUM(A1:A5)",
        );
        expect(
          ShiftCsvExporter.escapeCell('\t=1+1'),
          "'\t=1+1",
        );
        expect(
          ShiftCsvExporter.escapeCell('\r=1+1'),
          '"\'\r=1+1"',
        );
        // Safe values remain untouched
        expect(ShiftCsvExporter.escapeCell('Tran Minh Anh'), 'Tran Minh Anh');
        expect(ShiftCsvExporter.escapeCell('0903 418 812'), '0903 418 812');
        expect(ShiftCsvExporter.escapeCell(''), '');
      },
    );

    test('escapes commas, double quotes, newlines, and combined formula quotes per RFC-4180', () {
      expect(
        ShiftCsvExporter.escapeCell('District 1, HCMC'),
        '"District 1, HCMC"',
      );
      expect(
        ShiftCsvExporter.escapeCell('Bun "Dac Biet"'),
        '"Bun ""Dac Biet"""',
      );
      expect(
        ShiftCsvExporter.escapeCell('Line 1\nLine 2'),
        '"Line 1\nLine 2"',
      );
      expect(
        ShiftCsvExporter.escapeCell('=HYPERLINK("http://example.com", "open")'),
        '"\'=HYPERLINK(""http://example.com"", ""open"")"',
      );
    });

    test('exports KPI summary comments, exact header columns, and CRLF rows', () {
      final csv = ShiftCsvExporter.export(orders: sampleOrders, now: fixedNow);
      expect(csv.contains('\r\n'), isTrue);

      final lines = csv.split('\r\n');
      expect(lines[0], '# OrderPulse Shift Report');
      expect(lines[1], '# generatedAtIso,2026-11-18T10:30:00.000Z');
      expect(
        lines[2],
        '# totalOrders,3,completedOrders,1,grossRevenueVnd,144000,avgPrepMinutes,10.0,onTimeSlaPercent,50.0',
      );
      expect(
        lines[3],
        'orderId,status,customerName,itemCount,totalAmountVnd,prepMinutes,slaOutcome,riderName,createdAtIso',
      );
      expect(
        lines[4],
        "ORD-2001,COMPLETED,'=CMD|' /C calc'!A0,2,144000,10.0,ON_TIME,'+84909888777 (Hung),2026-11-18T09:00:00.000Z",
      );
      // ORD-2002 contains embedded newline inside quoted customerName, so inspect full CSV substring
      expect(
        csv,
        contains(
          'ORD-2002,PREPARING,"Nguyen, ""Hoang"" Nam\nFloor 2",3,174000,20.0,OVERDUE,"\'@SUM(1,2)",2026-11-18T10:10:00.000Z',
        ),
      );
      expect(
        lines.last,
        "ORD-2003,REJECTED,'-MaliciousMinus,1,285000,,REJECTED,,2026-11-18T09:40:00.000Z",
      );
    });
  });

  group('ShiftCsvExportSheet & ShiftInsightsView widget tests (320x640 & 393x852)', () {
    String? copiedClipboardText;

    setUp(() {
      copiedClipboardText = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedClipboardText = args['text'] as String?;
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    testWidgets(
      'renders ShiftCsvExportSheet cleanly at narrow 320x640 without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(320, 640)),
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: ShiftCsvExportSheet(
                  orders: sampleOrders,
                  now: fixedNow,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Shift CSV Export'), findsOneWidget);
        expect(find.text('RFC-4180 • Safe'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('shift_csv_preview_text')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'opens ShiftCsvExportSheet from ShiftInsightsView at 393x852 and copies RFC-4180 CSV to clipboard',
      (tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(393, 852)),
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: ShiftInsightsView(
                  orders: sampleOrders,
                  now: fixedNow,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Export Shift CSV'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('export_shift_csv_button')));
        await tester.pumpAndSettle();

        expect(find.text('Shift CSV Export'), findsOneWidget);
        final previewWidget = tester.widget<SelectableText>(
          find.byKey(const ValueKey('shift_csv_preview_text')),
        );
        expect(previewWidget.data, contains("'=CMD|' /C calc'!A0"));
        expect(previewWidget.data, contains("'+84909888777 (Hung)"));

        await tester.tap(find.byKey(const ValueKey('copy_shift_csv_button')));
        await tester.pumpAndSettle();

        expect(copiedClipboardText, isNotNull);
        expect(copiedClipboardText, contains('\r\n'));
        expect(
          copiedClipboardText,
          contains(
            'orderId,status,customerName,itemCount,totalAmountVnd,prepMinutes,slaOutcome,riderName,createdAtIso',
          ),
        );
        expect(
          find.text('Shift CSV (3 rows) copied to clipboard.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
