// Scaffold a feature's stub files for the Clean Architecture + MVVM (Riverpod)
// skill. Run from your Flutter project root:
//
//   dart scripts/scaffold_feature.dart Article
//
// Generates domain model, repository (interface/impl/local), remote service,
// provider, view-model, and screen under lib/. Reads the package name from
// pubspec.yaml (falls back to "app"). Never overwrites existing files.
//
// After running: add a route + ARB strings, override the repo in main_local.dart,
// then run: dart run build_runner build --delete-conflicting-outputs

import 'dart:io';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('Usage: dart scripts/scaffold_feature.dart <EntityName>');
    stderr.writeln('Example: dart scripts/scaffold_feature.dart Article');
    exit(64);
  }

  final pascal = _toPascalCase(args.first);
  final snake = _toSnakeCase(pascal);
  final plural = '${snake}s';
  final pkg = _packageName();

  final files = <String, String>{
    'lib/domain/models/$snake/$snake.dart': _model(pascal, snake),
    'lib/data/repositories/$snake/${snake}_repository.dart': _repoInterface(
      pascal,
      snake,
      pkg,
    ),
    'lib/data/repositories/$snake/${snake}_repository_impl.dart': _repoImpl(
      pascal,
      snake,
      pkg,
    ),
    'lib/data/repositories/$snake/local_${snake}_repository.dart': _repoLocal(
      pascal,
      snake,
      pkg,
    ),
    'lib/data/services/remote/${snake}_remote_service.dart': _remoteService(
      pascal,
      snake,
      pkg,
    ),
    'lib/providers/${snake}_repository_provider.dart': _provider(
      pascal,
      snake,
      pkg,
    ),
    'lib/ui/views/$plural/view_models/${plural}_view_model.dart': _viewModel(
      pascal,
      snake,
      plural,
      pkg,
    ),
    'lib/ui/views/$plural/widgets/${plural}_screen.dart': _screen(
      pascal,
      plural,
      pkg,
    ),
  };

  var created = 0;
  var skipped = 0;
  files.forEach((path, content) {
    final file = File(path);
    if (file.existsSync()) {
      stdout.writeln('skip   $path (exists)');
      skipped++;
      return;
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
    stdout.writeln('create $path');
    created++;
  });

  stdout
    ..writeln('')
    ..writeln('Done: $created created, $skipped skipped.')
    ..writeln('Next:')
    ..writeln(
      '  1. Add AppRoutes.$plural + a GoRoute in lib/routing/app_router.dart',
    )
    ..writeln(
      '  2. Add strings to every lib/l10n/app_<locale>.arb, then: flutter gen-l10n',
    )
    ..writeln('  3. Override ${snake}RepositoryProvider in main_local.dart')
    ..writeln('  4. dart run build_runner build --delete-conflicting-outputs');
}

String _packageName() {
  final pubspec = File('pubspec.yaml');
  if (pubspec.existsSync()) {
    for (final line in pubspec.readAsLinesSync()) {
      final m = RegExp(r'^name:\s*([a-zA-Z0-9_]+)').firstMatch(line);
      if (m != null) return m.group(1)!;
    }
  }
  return 'app';
}

String _toPascalCase(String input) {
  final parts = input.split(RegExp(r'[_\s-]+')).where((p) => p.isNotEmpty);
  return parts.map((p) => p[0].toUpperCase() + p.substring(1)).join();
}

String _toSnakeCase(String pascal) => pascal
    .replaceAllMapped(RegExp(r'(?<=[a-z0-9])([A-Z])'), (m) => '_${m.group(1)}')
    .toLowerCase();

String _model(String P, String s) =>
    '''
import 'package:freezed_annotation/freezed_annotation.dart';

part '$s.freezed.dart';
part '$s.g.dart';

@freezed
sealed class $P with _\$$P {
  const factory $P({
    required String id,
    required String title,
    required DateTime createdAt,
  }) = _$P;

  factory $P.fromJson(Map<String, dynamic> json) => _\$${P}FromJson(json);
}
''';

String _repoInterface(String P, String s, String pkg) =>
    '''
import 'package:result_dart/result_dart.dart';
import 'package:$pkg/domain/models/$s/$s.dart';

abstract class ${P}Repository {
  Future<Result<List<$P>>> get${P}s();
  Future<Result<$P>> create$P($P $s);
}
''';

String _remoteService(String P, String s, String pkg) =>
    '''
import 'package:dio/dio.dart';
import 'package:result_dart/result_dart.dart';
import 'package:$pkg/data/errors/api_exception.dart';
import 'package:$pkg/data/services/remote/dio_client.dart';
import 'package:$pkg/domain/errors/app_exception.dart';

class ${P}RemoteService {
  ${P}RemoteService({required DioClient dioClient}) : _dio = dioClient.dio;
  final Dio _dio;

  Future<Result<List<Map<String, dynamic>>>> get${P}s() async {
    try {
      final response = await _dio.get<List<dynamic>>('/${s}s');
      return Success(response.data!.cast<Map<String, dynamic>>());
    } on DioException catch (e) {
      return Failure((e.error as ApiException?)?.toAppException() ??
          NetworkException(AppErrorCode.networkError));
    }
  }
}
''';

String _repoImpl(String P, String s, String pkg) =>
    '''
import 'package:result_dart/result_dart.dart';
import 'package:$pkg/data/services/remote/${s}_remote_service.dart';
import 'package:$pkg/domain/errors/app_exception.dart';
import 'package:$pkg/domain/models/$s/$s.dart';
import '${s}_repository.dart';

class ${P}RepositoryImpl implements ${P}Repository {
  ${P}RepositoryImpl({required ${P}RemoteService remoteService})
      : _remote = remoteService;
  final ${P}RemoteService _remote;

  @override
  Future<Result<List<$P>>> get${P}s() async {
    try {
      final list = (await _remote.get${P}s()).getOrThrow();
      return Success(list.map($P.fromJson).toList());
    } on AppException catch (e) {
      return Failure(e);
    } catch (e, st) {
      return Failure(
        ParseException(AppErrorCode.parseError, technicalDetails: '\$e\\n\$st'),
      );
    }
  }

  @override
  Future<Result<$P>> create$P($P $s) async {
    throw UnimplementedError();
  }
}
''';

String _repoLocal(String P, String s, String pkg) =>
    '''
import 'package:result_dart/result_dart.dart';
import 'package:$pkg/domain/models/$s/$s.dart';
import '${s}_repository.dart';

class Local${P}Repository implements ${P}Repository {
  @override
  Future<Result<List<$P>>> get${P}s() async => Success([
        $P(id: '1', title: 'Sample', createdAt: DateTime(2024)),
      ]);

  @override
  Future<Result<$P>> create$P($P $s) async => Success($s);
}
''';

String _provider(String P, String s, String pkg) =>
    '''
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:$pkg/data/repositories/$s/${s}_repository.dart';
import 'package:$pkg/data/repositories/$s/${s}_repository_impl.dart';
import 'package:$pkg/data/services/remote/${s}_remote_service.dart';
import 'package:$pkg/providers/dio_client_provider.dart';

part '${s}_repository_provider.g.dart';

@Riverpod(keepAlive: true)
${P}RemoteService ${s}RemoteService(Ref ref) =>
    ${P}RemoteService(dioClient: ref.watch(dioClientProvider));

@Riverpod(keepAlive: true)
${P}Repository ${s}Repository(Ref ref) =>
    ${P}RepositoryImpl(remoteService: ref.watch(${s}RemoteServiceProvider));
''';

String _viewModel(String P, String s, String plural, String pkg) =>
    '''
import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:$pkg/domain/models/$s/$s.dart';
import 'package:$pkg/providers/${s}_repository_provider.dart';
import 'package:$pkg/ui/core/command/command.dart';

part '${plural}_view_model.freezed.dart';
part '${plural}_view_model.g.dart';

@freezed
sealed class ${P}sState with _\$${P}sState {
  const factory ${P}sState({@Default([]) List<$P> ${plural}}) = _${P}sState;
}

@riverpod
class ${P}sViewModel extends _\$${P}sViewModel {
  late final Command load${P}sCommand;

  @override
  ${P}sState build() {
    load${P}sCommand = Command();
    unawaited(Future.microtask(_load));
    return const ${P}sState();
  }

  Future<void> _load() async {
    final repo = ref.read(${s}RepositoryProvider);
    await load${P}sCommand.execute(() async {
      final items = (await repo.get${P}s()).getOrThrow();
      if (ref.mounted) state = state.copyWith($plural: items);
    });
  }
}
''';

String _screen(String P, String plural, String pkg) =>
    '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:$pkg/l10n/app_localizations.dart';
import 'package:$pkg/ui/core/themes/theme.dart';
import 'package:$pkg/ui/extensions/app_exception_l10n.dart';
import '../view_models/${plural}_view_model.dart';

class ${P}sScreen extends ConsumerWidget {
  const ${P}sScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(${plural}ViewModelProvider);
    final vm = ref.read(${plural}ViewModelProvider.notifier);
    final l = AppLocalizations.of(context)!;
    final theme = AppTheme.of(context);

    return Scaffold(
      backgroundColor: theme.colors.surfaceBackground,
      body: ListenableBuilder(
        listenable: vm.load${P}sCommand,
        builder: (context, _) {
          if (vm.load${P}sCommand.isRunning) {
            return const Center(child: CircularProgressIndicator());
          }
          if (vm.load${P}sCommand.hasError) {
            return Center(
              child: Text(vm.load${P}sCommand.error!.localizedMessage(l)),
            );
          }
          return ListView(
            children: state.${plural}
                .map((e) => ListTile(title: Text(e.title)))
                .toList(),
          );
        },
      ),
    );
  }
}
''';
