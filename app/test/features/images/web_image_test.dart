import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/core/network/api_client.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/features/images/data/image_repository.dart';
import 'package:ohmyenglish/features/images/presentation/web_image.dart';

/// Gerenciador que sempre falha ao baixar (simula URL 404).
class _FailingCacheManager implements BaseCacheManager, ImageCacheManager {
  @override
  Stream<FileResponse> getImageFile(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
    int? maxHeight,
    int? maxWidth,
  }) =>
      Stream.error(Exception('404'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}


Widget host(List<Override> overrides, {Widget? child}) => ProviderScope(
      retry: noAutoRetry,
      overrides: overrides,
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: child ??
                const WebImage(
                  query: 'airport boarding gate',
                  emoji: '🛫',
                  label: 'Portão de embarque',
                  size: 160,
                ),
          ),
        ),
      ),
    );

class _ThrowingApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const NetworkException();
}

void main() {
  testWidgets('sem resultados mostra emoji e label semântico', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host([
      imageSearchProvider.overrideWith((ref, q) async => <ImageHit>[]),
    ]));
    await tester.pumpAndSettle();
    expect(find.text('🛫'), findsOneWidget);
    expect(find.bySemanticsLabel('Portão de embarque'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('erro na busca mostra emoji e não quebra', (tester) async {
    await tester.pumpWidget(host([
      imageSearchProvider.overrideWith(
        (ref, q) => Future<List<ImageHit>>.error(const NetworkException()),
      ),
    ]));
    await tester.pumpAndSettle();
    expect(find.text('🛫'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('durante a busca mostra placeholder (sem emoji ainda)',
      (tester) async {
    await tester.pumpWidget(host([
      imageSearchProvider.overrideWith(
        (ref, q) => Future<List<ImageHit>>.delayed(
          const Duration(seconds: 1),
          () => <ImageHit>[],
        ),
      ),
    ]));
    await tester.pump();
    expect(find.byKey(const Key('web-image-placeholder')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('🛫'), findsOneWidget);
  });

  testWidgets('URL que falha ao carregar cai no emoji', (tester) async {
    await tester.pumpWidget(host([
      webImageCacheManagerProvider.overrideWithValue(_FailingCacheManager()),
      imageSearchProvider.overrideWith(
        (ref, q) async => [
          const ImageHit(
            url: 'http://localhost:1/x.jpg',
            thumbUrl: 'http://localhost:1/x.jpg',
            title: 'x',
            author: 'Fulano',
            license: 'CC BY',
          ),
        ],
      ),
    ]));
    await tester.pumpAndSettle();
    expect(find.text('🛫'), findsOneWidget);
  });

  test('ImageRepository.search nunca lança: erro vira lista vazia', () async {
    final repo = ImageRepository(_ThrowingApi());
    expect(await repo.search('coffee'), isEmpty);
  });

  test('ImageRepository ignora itens malformados e query vazia', () async {
    final repo = ImageRepository(_FakeApi({
      'images': [
        {'url': 'u', 'thumbUrl': 't', 'title': 'a', 'author': 'b', 'license': 'c'},
        {'url': 1},
        'lixo',
      ],
    }));
    final r = await repo.search('coffee');
    expect(r, hasLength(1));
    expect(r.single.thumbUrl, 't');
    expect(await repo.search('   '), isEmpty);
  });

  test('imageSearchProvider reaproveita o resultado da sessão', () async {
    final api = _FakeApi({'images': <Object>[]});
    final c = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(c.dispose);
    await c.read(imageSearchProvider('Coffee').future);
    await c.read(imageSearchProvider('Coffee').future);
    expect(api.calls, 1);
  });

}

class _FakeApi implements ApiClient {
  _FakeApi(this.body);
  final Map<String, dynamic> body;
  int calls = 0;

  @override
  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) async {
    calls++;
    return body;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
