import 'package:audio_service/audio_service.dart';

import '../config/app_config.dart';
import '../models/episode.dart';
import 'feed_repository.dart';

/// Lo que se ve en Android Auto: directo, últimos episodios y programas.
///
/// root
/// ├── En directo (se reproduce)
/// ├── Últimos episodios → episodios
/// └── Programas → programa → episodios
class CarLibrary {
  CarLibrary(this.config, this.feeds);

  final AppConfig config;
  final FeedRepository feeds;

  static const liveId = 'live';
  static const latestId = 'latest';
  static const programsId = 'programs';
  static const _programPrefix = 'program:';
  static const _episodePrefix = 'ep:';

  /// Episodios por programa que se muestran en el coche.
  static const maxEpisodes = 50;

  static String episodeMediaId(Episode e) => '$_episodePrefix${e.id}';

  /// Elementos dentro de [parentId], descargando el feed si hace falta.
  Future<List<MediaItem>> children(String parentId) async {
    switch (parentId) {
      case AudioService.browsableRootId:
        return [
          liveItem(),
          MediaItem(id: latestId, title: 'Últimos episodios', playable: false),
          MediaItem(id: programsId, title: 'Programas', playable: false),
        ];
      case AudioService.recentRootId:
        return const [];
      case latestId:
        await feeds.refreshAll();
        return [for (final e in latestEpisodes()) episodeItem(e)];
      case programsId:
        return [
          for (final p in config.allPrograms)
            MediaItem(
              id: '$_programPrefix${p.id}',
              title: p.title,
              playable: false,
              artUri: _uri(feeds.programImage(p.id)),
            ),
        ];
    }
    if (parentId.startsWith(_programPrefix)) {
      final id = parentId.substring(_programPrefix.length);
      if (config.programById(id) == null) return const [];
      await feeds.refresh(id);
      return [for (final e in programEpisodes(id)) episodeItem(e)];
    }
    return const [];
  }

  /// Los mismos que en Inicio.
  List<Episode> latestEpisodes() => feeds.latestEpisodes(limit: 12, perProgram: 1, maxAge: const Duration(days: 60));

  List<Episode> programEpisodes(String programId) {
    final eps = feeds.state(programId).items.where((e) => e.hasAudio).toList()
      ..sort((a, b) => (b.pubDate ?? DateTime(1970)).compareTo(a.pubDate ?? DateTime(1970)));
    return eps.take(maxEpisodes).toList();
  }

  /// Episodio que corresponde a un id de Android Auto.
  Episode? episodeFor(String mediaId) =>
      mediaId.startsWith(_episodePrefix) ? feeds.findEpisode(mediaId.substring(_episodePrefix.length)) : null;

  /// Búsqueda por voz («Pon EnRedAndo en EuskaDigital»): el nombre de un
  /// programa da su último episodio (o el que coincida con el número); un
  /// título de episodio, ese episodio; si no hay nada, `null` (el directo).
  Episode? search(String query) {
    final q = query.trim();
    if (q.isEmpty) return null;
    final n = _normalize(q);
    final program = _matchProgram(q);
    if (program != null) {
      final eps = programEpisodes(program.id);
      if (eps.isEmpty) return null;
      // «EnRedAndo 837» → ese episodio; solo el nombre → el último.
      return eps.firstWhere((e) => _normalize(e.title).contains(n), orElse: () => eps.first);
    }
    if (n.length < 4) return null;
    for (final p in config.allPrograms) {
      for (final e in programEpisodes(p.id)) {
        if (_normalize(e.title).contains(n)) return e;
      }
    }
    return null;
  }

  ProgramConfig? _matchProgram(String q) {
    final n = _normalize(q);
    for (final p in config.allPrograms) {
      for (final name in [p.title, ...p.aliases]) {
        final m = _normalize(name);
        if (m.length >= 4 && (n.contains(m) || (m.contains(n) && n.length >= 4))) return p;
      }
    }
    return null;
  }

  MediaItem liveItem() =>
      MediaItem(id: liveId, title: config.live.title, album: config.live.subtitle, artist: config.name);

  MediaItem episodeItem(Episode e) {
    final program = config.programById(e.feedId);
    return MediaItem(
      id: episodeMediaId(e),
      title: e.title,
      album: program?.title ?? config.name,
      artist: config.name,
      artUri: _uri(e.imageUrl ?? feeds.programImage(e.feedId)),
      duration: e.duration,
      playable: true,
    );
  }

  static Uri? _uri(String? s) => s == null ? null : Uri.tryParse(s);

  static String _normalize(String s) {
    const from = 'áàäâéèëêíìïîóòöôúùüûñç';
    const to = 'aaaaeeeeiiiioooouuuunc';
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = from.indexOf(ch);
      final c = i >= 0 ? to[i] : ch;
      if (RegExp(r'[a-z0-9]').hasMatch(c)) b.write(c);
    }
    return b.toString();
  }
}
