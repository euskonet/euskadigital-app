import 'package:euskadigital/config/app_config.dart';
import 'package:euskadigital/models/episode.dart';
import 'package:euskadigital/services/feed_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Episode ep(String feed, String id, int day) =>
    Episode(id: id, feedId: feed, title: id, pubDate: DateTime.utc(2026, 11, day), audioUrl: 'https://x/$id.mp3');

void main() {
  test('Inicio: solo el último episodio de cada programa, por fecha', () {
    final config = AppConfig.fromJson({
      'name': 'X',
      'contactEmail': 'x@x',
      'live': {'title': 'D', 'subtitle': 'R', 'streams': []},
      'news': {'title': 'N', 'feedUrl': 'https://x/n'},
      'programGroups': [
        {
          'title': 'G',
          'programs': [
            {'id': 'diario', 'title': 'Diario', 'feedUrl': 'https://x/a'},
            {'id': 'semanal', 'title': 'Semanal', 'feedUrl': 'https://x/b'},
          ],
        },
      ],
      'links': [],
    });
    final feeds = FeedRepository(config);
    feeds.seed('diario', ParsedFeed(channel: const FeedChannel(title: 'Diario'), items: [
      ep('diario', 'd25', 25), ep('diario', 'd24', 24), ep('diario', 'd23', 23),
    ]));
    feeds.seed('semanal', ParsedFeed(channel: const FeedChannel(title: 'Semanal'), items: [
      ep('semanal', 's20', 20), ep('semanal', 's13', 13),
    ]));
    expect(feeds.latestEpisodes(perProgram: 1).map((e) => e.id), ['d25', 's20']);
    expect(feeds.latestEpisodes().map((e) => e.id).take(3), ['d25', 'd24', 'd23']);
    // Nada de hace más de 60 días.
    final now = DateTime.utc(2027, 1, 20);
    expect(feeds.latestEpisodes(perProgram: 1, maxAge: const Duration(days: 60), now: now).map((e) => e.id), ['d25']);
  });
}
