# OrderPulse — Realtime Merchant Order & Kitchen Dispatch Monitor

Real-time O2O merchant Kitchen Display System (KDS) and dispatch app built with Flutter, `flutter_bloc`, Dio (`QueuedInterceptorsWrapper`), WebSockets, and `CustomPainter` shift analytics. Features single-flight JWT refresh, live `AppClock`-driven prep SLA countdowns, per-item prep checklists, and an interactive Demo Mode — [try the Live Web Demo](https://bachiep.github.io/orderpulse-flutter/).

[![Flutter CI](https://github.com/bachiep/orderpulse-flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/bachiep/orderpulse-flutter/actions/workflows/ci.yml)
[![Live Web Demo](https://img.shields.io/badge/Demo-Try%20Live%20Web%20App-0EA5E9?logo=googlechrome&logoColor=white)](https://bachiep.github.io/orderpulse-flutter/)
[![Release APK](https://img.shields.io/badge/APK-v2.2.0%20Release-10B981?logo=android&logoColor=white)](https://github.com/bachiep/orderpulse-flutter/releases/tag/v2.2.0)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

---

## Overview

- **Problem:** Realtime O2O merchant & kitchen dispatch dashboards commonly break in production under four operational failure modes:
  1. **Concurrent `401` Refresh Races:** Firing multiple dashboard APIs simultaneously as a short-lived access token expires triggers parallel `/auth/refresh` requests, causing false logouts under refresh-token rotation.
  2. **Missed Prep SLA Windows & Unchecked Line Items:** Static order timestamps force cooks to calculate prep urgency manually and mark tickets ready without line-by-line verification.
  3. **Duplicate Dispatch Writes & Invalid Transitions:** Rapid double-taps on "Accept & Prepare" submit duplicate `PATCH` mutations, while weak UI-only checks allow skipping kitchen preparation stages or rejecting orders without a reason.
  4. **Aggressive WebSocket Reconnect Loops & Resource Leaks:** Dropping Wi-Fi/cellular causes tight retry loops or leaked `Timer` and `StreamSubscription` instances across sign-out transitions.
- **Solution:** OrderPulse separates transport concerns behind domain repository interfaces wired via `get_it` scopes, enabling both **Live Server Mode** (`Dio` + `WebSocketChannel` + `FlutterSecureStorage`) and **Standalone Interactive Demo Mode** (an in-memory `HttpClientAdapter` + controllable stream source running through the exact same `Dio` interceptors and BLoCs), wrapped in a high-contrast KDS Dark/Light interface (`v2.2.0`).
- **Try Live in Browser:** [Open OrderPulse Web Demo (`bachiep.github.io/orderpulse-flutter`)](https://bachiep.github.io/orderpulse-flutter/) — tap **Try Demo Merchant** to test the live KDS queue, prep checklists, interactive courier dispatch assignment, 80mm thermal slip preview, formula-safe Shift CSV export, and network simulator directly without installing an APK.

---

## Architecture

```mermaid
flowchart LR
    UI["Presentation (OrderBoardPage, OrderDetailPage, ShiftInsightsView, SimulatorSheet)"] --> Blocs["flutter_bloc (AuthBloc, OrderBoardBloc, OrderSearchBloc, OrderActionBloc, OrderStreamBloc, ShiftInsightsCubit)"]
    Blocs --> Domain["Domain Contracts & Calculators (OrderStateMachine, OrderSlaEvaluator, ShiftInsightsCalculator, OrderRepository)"]
    Domain --> Data["Data Layer (OrderRepositoryImpl, AuthRepositoryImpl)"]
    Data --> Net["Dio + AuthInterceptor (QueuedInterceptorsWrapper)"]
    Net --> LiveAPI["Live REST & WebSocket Server"]
    Net --> DemoAdapter["DemoBackendHttpAdapter + DemoOrderRealtimeDataSource (DI Scope)"]
    Net --> Tokens["TokenStorage (FlutterSecureStorage / InMemoryTokenStorage)"]
```

### Queued `401` Refresh & WebSocket Reconnect Flow

```mermaid
sequenceDiagram
    participant Board as OrderBoardBloc (3 Parallel Calls)
    participant Queue as AuthInterceptor (QueuedInterceptorsWrapper)
    participant Bare as Bare Dio (Shared HttpClientAdapter)
    participant Store as TokenStorage
    participant API as REST Server / DemoBackendEngine

    Board->>Queue: GET /orders, GET /orders/stats, GET /merchant/profile
    Queue->>API: Attach Bearer expired_v1 (3 concurrent requests)
    API-->>Queue: 3x 401 Unauthorized
    Note over Queue: Serialized in onError queue
    Queue->>Bare: Req #1 calls POST /auth/refresh ONCE
    Bare->>API: POST /auth/refresh
    API-->>Bare: 200 OK (access_v2, refresh_v2)
    Queue->>Store: Save rotated tokens
    Queue->>Bare: Retry Req #1 with Bearer access_v2
    Queue->>Bare: Req #2 & #3 see token != expired_v1 -> skip refresh, retry directly
    Bare-->>Board: 3x 200 OK (zero user logout)
```

### Core Design Decisions

- **Single-Flight `QueuedInterceptorsWrapper` (`lib/core/network/auth_interceptor.dart` & `dio_client.dart`):**
  - Serializes `401` handling so 3 concurrent expired-token calls trigger **exactly 1** `/auth/refresh` request.
  - Uses an isolated bare `Dio` factory sharing the active `HttpClientAdapter` (without `AuthInterceptor`) to prevent queue re-entrancy deadlocks during refresh and retries, and clears credentials + notifies `AuthBloc` if refresh itself returns `401`.
- **High-Contrast KDS Theme & Live `AppClock` SLA Triage (`lib/core/theme/app_theme.dart`, `lib/features/orders/domain/order_sla.dart`):**
  - Defaults to OLED-friendly KDS Dark (`#0C0F17` canvas, `#151B28` cards, `1px` crisp borders) with instant Daylight Light mode toggle, semantic status tokens (`NEW` Amber `#F59E0B`, `PREPARING` Sky `#0284C7`, `READY` Emerald `#16A34A`, `COMPLETED` Slate `#64748B`, `REJECTED`/`OVERDUE` Crimson `#DC2626`), and `FontFeature.tabularFigures()` across metrics and countdowns.
  - `OrderSlaEvaluator` computes 15-minute target prep SLA countdown badges (`13m left` -> `3m left` -> `+4m OVERDUE`), powers the 1-tap `Urgent SLA` filter chip and `SLA Urgency First` priority sorting in `OrderBoardBloc`, and refreshes via lifecycle-safe periodic timers cancelled cleanly on `dispose()`.
- **Enriched Dispatch Workspace, Courier Assignment, Prep Guard & 80mm Thermal Slip (`lib/features/dispatch/`):**
  - `OrderDetailPage` renders a timestamped Order Lifecycle Stepper (`Placed`, `Kitchen Accepted`, `Ready for Pickup`, `Completed`/`Rejected`), an interactive Per-Item Kitchen Prep Checklist (`X/Y prepped`) persisted via `PATCH /orders/:id/items/:index`, allergen/kitchen note banners, an interactive Courier & Delivery Dispatch card (`AssignCourierSheet` via `PATCH /orders/:id/courier` with 3 nearby O2O courier presets, custom rider fields, and `3..25m` ETA), and an **80mm Thermal Kitchen Slip** modal preview (`KitchenSlipSheet`).
  - Tapping `Mark Ready` while any prep checklist item remains unchecked triggers `UncheckedPrepGuardDialog` (`Cancel / Review Items` vs `Mark Ready Anyway`) before `OrderActionBloc` (`droppable()`) validates `OrderStateMachine` (`NEW -> PREPARING -> READY -> COMPLETED` or `NEW -> REJECTED` with a non-empty rejection reason).
- **2-Tab Navigation Shell, `CustomPainter` Shift Insights & Formula-Safe CSV Export (`lib/features/insights/`):**
  - `ShiftInsightsCalculator` dynamically derives `Completed Orders`, `Gross Revenue`, `Avg Prep Time`, `On-Time SLA %`, hourly volume buckets, status mix, and ranked **Top 5 Dishes** from live shift orders, visualized via custom `HourlyVolumeChart` and `StatusDistributionChart` `CustomPainter`s.
  - `ShiftCsvExporter` + `ShiftCsvExportSheet` export shift KPI comment summaries and per-ticket RFC-4180 CSV rows while neutralizing OWASP spreadsheet formula-injection prefixes (`=`, `+`, `-`, `@`, `\t`, `\r`) with a leading `'`.
- **Bounded Exponential-Backoff WebSocket Stream (`lib/features/realtime/presentation/bloc/order_stream_bloc.dart`):**
  - Processes `ORDER_CREATED`, `ORDER_CANCELLED`, and `RIDER_ASSIGNED` events with bounded exponential backoff (`1s -> 2s -> 4s -> 8s -> max 16s`) and explicit `Timer` + `StreamSubscription` cancellation in `close()`.
- **Clean DI Mode Switching (`lib/core/di/injection.dart`):**
  - Swaps between Demo and Live environments via `get_it` scopes (`environment-scope`)—keeping UI widgets and Blocs completely free of `if (isDemo)` branches.

---

## Tech Stack

| Layer | Technology | Purpose |
| :--- | :--- | :--- |
| Language & Runtime | Dart `3.11.4` / Flutter `3.41.6` | Sound null safety, `sealed class Result<T>` & `Failure` exhaustive pattern matching |
| State Management | `flutter_bloc`, `bloc_concurrency`, `equatable` | Unidirectional data flow, `restartable()` search debounce, `droppable()` dispatch actions |
| Navigation & DI | `go_router`, `get_it` | Auth-guarded declarative routing (`AuthSessionGate`), scoped Live/Demo DI container |
| Networking & Security | `dio`, `web_socket_channel`, `flutter_secure_storage` | `QueuedInterceptorsWrapper` refresh queue, live WebSocket stream, Keystore/Keychain JWT storage |
| UI & Visualization | Material 3 (`useMaterial3: true`), `CustomPainter`, `intl` | KDS Dark/Light themes, custom bar/donut charts, tabular figures, VND formatting, 320px-safe layouts |
| Testing | `flutter_test`, `bloc_test`, `mocktail` | Real `Dio` `HttpClientAdapter` concurrency tests, `FixedClock` SLA/insights tests, widget & overflow tests |

---

## Quick Start

### Option A — Standalone Interactive Demo APK (No Backend Required)
1. Download `app-release.apk` from [**GitHub Releases (`v2.2.0`)**](https://github.com/bachiep/orderpulse-flutter/releases/tag/v2.2.0) and install on Android.
2. On the login screen, tap **"Try Demo Merchant"** to enter the pre-seeded KDS Dark kitchen dispatch board immediately.
3. Use the **Urgent SLA** filter chip or **SLA Urgency First** sort chip to bring overdue tickets (`+4m OVERDUE`) to the top of the board.
4. Tap any order card to toggle the **Kitchen Prep Checklist**, assign or reassign a delivery rider via **Assign / Reassign Courier**, preview the **80mm Thermal Kitchen Slip**, step through **Order Lifecycle** transitions (with the unchecked-item `Mark Ready` guard), or switch to the **Shift Insights** bottom tab and tap **Export Shift CSV**.
5. Tap the **Simulator (`science` icon)** in the top bar to test:
   - **Push Incoming Live Order** (live WebSocket `ORDER_CREATED` alert banner + prepend)
   - **Expire Token & Fire 3 Parallel Requests** (live `Dio` trace showing `3/3 200 OK` with `1x /auth/refresh`)
   - **Drop & Reconnect WebSocket Stream** / **Hold Socket Offline** (watch `Reconnecting (attempt 1 -> 2 -> 3)` backoff)
   - **Simulate Refresh Expired (`401 -> Logout`)** (verifies token wipe & auth guard redirect)

### Option B — Run From Source (Demo or Live Server Mode)
**Prerequisites:** Flutter SDK `3.41.x+` (Dart `3.11+`), Android Studio / Emulator or Chrome.

```bash
cp .env.example .env
flutter pub get

# 1. Default standalone Interactive Demo Mode
flutter run

# 2. Live Server Mode (Android Emulator uses 10.0.2.2 to reach host localhost)
flutter run \
  --dart-define=APP_ENV=live \
  --dart-define=API_BASE_URL=http://10.0.2.2:8301 \
  --dart-define=WS_BASE_URL=ws://10.0.2.2:8301/ws/orders

# 3. Live Server Mode on iOS Simulator, Desktop, or Web
flutter run \
  --dart-define=APP_ENV=live \
  --dart-define=API_BASE_URL=http://localhost:8301 \
  --dart-define=WS_BASE_URL=ws://localhost:8301/ws/orders
```

---

## Core Screens & Workflow

### Mobile UI Preview (`393x852 @2x`, KDS Dark Default)

| Demo Login & Live Config | Live Queue & SLA Urgency Sort | Kitchen Detail & Prep Checklist |
| :---: | :---: | :---: |
| <img src="docs/screenshots/01-login-demo-entry.png" width="210" alt="Login Demo Entry" /> | <img src="docs/screenshots/02-order-board-live.png" width="210" alt="Order Board Live" /> | <img src="docs/screenshots/03-order-detail-dispatch.png" width="210" alt="Order Detail Dispatch" /> |
| 1-tap Demo Merchant entry + collapsible Live endpoint settings | Unclipped 2-line AppBar, `Urgent SLA` & `SLA Urgency First` triage, and `+4m OVERDUE` pinned at top | Lifecycle stepper, `Kitchen Slip` button, interactive prep checklist (`1/2 prepped`), and rider card |

| 80mm Thermal Kitchen Slip | Shift Insights Analytics | 401 Queue & Stream Simulator |
| :---: | :---: | :---: |
| <img src="docs/screenshots/06-kitchen-slip-preview.png" width="210" alt="80mm Thermal Kitchen Slip" /> | <img src="docs/screenshots/04-shift-insights-analytics.png" width="210" alt="Shift Insights Analytics" /> | <img src="docs/screenshots/05-simulator-sheet.png" width="210" alt="Network & Stream Simulator" /> |
| Monospace 80mm ESC/POS ticket preview with SLA tag, kitchen note, item prep state, and total | KPI grid, `CustomPainter` hourly bar & donut charts, and Top 5 Dishes | Live `3x 401 -> 1x /auth/refresh` verification right on device |

1. **Login & Server Config (`LoginPage`):** 1-tap Demo Merchant entry alongside expandable Live Server endpoint settings (`API_BASE_URL`, `WS_BASE_URL`), theme toggle, and keyboard-safe scroll insets.
2. **Live Queue (`OrderBoardPage` Tab 1):** Unclipped 2-line AppBar (`OrderPulse` + `District 1 • Demo Kitchen`), compact `LIVE`/`SYNCING`/`OFFLINE` status pill, interactive queue summary strip (`Active` / `Urgent SLA` / `Ready`), debounced search, status filter chips, 1-tap `Urgent SLA` quick filter & `SLA Urgency First` priority sort chips, SLA-badged cards, infinite scroll (`Load More`), pull-to-refresh, and all 4 explicit UI states (`Loading`, `Loaded`, `Empty` CTA, `Error` Retry).
3. **Kitchen Ticket, Courier Dispatch, Prep Guard & Thermal Slip (`OrderDetailPage`, `AssignCourierSheet`, `UncheckedPrepGuardDialog`, `KitchenSlipSheet`, `RejectOrderDialog`):** Timestamped Order Lifecycle Stepper, interactive Per-Item Kitchen Prep Checklist (`X/Y prepped`), unchecked-item confirmation guard on `Mark Ready`, monospace 80mm thermal Kitchen Slip preview modal, allergen/kitchen note banner, interactive Courier & Delivery Dispatch card (`AssignCourierSheet` with 3 nearby O2O couriers + custom rider edit + `3..25m` ETA), disabled invalid transitions in the 2x2 bottom action bar, and mandatory non-empty rejection reason dialog.
4. **Shift Insights & CSV Export (`ShiftInsightsView`, `ShiftCsvExportSheet` Tab 2):** Real-time KPI grid (`Completed Orders`, `Gross Revenue`, `Avg Prep Time`, `On-Time SLA %`), `CustomPainter` Hourly Order Volume Bar Chart, Status Distribution Donut Ring, dynamically ranked Top 5 Dishes, and 1-tap formula-safe RFC-4180 **Export Shift CSV** preview & clipboard copy.
5. **Network & Stream Simulator (`SimulatorSheet`):** Real-time verification of `AuthInterceptor` queueing and `OrderStreamBloc` exponential-backoff recovery right on device.

---

## Testing

```bash
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --timeout 30s
flutter build apk --release
```

Verified locally:
- **`flutter analyze --no-pub`:** `No issues found!`
- **`flutter test --no-pub --concurrency=1 --timeout 30s`:** **`71/71` tests passed** across `19` test files, covering:
  - Real `Dio` + custom `HttpClientAdapter` proving 3 concurrent `401` calls trigger exactly `1` `/auth/refresh` and all 3 retry & succeed, plus refresh `401` logout (`test/core/auth_interceptor_test.dart`).
  - `OrderSlaEvaluator` deterministic countdown transitions (`11m left` -> `3m left` -> `+4m OVERDUE`), urgent filtering, and `SLA Urgency First` priority comparator using `FixedClock` (`test/features/orders/order_sla_test.dart`).
  - Interactive courier dispatch (`assignCourier`) across `OrderStateMachine`, `OrderRepositoryImpl` + `DemoBackendHttpAdapter` (`200` on `PREPARING`/`READY`, `409` on `NEW`/`COMPLETED`/`REJECTED`), `OrderActionBloc` (`droppable()`), and `AssignCourierSheet` (`test/features/dispatch/courier_assignment_test.dart`).
  - `ShiftInsightsCalculator`, `ShiftInsightsCubit`, and `ShiftCsvExporter` RFC-4180 escaping + OWASP spreadsheet formula-injection neutralization (`=`, `+`, `-`, `@`, `\t`, `\r`) (`test/features/insights/shift_insights_test.dart`, `test/features/insights/shift_csv_exporter_test.dart`).
  - `AuthBloc`, `OrderBoardBloc` pagination/urgent-filter/urgency-sort/empty/error states, `OrderSearchBloc` `restartable()` debounce, and `OrderActionBloc` `droppable()` + `OrderStateMachine` invariants.
  - `OrderStreamBloc` bounded exponential backoff (`1s -> 2s -> 4s -> 8s -> max 16s`), recovery, and timer cleanup on `close()`.
  - Widget tests for all 4 UI states, unclipped 2-line AppBar at `393px`, `Urgent SLA` & `SLA Urgency First` chips, interactive prep checklist toggling, `Mark Ready` unchecked-item confirmation guard, `80mm Thermal Kitchen Slip` modal preview, `Shift Insights` rendering, disabled invalid dispatch buttons, mandatory rejection reason validation, and narrow `320px` + open keyboard `viewInsets` overflow safety.

---

## Project Structure

```text
lib/
├── app.dart
├── main.dart
├── core/
│   ├── config/app_config.dart
│   ├── di/injection.dart
│   ├── error/failures.dart
│   ├── network/
│   │   ├── auth_interceptor.dart
│   │   ├── dio_client.dart
│   │   ├── dio_error_mapper.dart
│   │   └── token_storage.dart
│   ├── result/result.dart
│   ├── router/app_router.dart
│   ├── theme/{app_theme.dart, theme_cubit.dart}
│   ├── time/app_clock.dart
│   └── widgets/{state_views.dart, status_badge.dart}
└── features/
    ├── auth/{data, domain, presentation}/
    ├── dispatch/{domain, presentation}/
    ├── insights/{domain, presentation}/
    ├── orders/{data, domain, presentation}/
    ├── realtime/{data, domain, presentation}/
    └── simulator/{data, domain, presentation}/
```

---

## Tradeoffs & Limitations

- **Offline Order Queue Cache:** Orders currently require an active session/network (or Demo adapter) rather than persisting a local SQLite cache; adding a `Drift` read cache would allow viewing recent kitchen tickets across full network blackouts.
- **Release Signing Keystore:** Release builds currently use Flutter's default debug-key signing placeholder in `android/app/build.gradle.kts` (`*.jks`, `*.keystore`, and `key.properties` remain gitignored) until a Play Store upload key is provisioned.
- **Push Notifications (FCM/APNs):** When the app is terminated, background order alerts would complement the foreground WebSocket stream via Firebase Cloud Messaging.
