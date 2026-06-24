# Architecture Reference

Deep detail for the Flutter Clean Architecture + MVVM (Riverpod) skill. Loaded on
demand. Replace `app` in imports with your `pubspec.yaml` package name, and
`Article` with your own entity.

## The stack

| Concern            | Package                                                  |
| ------------------ | -------------------------------------------------------- |
| State / DI         | `flutter_riverpod`, `riverpod_annotation`, `riverpod_generator` |
| Immutability       | `freezed`, `freezed_annotation`, `json_serializable`     |
| Result type        | `result_dart`                                            |
| Routing            | `go_router`                                              |
| HTTP               | `dio`                                                    |
| Local storage      | `shared_preferences`, `flutter_secure_storage`           |
| Testing            | `mocktail` (dev), `golden_toolkit` (dev)                 |

Versions are a project choice — pin them in `pubspec.yaml`. Keep `mocktail` and
`golden_toolkit` in `dev_dependencies`, never in runtime `dependencies`.

---

## Domain layer (`lib/domain/`)

### Entities (`domain/models/<entity>/`)

Every entity is an `@freezed sealed class` with `fromJson`/`toJson`, immutable via
`copyWith`, and **no Flutter imports**. Domain models double as serialization
targets — there is no separate DTO layer. Mapping happens via `fromJson` inside
repository implementations.

```dart
@freezed
sealed class Article with _$Article {
  const factory Article({
    required String id,
    required String title,
    required DateTime createdAt,
  }) = _Article;

  factory Article.fromJson(Map<String, dynamic> json) => _$ArticleFromJson(json);
}
```

If the API shape differs significantly from the model, add a private mapper method
in the repository impl or a dedicated response model under `data/` — do not leak
that concern into the domain.

### Repository contracts

Abstract classes live next to their implementations under
`data/repositories/<entity>/<entity>_repository.dart`. All methods return
`Future<Result<T>>`.

```dart
abstract class ArticleRepository {
  Future<Result<List<Article>>> getArticles();
  Future<Result<Article>> createArticle(Article article);
}
```

### Domain services

Pure-Dart classes in `domain/services/` that hold derived logic with no Flutter
dependency — e.g. an `AuthorizationService` that resolves a permission set and
exposes `hasPermission`, `hasAnyPermission`, `hasAllPermissions`.

### Error hierarchy (domain-owned)

```
AppException (abstract, carries an AppErrorCode)
├── NetworkException   (HTTP failures)
├── AuthException      (auth/session failures)
├── ParseException     (JSON parse failures)
└── StorageException   (local storage failures)
```

- `AppErrorCode` (enum): typed codes with **no** user-facing strings
  (`networkError`, `unauthorized`, `parseError`, …).
- `ServerErrorCode` (enum): API-level codes agreed with the backend.

The domain owns codes, not messages. This lets the UI localize without the domain
knowing about Flutter or l10n. Use `const` constructors for all exceptions.

---

## Data layer (`lib/data/`)

### Repository implementations

Each feature folder holds three files:

```
data/repositories/article/
├── article_repository.dart        # abstract interface (the domain contract)
├── article_repository_impl.dart   # remote implementation (real HTTP)
└── local_article_repository.dart  # local/stub implementation
```

Convention: interface `XxxRepository`, remote `XxxRepositoryImpl`, local
`LocalXxxRepository`. Pick this one naming scheme and apply it everywhere.

The impl maps JSON to entities inline via `fromJson` — no separate mapper classes:

```dart
class ArticleRepositoryImpl implements ArticleRepository {
  ArticleRepositoryImpl({required ArticleRemoteService remoteService})
      : _remote = remoteService;
  final ArticleRemoteService _remote;

  @override
  Future<Result<List<Article>>> getArticles() async {
    try {
      final list = (await _remote.getArticles()).getOrThrow();
      return Success(list.map(Article.fromJson).toList());
    } on AppException catch (e) {
      return Failure(e);
    } catch (e, s) {
      return Failure(ParseException(AppErrorCode.parseError, technicalDetails: '$e\n$s'));
    }
  }
}
```

### Remote services (`data/services/remote/`)

One file per API area. Services take a `DioClient` via constructor injection and
return **raw JSON** (`Result<Map<String,dynamic>>` or
`Result<List<Map<String,dynamic>>>`) — never domain models. The repository calls
`fromJson`.

```dart
class ArticleRemoteService {
  ArticleRemoteService({required DioClient dioClient}) : _dio = dioClient.dio;
  final Dio _dio;

  Future<Result<List<Map<String, dynamic>>>> getArticles() async {
    try {
      final response = await _dio.get<List<dynamic>>('/articles');
      return Success(response.data!.cast<Map<String, dynamic>>());
    } on DioException catch (e) {
      return Failure((e.error as ApiException?)?.toAppException()
          ?? NetworkException(AppErrorCode.networkError));
    }
  }
}
```

### DioClient (`data/services/remote/dio_client.dart`)

Wraps Dio with base options and an `_AuthInterceptor` that:
- Injects `Authorization: Bearer <token>` per request.
- On `401`: silently refreshes via `POST /auth/refresh` using a plain (no-interceptor) Dio instance, then retries.
- On refresh failure: clears tokens → the router auto-redirects to login.
- Converts `DioException` to `ApiException` (transport-level, never domain-level).

Services and repositories never handle the token lifecycle — the interceptor owns it.

### Local services (`data/services/local/`)

- `local_service.dart` — wrapper over `SharedPreferences` (`saveString`, `getJson`, …), all returning `Result<T>`, initialized with `await service.init()`.
- `auth_local_service.dart` — `FlutterSecureStorage` wrapper for `saveToken`/`readToken`/`clearToken` (+ refresh token), all returning `Result<T>`.

### Transport error (`data/errors/api_exception.dart`)

Captures raw HTTP facts (`statusCode`, `serverCode`, `serverMessage`) and exposes
`toAppException()` mapping HTTP status → domain exception. Services may override
the mapping for context (e.g. a `401` at login → invalid credentials, not session
expiry). `ApiException` never escapes the data layer.

---

## UI layer (`lib/ui/`)

### Feature structure

```
ui/views/<feature>/
├── view_models/
│   └── <feature>_view_model.dart   # @riverpod notifier (+ generated files)
└── widgets/
    └── <feature>_screen.dart       # root ConsumerWidget (+ child widgets, flat)
```

### MVVM roles

| Role      | Implementation                                              |
| --------- | ---------------------------------------------------------- |
| Model     | `@freezed` domain entities                                 |
| ViewModel | `@riverpod class XxxViewModel extends _$XxxViewModel`       |
| View      | `ConsumerWidget` / `ConsumerStatefulWidget`                |

### ViewModel pattern

```dart
@freezed
sealed class ArticlesState with _$ArticlesState {
  const factory ArticlesState({@Default([]) List<Article> articles}) = _ArticlesState;
}

@riverpod
class ArticlesViewModel extends _$ArticlesViewModel {
  late final Command loadArticlesCommand;

  @override
  ArticlesState build() {
    loadArticlesCommand = Command();
    unawaited(Future.microtask(_load)); // auto-load on creation
    return const ArticlesState();
  }

  Future<void> _load() async {
    final repo = ref.read(articleRepositoryProvider);
    await loadArticlesCommand.execute(() async {
      final articles = (await repo.getArticles()).getOrThrow();
      if (ref.mounted) state = state.copyWith(articles: articles);
    });
  }
}
```

### Command pattern (`ui/core/command/command.dart`)

`Command` and `Command1<T>` extend `ValueNotifier<CommandState>`. State transitions
live on the command, keeping the feature's `XxxState` free of transient flags.

```dart
@freezed
sealed class CommandState with _$CommandState {
  const factory CommandState.idle() = _Idle;
  const factory CommandState.running() = _Running;
  const factory CommandState.success() = _Success;
  const factory CommandState.error(Exception error) = _Error;
}
```

The View listens independently of the main state:

```dart
ListenableBuilder(
  listenable: vm.loadArticlesCommand,
  builder: (context, _) {
    final cmd = vm.loadArticlesCommand;
    if (cmd.isRunning) return const AppProgressIndicator();
    if (cmd.hasError) return Text(cmd.error!.localizedMessage(l));
    return ArticlesList(articles: state.articles);
  },
)
```

### Navigation from the ViewModel

View-models never navigate. After a successful login the view-model calls
`ref.read(authProvider.notifier).setAuthenticated(user)`, and the GoRouter redirect
transitions automatically. For explicit nav inside a view, use
`context.go(AppRoutes.xxx)`.

### Design system (`ui/core/ui/`)

- **Atoms** — primitives: `AppText` (`AppText.heading1`, `AppText.bodyM`), `AppIcon`, `AppCheckbox`, `AppRadioButton`, `AppSwitch`, `AppChip`, `AppProgressIndicator`, buttons.
- **Molecules** — composed: `AppTextField`, `LabeledTextField`, `SearchField`, `AppDropdown`.
- **Organisms** — complex compositions with no business logic: `AppTable`, `AppModal`, `ConfirmDialog`, `AppNavigationDrawer`.

---

## Dependency injection (`lib/providers/`)

Riverpod is the DI container, one file per dependency. Infrastructure and repo
providers use `@Riverpod(keepAlive: true)`; feature view-models use `@riverpod`.

```dart
@Riverpod(keepAlive: true)
ArticleRemoteService articleRemoteService(Ref ref) =>
    ArticleRemoteService(dioClient: ref.watch(dioClientProvider));

@Riverpod(keepAlive: true)
ArticleRepository articleRepository(Ref ref) =>
    ArticleRepositoryImpl(remoteService: ref.watch(articleRemoteServiceProvider));
```

Async-initialized singletons return `Future<T>` and are consumed with
`ref.watch(xxxProvider.future)`.

### Environment overrides

Entry points differ only in `ProviderScope.overrides` and the `API_BASE_URL`
dart-define — no conditional logic in business code.

```dart
// main_local.dart — stub everything, no network
ProviderScope(
  overrides: [
    articleRepositoryProvider.overrideWith((ref) => LocalArticleRepository()),
    // ... one override per repository
  ],
  child: const App(),
)
```

`main_staging.dart` / `main.dart` use `ProviderScope` without overrides and pick up
the real implementations.

---

## Routing (`lib/routing/app_router.dart`)

Route constants in `abstract final class AppRoutes`:

```dart
abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/';
  static const home = '/home';
  static const articles = '/articles';
}
```

Auth guard is a pure, unit-testable function:

```dart
String? handleAuthRedirect({required AuthState authState, required String location}) {
  // unknown        → /splash (session restore in progress)
  // unauth + private → /      (login)
  // authed + public  → /home
}
```

Bridge Riverpod to GoRouter with a `ValueNotifier`, since GoRouter needs a plain
`Listenable` for `refreshListenable`:

```dart
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final authNotifier = ValueNotifier<AuthState>(AuthState.initial());
  ref
    ..onDispose(authNotifier.dispose)
    ..listen(authProvider, (_, next) => authNotifier.value = next);

  return GoRouter(
    refreshListenable: authNotifier,
    redirect: (context, state) =>
        handleAuthRedirect(authState: authNotifier.value, location: state.matchedLocation),
    routes: [/* ... */],
  );
}
```

Pass complex route arguments as typed wrapper models via `extra`.

---

## Theme (`lib/ui/core/themes/`)

A **fully custom design system**, not Flutter `ThemeData`. Material `ThemeData`
serves only as a thin adapter for built-in widgets; `AppTheme` (an
`InheritedWidget`) is the source of truth.

```dart
final theme = AppTheme.of(context);
theme.colors;     // AppColorsData
theme.typography; // AppTypographyData
theme.borders;    // AppBordersData
```

**Color tokens** are semantic, never raw (`surfaceBackground`, `borderFocus`,
`actionPrimary`, `actionDestructive`, `textPrimary`, `textInverse`, `stateSuccess`,
`stateError`, …) with `light()` and `dark()` factories.

**Typography tokens** (one font family): `heading1…heading4`, `bodyXL…bodyXS`.

**Border-radius tokens**: `borderRadiusXxs` (2) → `borderRadiusXxxl` (32).

`BaseApp` resolves the color mode from `MediaQuery` (high-contrast → contrast,
platform brightness → dark/light), with overrides accepted for tests and goldens.

---

## Localization (`lib/l10n/`)

Flutter's built-in `flutter gen-l10n` (`l10n.yaml`):

```yaml
arb-dir: lib/l10n
template-arb-file: app_en.arb
output-localization-file: app_localizations.dart
```

Access strings via `AppLocalizations.of(context)!.key`. Domain errors are localized
through one bridge extension — never `exception.message`:

```dart
extension AppExceptionL10n on AppException {
  String localizedMessage(AppLocalizations l) => switch (code) {
        AppErrorCode.networkError => l.errorNetwork,
        AppErrorCode.unauthorized => l.errorUnauthorized,
        _ => l.errorUnknown,
      };
}
```

Adding a string: add the key to every `app_<locale>.arb`, run `flutter gen-l10n`,
then use the generated getter.

---

## Bootstrap flow

```
main()
  WidgetsFlutterBinding.ensureInitialized()
  runApp(ProviderScope(child: App()))

App (ConsumerWidget)
  router = ref.watch(appRouterProvider)
  return BaseApp(routerConfig: router)   // resolves theme, wraps MaterialApp.router + l10n

authProvider (AuthNotifier.build())
  restoreSessionCommand = Command()
  unawaited(Future.microtask(restoreSession))   // non-blocking
  return AuthState.initial()                     // status = unknown → /splash

restoreSession()
  token in SecureStorage? → load user → authenticated → router → /home
  else                    → unauthenticated → router → /login
```

`AppConfig` reads `API_BASE_URL` via `String.fromEnvironment` — environment is baked
in at compile time through `--dart-define`, no runtime JSON config.

---

## Error handling — three layers

```
Transport     ApiException        raw HTTP facts; never shown to users
Domain        AppException        typed via AppErrorCode; produced by repos
Presentation  CommandState.error  + AppExceptionL10n for the localized message
```

ViewModels surface failures by throwing inside a `Command.execute` block (the
command catches and wraps it) or via `result.fold`. The View renders
`cmd.error?.localizedMessage(AppLocalizations.of(context)!)`.

---

## Data flow

**Read:** Widget watches the view-model → `Command.execute` → `repo.getData()` →
remote service → HTTP → raw JSON → `Entity.fromJson` in the repo →
`state = copyWith(...)` → widget rebuilds.

**Write:** button tap → `ref.read(vm.notifier).doAction(input)` →
`command.execute(input, ...)` → `repo.save(input)` → state update → the View's
`ListenableBuilder` shows running/success/error.
