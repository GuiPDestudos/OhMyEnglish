import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../lesson/domain/lesson.dart' show LessonKind;
import '../data/tracks_repository.dart';
import '../domain/track.dart';

const lockedLessonMessage = 'Conclua a lição anterior com pelo menos 1 estrela';

class TrackScreen extends ConsumerWidget {
  const TrackScreen({super.key, required this.trackId});

  final String trackId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(trackDetailProvider(trackId));
    final track = detail.value?.track;
    return Scaffold(
      appBar: AppBar(
        title: Text(track == null ? 'Trilha' : '${track.emoji}  ${track.title}'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(trackDetailProvider(trackId));
            await ref
                .read(trackDetailProvider(trackId).future)
                .then((_) {}, onError: (_) {});
          },
          child: AsyncView<TrackDetail>(
            value: detail,
            onRetry: () => ref.invalidate(trackDetailProvider(trackId)),
            isEmpty: (d) => d.lessons.isEmpty,
            emptyText: 'Esta trilha ainda não tem aulas.',
            data: (d) => _UnitList(key: ValueKey(d.track.id), detail: d),
          ),
        ),
      ),
    );
  }
}

typedef _Unit = ({int number, String title, int done, int total});

/// Lista preguiçosa das aulas, com um cabeçalho por unidade. Abre perto da
/// próxima aula.
class _UnitList extends StatefulWidget {
  const _UnitList({super.key, required this.detail});

  final TrackDetail detail;

  @override
  State<_UnitList> createState() => _UnitListState();
}

class _UnitListState extends State<_UnitList> {
  /// Itens: descrição (`String`), cabeçalho ([_Unit]) ou aula ([LessonCard]).
  List<Object> _items = const [];
  ScrollController? _controller;
  final _nextKey = GlobalKey();
  int _nextIndex = 0;
  int _maxBuilt = 0;

  List<Object> _buildItems() {
    final d = widget.detail;
    final lessons = [...d.lessons]..sort((a, b) => a.order.compareTo(b.order));
    final items = <Object>[d.track.description];
    for (final number in {for (final l in lessons) l.unit}) {
      final inUnit = lessons.where((l) => l.unit == number).toList();
      final title = d.units.where((u) => u.number == number).firstOrNull?.title;
      items.add((
        number: number,
        title: title ?? '',
        done: inUnit.where((l) => l.completed).length,
        total: inUnit.length,
      ));
      items.addAll(inUnit);
    }
    return items;
  }

  @override
  void initState() {
    super.initState();
    _items = _buildItems();
    final next = nextLesson(widget.detail.lessons);
    _nextIndex = _items.indexWhere(
      (i) => i is LessonCard && i.id == next?.id,
    );
    // As primeiras aulas já aparecem sem rolar.
    if (_nextIndex < 4) return;
    // Estimativa inicial; [_settle] acerta a posição exata.
    _controller = ScrollController(initialScrollOffset: _nextIndex * 84);
    WidgetsBinding.instance.addPostFrameCallback((_) => _settle(20));
  }

  void _settle(int tries) {
    if (!mounted) return;
    final target = _nextKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target, alignment: 0.3);
      return;
    }
    final controller = _controller;
    if (tries == 0 || controller == null || !controller.hasClients) return;
    // Ainda não foi construída: avança uma tela na direção dela.
    final p = controller.position;
    final step = _nextIndex > _maxBuilt
        ? p.viewportDimension
        : -p.viewportDimension;
    _maxBuilt = 0;
    controller.jumpTo(
      (p.pixels + step).clamp(p.minScrollExtent, p.maxScrollExtent),
    );
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _settle(tries - 1))
      ..scheduleFrame();
  }

  @override
  void didUpdateWidget(_UnitList old) {
    super.didUpdateWidget(old);
    _items = _buildItems();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: _controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(Gaps.m),
      itemCount: _items.length,
      itemBuilder: (context, i) {
        if (i > _maxBuilt) _maxBuilt = i;
        return Padding(
          padding: const EdgeInsets.only(bottom: Gaps.s),
          child: switch (_items[i]) {
            final LessonCard lesson => _LessonTile(
                key: i == _nextIndex ? _nextKey : null,
                lesson: lesson,
                color: widget.detail.track.color,
              ),
            final _Unit unit => _UnitHeader(unit: unit),
            final other => Text('$other'),
          },
        );
      },
    );
  }
}

class _UnitHeader extends StatelessWidget {
  const _UnitHeader({required this.unit});
  final _Unit unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = unit.title.isEmpty
        ? 'Unidade ${unit.number}'
        : 'Unidade ${unit.number} · ${unit.title}';
    return Semantics(
      container: true,
      header: true,
      label: '$name: ${unit.done} de ${unit.total} concluídas',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: Gaps.s),
        child: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: Gaps.s),
            Text(
              '${unit.done}/${unit.total}',
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _LessonTile extends StatelessWidget {
  const _LessonTile({super.key, required this.lesson, required this.color});

  final LessonCard lesson;
  final Color color;

  void _open(BuildContext context) {
    if (lesson.locked) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(lockedLessonMessage)));
      return;
    }
    context.push(Routes.lesson(lesson.id));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = lesson.locked
        ? 'bloqueada'
        : lesson.bestStars == 0
            ? 'não concluída'
            : '${lesson.bestStars} de 3 estrelas';
    final isTalk = lesson.kind == LessonKind.conversation;
    return Semantics(
      button: true,
      enabled: !lesson.locked,
      label: 'Lição ${lesson.order}: ${lesson.title}, '
          '${isTalk ? 'conversação, ' : ''}nível ${lesson.level}, $status',
      excludeSemantics: true,
      onTap: () => _open(context),
      child: Card(
        child: InkWell(
          onTap: () => _open(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Opacity(
              opacity: lesson.locked ? 0.6 : 1,
              child: Padding(
                padding: const EdgeInsets.all(Gaps.m),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.2),
                      foregroundColor: color,
                      child: Text(
                        '${lesson.order}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: Gaps.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lesson.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (isTalk)
                            Text.rich(
                              TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Icon(
                                      Icons.forum_rounded,
                                      size: 16,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  const TextSpan(text: ' Conversação'),
                                ],
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          Text(
                            'Nível ${lesson.level}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (lesson.locked)
                      const Icon(Icons.lock_rounded)
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var s = 1; s <= 3; s++)
                            Icon(
                              s <= lesson.bestStars
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              color: s <= lesson.bestStars
                                  ? const Color(0xFFFFB400)
                                  : theme.colorScheme.outline,
                              size: 24,
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
