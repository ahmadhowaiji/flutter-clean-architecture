# Pre-Submit Review Checklist

Verify before submitting any code that follows this architecture.

## Domain layer
- [ ] New entity is an `@freezed sealed class` with `fromJson`/`toJson`.
- [ ] Entity has zero Flutter imports.
- [ ] Repository contract is an abstract class returning `Future<Result<T>>`.
- [ ] New `AppErrorCode` added if a new error type is needed.
- [ ] New `ServerErrorCode` added if agreed with backend.

## Data layer
- [ ] Remote service returns `Result<Map<String,dynamic>>` / `Result<List<...>>` — not domain models.
- [ ] Repository impl maps via `Entity.fromJson` (no separate mapper).
- [ ] Repository impl wraps every error into an `AppException` subclass.
- [ ] A local/stub repository exists for local development.
- [ ] `ApiException` never propagates beyond the data layer.

## Providers
- [ ] New repository/service providers added under `lib/providers/`.
- [ ] Singleton providers use `@Riverpod(keepAlive: true)`.
- [ ] `main_local.dart` overrides the new repository with its local stub.

## UI layer
- [ ] ViewModel state is an `@freezed sealed class`.
- [ ] Async actions use `Command` / `Command1<T>` — no raw `isLoading` booleans.
- [ ] ViewModel imports no `data/` implementations.
- [ ] Widgets read theme via `AppTheme.of(context)` only.
- [ ] Widgets read strings via `AppLocalizations.of(context)!`.
- [ ] No hardcoded colors, sizes, or strings in widgets.

## Routing
- [ ] New path added to `AppRoutes`.
- [ ] New `GoRoute` registered.
- [ ] Public vs. authenticated-only access decided in the redirect guard.

## Localization
- [ ] Strings added to every `app_<locale>.arb`.
- [ ] `flutter gen-l10n` run after ARB changes.
- [ ] Errors shown via `AppExceptionL10n` — never `exception.message`.

## Testing
- [ ] Widget test in the correct subfolder (atoms / molecules / organisms).
- [ ] ViewModel mocked via `MockXxxViewModel extends XxxViewModel with Mock`.
- [ ] Provider overridden in `ProviderScope(overrides: [...])`.
- [ ] `pumpApp()` or `MaterialApp.router` used (not a bare `MaterialApp`).

## Code generation
- [ ] `dart run build_runner build --delete-conflicting-outputs` run.
- [ ] No manual edits to `*.freezed.dart` / `*.g.dart`.
