import 'package:audio_service/audio_service.dart';
import 'package:euskadigital/config/app_config.dart';
import 'package:euskadigital/models/episode.dart';
import 'package:euskadigital/services/car_library.dart';
import 'package:euskadigital/services/feed_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Episode ep(String feed, String id, DateTime date, {bool audio = true}) =>
    Episode(id: id, feedId: feed, title: id, pubDate: date, audioUrl: audio ? 'https://x/$id.mp3' : null);

void main() {
  late CarLibrary car;
  final now = DateTime.now();

  setUp(() {
    final config = AppConfig.fromJson({
      'name': 'EuskaDigital',
      'contactEmail': 'x@x',
      'live': {'title': 'Directo', 'subtitle': 'Radio', 'streams': []},
      'news': {'title': 'N', 'feedUrl': 'https://x/n'},
      'programGroups': [
        {
          'title': 'G',
          'programs': [
            {'id': 'enredando', 'title': 'EnRedAndo', 'feedUrl': 'https://x/a'},
            {
              'id': 'ecdqemsd',
              'title': 'En Caso de que El Mundo se Desintegre',
              'feedUrl': 'https://x/b',
              'aliases': ['ECDQEMSD'],
            },
          ],
        },
      ],
      'links': [],
    });
    // Sin red: los feeds sin datos fallan y se quedan vacíos.
    final feeds = FeedRepository(config, client: MockClient((_) async => http.Response('', 404)));
    feeds.seed(
      'enredando',
      ParsedFeed(
        channel: const FeedChannel(title: 'EnRedAndo'),
        items: [
          ep('enredando', 'EnRedAndo 838', now.subtract(const Duration(days: 2))),
          ep('enredando', 'EnRedAndo 837', now.subtract(const Duration(days: 9))),
          ep('enredando', 'Solo texto', now, audio: false),
        ],
      ),
    );
    feeds.seed(
      'ecdqemsd',
      ParsedFeed(
        channel: const FeedChannel(title: 'ECDQEMSD'),
        items: [ep('ecdqemsd', 'Programa viejo', now.subtract(const Duration(days: 90)))],
      ),
    );
    car = CarLibrary(config, feeds);
  });

  test('raíz: directo, últimos episodios y programas', () async {
    final root = await car.children(AudioService.browsableRootId);
    expect(root.map((i) => i.id), [CarLibrary.liveId, CarLibrary.latestId, CarLibrary.programsId]);
    expect(root.first.playable, isTrue);
    expect(root.skip(1).every((i) => i.playable == false), isTrue);
  });

  test('últimos episodios como en Inicio: uno por programa y de los últimos 60 días', () async {
    final latest = await car.children(CarLibrary.latestId);
    expect(latest.map((i) => i.title), ['EnRedAndo 838']);
  });

  test('programas y sus episodios con audio, más recientes primero', () async {
    final programs = await car.children(CarLibrary.programsId);
    expect(programs.map((i) => i.title), ['EnRedAndo', 'En Caso de que El Mundo se Desintegre']);
    final eps = await car.children(programs.first.id);
    expect(eps.map((i) => i.title), ['EnRedAndo 838', 'EnRedAndo 837']);
    expect(eps.first.album, 'EnRedAndo');
    expect(car.episodeFor(eps.first.id)?.id, 'EnRedAndo 838');
  });

  test('búsqueda por voz: programa, alias, episodio o nada', () {
    expect(car.search('enredando')?.id, 'EnRedAndo 838');
    expect(car.search('ECDQEMSD')?.id, 'Programa viejo');
    expect(car.search('837')?.id, isNull); // demasiado corto
    expect(car.search('EnRedAndo 837')?.id, 'EnRedAndo 837');
    expect(car.search('programa viejo')?.id, 'Programa viejo');
    expect(car.search(''), isNull);
    expect(car.search('algo que no existe'), isNull);
  });
}
