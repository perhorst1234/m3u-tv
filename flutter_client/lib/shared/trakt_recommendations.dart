import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3u_tv/providers/app_providers.dart';
import 'package:m3u_tv/services/catalog_db/catalog_codec.dart';
import 'package:m3u_tv/services/domain_models.dart';
import 'package:m3u_tv/services/trakt_service.dart';
import 'package:m3u_tv/shared/media_browsing_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A bounded preview from this account's recommendations and visible library.
class TraktRecommendations extends ConsumerStatefulWidget {
  const TraktRecommendations({
    super.key,
    required this.movies,
    required this.onSelect,
    this.categoryId,
    this.dutchOnly = false,
  });

  final bool movies;
  final bool dutchOnly;
  final String? categoryId;
  final ValueChanged<Object> onSelect;

  @override
  ConsumerState<TraktRecommendations> createState() =>
      _TraktRecommendationsState();
}

class _TraktRecommendationsState extends ConsumerState<TraktRecommendations> {
  late final TraktService _trakt;
  late Future<List<Object>> _items;

  @override
  void initState() {
    super.initState();
    _trakt = ref.read(appStateControllerProvider).appState.traktService;
    _trakt.addListener(_reload);
    _items = _load();
  }

  @override
  void didUpdateWidget(TraktRecommendations oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categoryId != widget.categoryId ||
        oldWidget.dutchOnly != widget.dutchOnly) {
      _items = _load();
    }
  }

  void _reload() {
    if (mounted) setState(() => _items = _load());
  }

  Future<List<Object>> _load() async {
    final state = ref.read(appStateControllerProvider).appState;
    final owner = state.shownPlaylistKey;
    final tmdb = _trakt.isConnected ? await _trakt.recommendations() : null;
    if (!mounted || owner != state.shownPlaylistKey) return [];
    final result = await state.xtreamService.getTraktRecommendations(
      tmdbIds: tmdb,
    );
    if (!mounted || owner != state.shownPlaylistKey) return [];
    final raw =
        result[widget.movies
            ? 'movies'
            : widget.dutchOnly
            ? 'dutch_shows'
            : 'shows'];
    final ids = raw is List
        ? raw.whereType<num>().map((id) => id.toInt()).toList()
        : <int>[];
    final repo = state.catalogRepository;
    final rows = widget.movies
        ? await repo.activeItemsByIds<VodItem>(
            kind: kCatalogKindVod,
            ids: ids.toSet(),
          )
        : await repo.activeItemsByIds<Series>(
            kind: kCatalogKindSeries,
            ids: ids.toSet(),
          );
    if (!mounted || owner != state.shownPlaylistKey) return [];
    final byId = <int, Object>{
      for (final row in rows) row is VodItem ? row.id : (row as Series).id: row,
    };
    return [
      for (final id in ids) ?byId[id],
    ];
  }

  @override
  void dispose() {
    _trakt.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Object>>(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return TextButton(
          onPressed: _reload,
          child: const Text('Aanbevelingen opnieuw laden'),
        );
      }
      final items = (snapshot.data ?? const <Object>[]).where((item) {
        if (widget.categoryId == null || widget.categoryId!.isEmpty) {
          return true;
        }
        return item is VodItem
            ? item.categoryId == widget.categoryId ||
                  item.categoryIds.contains(widget.categoryId)
            : (item as Series).categoryId == widget.categoryId ||
                  item.categoryIds.contains(widget.categoryId);
      }).toList();
      if (items.isEmpty) return const SizedBox.shrink();
      return SizedBox(
        height: 255,
        child: MediaPreviewSection.builder(
          title: widget.dutchOnly
              ? 'Trakt-aanbevelingen · Nederlandse shows'
              : 'Trakt-aanbevelingen',
          titleIcon: Icons.recommend_outlined,
          emptyLabel: '',
          baseCardWidth: 105,
          baseCardHeight: 205,
          itemCount: items.take(20).length,
          autofocusFirst: false,
          itemBuilder: (context, index, cardSize, {required autofocus}) {
            final item = items[index];
            return MediaPreviewCard(
              cardWidth: cardSize.width,
              posterStyle: true,
              autofocus: autofocus,
              item: MediaPreviewItem(
                title: item is VodItem ? item.name : (item as Series).name,
                imageUrl: item is VodItem
                    ? item.logoUrl
                    : (item as Series).coverUrl,
                fallbackIcon: widget.movies ? Icons.movie_outlined : Icons.tv,
                onTap: () => widget.onSelect(item),
              ),
            );
          },
        ),
      );
    },
  );
}
