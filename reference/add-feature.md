# Adding a Feature — Full Walkthrough

End-to-end steps to add a feature, using `Article` as the example entity. Replace
`Article`/`article`/`articles` with your own names, and `app` with your package
name. Run `dart scripts/scaffold_feature.dart Article` to generate steps 1–9 as
stubs, then fill them in.

---

### 1 — Domain entity

`lib/domain/models/article/article.dart`

```dart
import 'package:freezed_annotation/freezed_annotation.dart';

part 'article.freezed.dart';
part 'article.g.dart';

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

Then: `dart run build_runner build --delete-conflicting-outputs`

### 2 — Repository contract

`lib/data/repositories/article/article_repository.dart`

```dart
import 'package:result_dart/result_dart.dart';
import 'package:app/domain/models/article/article.dart';

abstract class ArticleRepository {
  Future<Result<List<Article>>> getArticles();
  Future<Result<Article>> createArticle(Article article);
}
```

### 3 — Remote service

`lib/data/services/remote/article_remote_service.dart`

```dart
import 'package:dio/dio.dart';
import 'package:result_dart/result_dart.dart';
import 'package:app/data/errors/api_exception.dart';
import 'package:app/data/services/remote/dio_client.dart';
import 'package:app/domain/errors/app_exception.dart';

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

Services return raw JSON only — never domain models.

### 4 — Repository implementation

`lib/data/repositories/article/article_repository_impl.dart`

```dart
import 'package:result_dart/result_dart.dart';
import 'package:app/data/services/remote/article_remote_service.dart';
import 'package:app/domain/errors/app_exception.dart';
import 'package:app/domain/models/article/article.dart';
import 'article_repository.dart';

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

  @override
  Future<Result<Article>> createArticle(Article article) async {
    // POST and map response via Article.fromJson — same try/catch shape.
    throw UnimplementedError();
  }
}
```

No separate mapper file: `Article.fromJson` does the mapping. Wrap every error as an
`AppException` subclass; never let `ApiException` escape.

### 5 — Local stub (for development)

`lib/data/repositories/article/local_article_repository.dart`

```dart
import 'package:result_dart/result_dart.dart';
import 'package:app/domain/models/article/article.dart';
import 'article_repository.dart';

class LocalArticleRepository implements ArticleRepository {
  @override
  Future<Result<List<Article>>> getArticles() async => Success([
        Article(id: '1', title: 'Sample', createdAt: DateTime(2024)),
      ]);

  @override
  Future<Result<Article>> createArticle(Article article) async => Success(article);
}
```

### 6 — Providers

`lib/providers/article_repository_provider.dart`

```dart
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:app/data/repositories/article/article_repository.dart';
import 'package:app/data/repositories/article/article_repository_impl.dart';
import 'package:app/data/services/remote/article_remote_service.dart';
import 'package:app/providers/dio_client_provider.dart';

part 'article_repository_provider.g.dart';

@Riverpod(keepAlive: true)
ArticleRemoteService articleRemoteService(Ref ref) =>
    ArticleRemoteService(dioClient: ref.watch(dioClientProvider));

@Riverpod(keepAlive: true)
ArticleRepository articleRepository(Ref ref) =>
    ArticleRepositoryImpl(remoteService: ref.watch(articleRemoteServiceProvider));
```

### 7 — ViewModel

`lib/ui/views/articles/view_models/articles_view_model.dart`

```dart
import 'dart:async';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:app/domain/models/article/article.dart';
import 'package:app/providers/article_repository_provider.dart';
import 'package:app/ui/core/command/command.dart';

part 'articles_view_model.freezed.dart';
part 'articles_view_model.g.dart';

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
    unawaited(Future.microtask(_load));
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

### 8 — Screen

`lib/ui/views/articles/widgets/articles_screen.dart`

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:app/ui/core/themes/theme.dart';
import 'package:app/ui/extensions/app_exception_l10n.dart';
import '../view_models/articles_view_model.dart';

class ArticlesScreen extends ConsumerWidget {
  const ArticlesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(articlesViewModelProvider);
    final vm = ref.read(articlesViewModelProvider.notifier);
    final l = AppLocalizations.of(context)!;
    final theme = AppTheme.of(context);

    return Scaffold(
      backgroundColor: theme.colors.surfaceBackground,
      body: ListenableBuilder(
        listenable: vm.loadArticlesCommand,
        builder: (context, _) {
          if (vm.loadArticlesCommand.isRunning) {
            return const Center(child: AppProgressIndicator());
          }
          if (vm.loadArticlesCommand.hasError) {
            return Center(child: Text(vm.loadArticlesCommand.error!.localizedMessage(l)));
          }
          return ListView(
            children: state.articles.map((a) => ListTile(title: Text(a.title))).toList(),
          );
        },
      ),
    );
  }
}
```

### 9 — Route

In `lib/routing/app_router.dart`:

```dart
// in AppRoutes
static const articles = '/articles';

// in GoRouter.routes
GoRoute(
  path: AppRoutes.articles,
  name: 'articles',
  builder: (context, state) => const ArticlesScreen(),
),
```

Decide whether the route is public or authenticated-only and update the redirect
guard accordingly.

### 10 — Translations

Add to every `lib/l10n/app_<locale>.arb`, e.g. `app_en.arb`:

```json
"articles": "Articles",
"noArticlesFound": "No articles found"
```

Then run `flutter gen-l10n`.

### 11 — Local override

In `main_local.dart`:

```dart
articleRepositoryProvider.overrideWith((ref) => LocalArticleRepository()),
```

### 12 — Test

`test/widget/organisms/articles_screen_test.dart`

```dart
class MockArticlesViewModel extends ArticlesViewModel with Mock {
  @override
  ArticlesState build() => const ArticlesState(articles: []);
  @override
  final loadArticlesCommand = Command();
}

testWidgets('renders empty state', (tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [articlesViewModelProvider.overrideWith(MockArticlesViewModel.new)],
      child: AppTheme(
        data: AppThemeData.light(),
        child: MaterialApp.router(/* minimal router + l10n delegates */),
      ),
    ),
  );
  // assertions...
});
```

Prefer `pumpApp()` from `test/helpers/test_helpers.dart` for cases that just need
theme + l10n.

---

### Final code-gen reminder

After touching any `@freezed`, `@riverpod`, or `@JsonSerializable` class:

```bash
dart run build_runner build --delete-conflicting-outputs
```

Never hand-edit generated `*.freezed.dart` / `*.g.dart` files.
