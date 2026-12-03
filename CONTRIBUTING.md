# Contributing

Thank you for contributing to **OrderPulse**.

## Development Setup

```bash
# Prerequisites: Flutter 3.41+, Dart 3.11+, Android SDK (optional for APK builds)
git clone https://github.com/bachiep/orderpulse-flutter.git
cd orderpulse-flutter
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --timeout 30s
```

## Workflow

1. **Open an Issue** describing the bug or enhancement.
2. **Create a branch** from `main`: `feat/issue-<n>-<slug>` or `fix/issue-<n>-<slug>`.
3. **Add unit, BLoC, or widget tests** for state-machine, SLA, or network interceptor changes.
4. **Follow Conventional Commits**: `feat(kds): add multi-station dispatch (#7)`.
5. **Verify locally** before pushing: `flutter analyze --no-pub && flutter test --no-pub --concurrency=1 --timeout 30s`.
6. **Open a Pull Request** referencing the issue: `Closes #<n>`.

## Code Standards

- Flutter 3.41+ and Dart 3 null safety (`sealed class Result<T>` / `Failure`).
- Shared feature and domain state uses `Bloc`/`Cubit` with `bloc_concurrency` (`restartable()` for search, `droppable()` for order actions); transient local form controls use `StatefulWidget`.
- Use `get_it` environment scopes (`Demo` vs `Live`) — keep UI widgets and BLoCs free of `if (isDemo)` transport branches.
- Cancel all `Timer` and `StreamSubscription` instances cleanly inside `close()`.

## Web Demo

The interactive Flutter Web demo deploys automatically to GitHub Pages on pushes to `main` via `.github/workflows/pages.yml`.
