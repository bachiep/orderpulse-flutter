import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:orderpulse_flutter/core/di/injection.dart';
import 'package:orderpulse_flutter/core/error/failures.dart';
import 'package:orderpulse_flutter/core/network/token_storage.dart';
import 'package:orderpulse_flutter/core/result/result.dart';
import 'package:orderpulse_flutter/core/theme/app_theme.dart';
import 'package:orderpulse_flutter/core/time/app_clock.dart';
import 'package:orderpulse_flutter/features/dispatch/domain/courier_preset.dart';
import 'package:orderpulse_flutter/features/dispatch/domain/order_state_machine.dart';
import 'package:orderpulse_flutter/features/dispatch/presentation/bloc/order_action_bloc.dart';
import 'package:orderpulse_flutter/features/dispatch/presentation/pages/order_detail_page.dart';
import 'package:orderpulse_flutter/features/dispatch/presentation/widgets/assign_courier_sheet.dart';
import 'package:orderpulse_flutter/features/insights/presentation/bloc/shift_insights_cubit.dart';
import 'package:orderpulse_flutter/features/orders/data/order_repository_impl.dart';
import 'package:orderpulse_flutter/features/orders/domain/order.dart';
import 'package:orderpulse_flutter/features/orders/domain/order_repository.dart';
import 'package:orderpulse_flutter/features/orders/presentation/bloc/order_board_bloc.dart';
import 'package:orderpulse_flutter/features/simulator/data/demo_backend_engine.dart';

class _MockOrderRepository extends Mock implements OrderRepository {}

Order _sampleOrder({
  String id = 'ORD-1026',
  OrderStatus status = OrderStatus.preparing,
  String? riderName,
  int? riderEtaMinutes,
}) {
  final ts = DateTime.utc(2026, 11, 18, 9, 0);
  return Order(
    id: id,
    customerName: 'Pham Ngoc Han',
    customerPhone: '0977 *** 905',
    items: const [
      OrderItem(
        name: 'Banh Mi Chao Dac Biet',
        quantity: 1,
        unitPriceVnd: 69000,
        isPrepped: true,
      ),
    ],
    totalAmountVnd: 69000,
    status: status,
    createdAt: ts,
    updatedAt: ts,
    pickupCode: 'PK-261',
    riderName: riderName,
    riderEtaMinutes: riderEtaMinutes,
  );
}

void main() {
  group('OrderStateMachine.validateCourierAssignment', () {
    test('permits PREPARING and READY orders with valid courier metadata', () {
      for (final status in [OrderStatus.preparing, OrderStatus.ready]) {
        final res = OrderStateMachine.validateCourierAssignment(
          status: status,
          riderName: 'Tran Duc Long',
          riderPhone: '0908 615 294',
          riderPlate: '59-X3 204.88',
          riderVehicle: 'Yamaha Exciter',
          etaMinutes: 6,
        );
        expect(res.isSuccess, isTrue);
      }
    });

    test('rejects NEW, COMPLETED, REJECTED, blank fields, and invalid ETA', () {
      for (final invalidStatus in [
        OrderStatus.newOrder,
        OrderStatus.completed,
        OrderStatus.rejected,
      ]) {
        final res = OrderStateMachine.validateCourierAssignment(
          status: invalidStatus,
          riderName: 'Tran Duc Long',
          riderPhone: '0908 615 294',
          riderPlate: '59-X3 204.88',
          riderVehicle: 'Yamaha Exciter',
          etaMinutes: 6,
        );
        expect(res.failureOrNull, isA<ValidationFailure>());
      }

      final blankRes = OrderStateMachine.validateCourierAssignment(
        status: OrderStatus.preparing,
        riderName: '  ',
        riderPhone: '0908 615 294',
        riderPlate: '59-X3 204.88',
        riderVehicle: 'Yamaha Exciter',
        etaMinutes: 6,
      );
      expect(blankRes.failureOrNull, isA<ValidationFailure>());

      final invalidEta = OrderStateMachine.validateCourierAssignment(
        status: OrderStatus.ready,
        riderName: 'Tran Duc Long',
        riderPhone: '0908 615 294',
        riderPlate: '59-X3 204.88',
        riderVehicle: 'Yamaha Exciter',
        etaMinutes: 0,
      );
      expect(invalidEta.failureOrNull, isA<ValidationFailure>());
    });
  });

  group('OrderRepositoryImpl.assignCourier via Dio + DemoBackendHttpAdapter', () {
    late FixedClock clock;
    late DemoBackendEngine engine;
    late OrderRepositoryImpl repository;

    setUp(() {
      clock = FixedClock(DateTime.utc(2026, 11, 18, 10, 0));
      engine = DemoBackendEngine(
        clock: clock,
        simulatedLatency: Duration.zero,
      );
      final dio = Dio(
        BaseOptions(
          baseUrl: 'https://demo.orderpulse.local',
          headers: {'Authorization': 'Bearer ${engine.activeAccessToken}'},
        ),
      )..httpClientAdapter = DemoBackendHttpAdapter(engine);
      repository = OrderRepositoryImpl(dio: dio);
    });

    test(
      'updates rider fields and updatedAt on PREPARING and READY tickets',
      () async {
        final assignTimestamp = DateTime.utc(2026, 11, 18, 10, 12);
        clock.current = assignTimestamp;

        // ORD-1026 is seeded as PREPARING, ORD-1024 is seeded as READY.
        final preparingRes = await repository.assignCourier(
          orderId: 'ORD-1026',
          riderName: 'Tran Duc Long',
          riderPhone: '0908 615 294',
          riderPlate: '59-X3 204.88',
          riderVehicle: 'Yamaha Exciter',
          etaMinutes: 7,
        );
        expect(preparingRes.isSuccess, isTrue);
        final updatedPreparing = preparingRes.valueOrNull!;
        expect(updatedPreparing.riderName, 'Tran Duc Long');
        expect(updatedPreparing.riderPhone, '0908 615 294');
        expect(updatedPreparing.riderPlate, '59-X3 204.88');
        expect(updatedPreparing.riderVehicle, 'Yamaha Exciter');
        expect(updatedPreparing.riderEtaMinutes, 7);
        expect(updatedPreparing.updatedAt, assignTimestamp);

        final readyRes = await repository.assignCourier(
          orderId: 'ORD-1024',
          riderName: 'Le Minh Tri',
          riderPhone: '0933 209 741',
          riderPlate: '59-T2 991.50',
          riderVehicle: 'Honda Vision',
          etaMinutes: 9,
        );
        expect(readyRes.isSuccess, isTrue);
        expect(readyRes.valueOrNull!.riderName, 'Le Minh Tri');
        expect(readyRes.valueOrNull!.riderEtaMinutes, 9);

        // Verify persisted via GET /orders/:id
        final fetched = await repository.fetchOrderById('ORD-1026');
        expect(fetched.valueOrNull?.riderName, 'Tran Duc Long');
        expect(fetched.valueOrNull?.riderEtaMinutes, 7);
      },
    );

    test(
      'returns Err(ConflictFailure 409) when assigning courier to REJECTED, COMPLETED, or NEW ticket',
      () async {
        // ORD-1019 = REJECTED, ORD-1022 = COMPLETED, ORD-1028 = NEW
        for (final invalidOrderId in ['ORD-1019', 'ORD-1022', 'ORD-1028']) {
          final result = await repository.assignCourier(
            orderId: invalidOrderId,
            riderName: 'Tran Duc Long',
            riderPhone: '0908 615 294',
            riderPlate: '59-X3 204.88',
            riderVehicle: 'Yamaha Exciter',
            etaMinutes: 5,
          );
          expect(result.isErr, isTrue, reason: 'Expected Err for $invalidOrderId');
          final failure = result.failureOrNull!;
          expect(failure, isA<ConflictFailure>());
          expect(failure.code, '409');
        }
      },
    );
  });

  group('OrderActionBloc AssignCourierRequested (droppable)', () {
    late _MockOrderRepository mockRepo;

    setUp(() {
      mockRepo = _MockOrderRepository();
    });

    blocTest<OrderActionBloc, OrderActionState>(
      'drops duplicate courier assignment events while in flight and emits feedbackMessage',
      build: () {
        final order = _sampleOrder(status: OrderStatus.preparing);
        final updated = order.copyWith(
          riderName: 'Tran Duc Long',
          riderPhone: '0908 615 294',
          riderPlate: '59-X3 204.88',
          riderVehicle: 'Yamaha Exciter',
          riderEtaMinutes: 6,
        );
        when(
          () => mockRepo.assignCourier(
            orderId: 'ORD-1026',
            riderName: 'Tran Duc Long',
            riderPhone: '0908 615 294',
            riderPlate: '59-X3 204.88',
            riderVehicle: 'Yamaha Exciter',
            etaMinutes: 6,
          ),
        ).thenAnswer((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 45));
          return Success(updated);
        });
        return OrderActionBloc(orderRepository: mockRepo);
      },
      act: (bloc) {
        final order = _sampleOrder(status: OrderStatus.preparing);
        final event = AssignCourierRequested(
          order: order,
          riderName: 'Tran Duc Long',
          riderPhone: '0908 615 294',
          riderPlate: '59-X3 204.88',
          riderVehicle: 'Yamaha Exciter',
          etaMinutes: 6,
        );
        bloc
          ..add(event)
          ..add(event);
      },
      wait: const Duration(milliseconds: 80),
      expect: () {
        final updated = _sampleOrder(status: OrderStatus.preparing).copyWith(
          riderName: 'Tran Duc Long',
          riderPhone: '0908 615 294',
          riderPlate: '59-X3 204.88',
          riderVehicle: 'Yamaha Exciter',
          riderEtaMinutes: 6,
        );
        return [
          const OrderActionInProgress(orderId: 'ORD-1026'),
          OrderActionSuccess(
            updated,
            feedbackMessage:
                'Courier Tran Duc Long assigned to ORD-1026 (ETA 6m).',
          ),
        ];
      },
      verify: (_) {
        verify(
          () => mockRepo.assignCourier(
            orderId: 'ORD-1026',
            riderName: 'Tran Duc Long',
            riderPhone: '0908 615 294',
            riderPlate: '59-X3 204.88',
            riderVehicle: 'Yamaha Exciter',
            etaMinutes: 6,
          ),
        ).called(1);
      },
    );

    blocTest<OrderActionBloc, OrderActionState>(
      'emits OrderActionFailure immediately when order is COMPLETED',
      build: () => OrderActionBloc(orderRepository: mockRepo),
      act: (bloc) => bloc.add(
        AssignCourierRequested(
          order: _sampleOrder(status: OrderStatus.completed),
          riderName: 'Tran Duc Long',
          riderPhone: '0908 615 294',
          riderPlate: '59-X3 204.88',
          riderVehicle: 'Yamaha Exciter',
          etaMinutes: 6,
        ),
      ),
      expect: () => const [
        OrderActionFailure(
          orderId: 'ORD-1026',
          message:
              'Courier can only be assigned when order is Preparing or Ready (current: Completed).',
        ),
      ],
    );
  });

  group('AssignCourierSheet & OrderDetailPage widget tests (320x640 & 393x852)', () {
    testWidgets(
      'AssignCourierSheet renders cleanly at 320x640 with keyboard insets and supports preset + custom edit',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        CourierAssignmentInput? captured;
        final order = _sampleOrder(
          status: OrderStatus.ready,
          riderName: 'Old Rider',
          riderEtaMinutes: 1, // Clamped safely into 3..25 range
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              viewInsets: EdgeInsets.only(bottom: 180),
            ),
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: AssignCourierSheet(
                  order: order,
                  onSubmitted: (input) => captured = input,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('ETA 3m'), findsOneWidget);

        // Select 2nd preset (Tran Duc Long, default ETA 6m)
        await tester.tap(find.byKey(const ValueKey('courier_preset_courier-02')));
        await tester.pumpAndSettle();
        expect(find.text('ETA 6m'), findsWidgets);

        // Increment ETA to 7m and customize name
        await tester.scrollUntilVisible(
          find.byTooltip('Increase ETA'),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byTooltip('Increase ETA'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('courier_name_field')),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey('courier_name_field')),
          'Pham Gia Bao',
        );
        await tester.tap(find.byKey(const ValueKey('confirm_courier_button')));
        await tester.pumpAndSettle();

        expect(captured, isNotNull);
        expect(captured!.riderName, 'Pham Gia Bao');
        expect(captured!.riderPlate, '59-X3 204.88');
        expect(captured!.etaMinutes, 7);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'End-to-end courier assignment on OrderDetailPage at 393x852 updates detail, OrderBoardBloc, and ShiftInsightsCubit',
      (tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fixedClock = FixedClock(DateTime.utc(2026, 11, 18, 12, 0));
        await configureDependencies(
          clock: fixedClock,
          demoLatency: Duration.zero,
        );
        addTearDown(() => sl.reset(dispose: true));

        final engine = sl<DemoBackendEngine>();
        await sl<TokenStorage>().saveTokens(
          AuthTokens(
            accessToken: engine.activeAccessToken,
            refreshToken: engine.activeRefreshToken,
          ),
        );
        final boardBloc = sl<OrderBoardBloc>()
          ..add(const OrderBoardLoadRequested());
        final insightsCubit = sl<ShiftInsightsCubit>();
        unawaited(insightsCubit.loadShiftOrders());

        final initialOrder =
            engine.ordersSnapshot.firstWhere((o) => o.id == 'ORD-1026');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: OrderDetailPage(
              orderId: 'ORD-1026',
              initialOrder: initialOrder,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('assign_courier_button')),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('assign_courier_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Reassign Courier'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('assign_courier_button')));
        await tester.pumpAndSettle();

        expect(find.text('Assign Delivery Courier'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('courier_preset_courier-03')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('confirm_courier_button')));
        await tester.pumpAndSettle();

        // Detail page updated
        expect(find.text('Le Minh Tri'), findsOneWidget);
        expect(find.text('ETA 9m'), findsOneWidget);

        // OrderBoardBloc & ShiftInsightsCubit synchronized
        if (boardBloc.state case OrderBoardLoaded(:final orders)) {
          final boardOrder = orders.firstWhere((o) => o.id == 'ORD-1026');
          expect(boardOrder.riderName, 'Le Minh Tri');
          expect(boardOrder.riderEtaMinutes, 9);
        }
        final insightsOrder = insightsCubit.state.orders
            .firstWhere((o) => o.id == 'ORD-1026');
        expect(insightsOrder.riderName, 'Le Minh Tri');
        expect(insightsOrder.riderEtaMinutes, 9);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
