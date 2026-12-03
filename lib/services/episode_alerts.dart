import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../config/app_config.dart';
import '../models/episode.dart';
import 'feed_parser.dart';
import 'twitch_alerts.dart';

/// Identificador de la tarea periódica. En iOS debe coincidir con
/// `BGTaskSchedulerPermittedIdentifiers` de `Info.plist`.
const episodeAlertsTask = 'eus.euskadigital.app.newEpisodes';

/// Cada cuánto se pide al sistema revisar los feeds. Es orientativo: Android
/// lo respeta aproximadamente; iOS decide según el uso que se haga de la app.
const _checkEvery = Duration(hours: 3);

/// Punto de entrada de las tareas en segundo plano (isolate aparte): avisos
/// de episodios nuevos y de directos en Twitch.
@pragma('vm:entry-point')
void episodeAlertsDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      final config = await AppConfig.load();
      final prefs = await SharedPreferences.getInstance();
      await EpisodeAlerts.initNotifications();
      if (task == twitchAlertsTask) {
        await TwitchAlerts.checkNow(config: config, prefs: prefs);
      } else {
        await EpisodeAlerts.checkNow(config: config, prefs: prefs);
      }
    } catch (e) {
      debugPrint('Error en la tarea en segundo plano $task: $e');
    }
    return true;
  });
}

/// Avisos de episodios nuevos: suscripciones por programa, comprobación en
/// segundo plano y notificaciones locales (sin servidor).
class EpisodeAlerts {
  EpisodeAlerts._();

  static const _channelId = 'new_episodes';
  static const _kPrograms = 'alerts.programs';
  static String _kLatest(String programId) => 'alerts.latest.$programId';

  static final _plugin = FlutterLocalNotificationsPlugin();
  static FlutterLocalNotificationsPlugin get plugin => _plugin;

  /// Programa a abrir al pulsar una notificación (lo escucha la UI).
  static final pendingProgram = ValueNotifier<String?>(null);

  // ------------------------------------------------------- notificaciones

  static Future<void> initNotifications() async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => pendingProgram.value = r.payload,
    );
  }

  /// Si la app se abrió pulsando una notificación, devuelve el programa.
  static Future<String?> launchProgram() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) return details!.notificationResponse?.payload;
    return null;
  }

  static Future<bool> requestPermission() async {
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? true;
    }
    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    return false;
  }

  static Future<void> _notify({
    required int id,
    required String title,
    required String body,
    required String programId,
    String channelId = _channelId,
    String channelName = 'Episodios nuevos',
    String channelDescription = 'Aviso cuando un programa publica un episodio',
  }) =>
      _plugin.show(
        id,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDescription,
            importance: Importance.defaultImportance,
            color: Color(0xFFFC0001),
          ),
          iOS: DarwinNotificationDetails(),
        ),
        payload: programId,
      );

  // --------------------------------------------------------- suscripciones

  static const _kNews = 'alerts.news';

  /// Valor del aviso de noticias al pulsarlo: abre la pestaña Noticias.
  static const newsPayload = '__news__';

  static bool newsEnabled(SharedPreferences prefs) => prefs.getBool(_kNews) ?? false;

  static Future<void> setNewsEnabled(SharedPreferences prefs, bool on) async {
    await prefs.setBool(_kNews, on);
    await syncSchedule(prefs);
  }

  static Set<String> subscribed(SharedPreferences prefs) =>
      (prefs.getStringList(_kPrograms) ?? const []).toSet();

  static Future<void> setSubscribed(SharedPreferences prefs, Set<String> ids) async {
    await prefs.setStringList(_kPrograms, ids.toList());
    await syncSchedule(prefs);
  }

  /// Programa o cancela la tarea periódica según haya suscripciones.
  static Future<void> syncSchedule(SharedPreferences prefs) async {
    try {
      if (subscribed(prefs).isEmpty && !newsEnabled(prefs)) {
        await Workmanager().cancelByUniqueName(episodeAlertsTask);
      } else {
        await Workmanager().registerPeriodicTask(
          episodeAlertsTask,
          episodeAlertsTask,
          frequency: _checkEvery,
          initialDelay: _checkEvery,
          constraints: Constraints(networkType: NetworkType.connected),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        );
      }
    } catch (e) {
      debugPrint('No se ha podido programar la revisión de episodios: $e');
    }
  }

  // ------------------------------------------------------------ revisión

  /// Fecha del episodio más reciente conocido de un programa.
  static DateTime? _latestOf(Iterable<Episode> items, {bool audioOnly = true}) {
    DateTime? latest;
    for (final e in items) {
      if ((audioOnly && !e.hasAudio) || e.pubDate == null) continue;
      if (latest == null || e.pubDate!.isAfter(latest)) latest = e.pubDate;
    }
    return latest;
  }

  /// La app ha cargado un feed en primer plano: lo que ya se ha visto no
  /// debe notificarse después.
  static Future<void> rememberSeen(SharedPreferences prefs, String programId, List<Episode> items,
      {bool audioOnly = true}) async {
    final latest = _latestOf(items, audioOnly: audioOnly);
    if (latest == null) return;
    await prefs.reload();
    final stored = DateTime.tryParse(prefs.getString(_kLatest(programId)) ?? '');
    if (stored == null || latest.isAfter(stored)) {
      await prefs.setString(_kLatest(programId), latest.toIso8601String());
    }
  }

  /// Descarga los feeds suscritos y notifica los episodios nuevos.
  /// Devuelve cuántos episodios nuevos se han encontrado.
  static Future<int> checkNow({
    required AppConfig config,
    required SharedPreferences prefs,
    http.Client? client,
  }) async {
    await prefs.reload();
    final ids = subscribed(prefs);
    final c = client ?? http.Client();
    var total = 0;
    for (final program in config.allPrograms.where((p) => ids.contains(p.id))) {
      try {
        final res = await c.get(Uri.parse(program.feedUrl), headers: {
          'User-Agent': 'EuskaDigitalApp/1.0 (+https://www.euskadigital.eus)',
        }).timeout(const Duration(seconds: 25));
        if (res.statusCode != 200) continue;
        final body = res.body;
        final feed = FeedParser.parse(body, feedId: program.id);
        final found = newEpisodes(prefs, program.id, feed.items);
        await _saveFeedCache(program.id, body);
        if (found.isEmpty) continue;
        total += found.length;
        await _notify(
          id: program.id.hashCode & 0x7fffffff,
          title: found.length == 1 ? 'Nuevo episodio de ${program.title}' : '${found.length} episodios nuevos de ${program.title}',
          body: found.first.title,
          programId: program.id,
        );
      } catch (e) {
        debugPrint('Aviso: no se ha podido revisar ${program.id}: $e');
      }
    }
    if (newsEnabled(prefs)) {
      try {
        const newsId = 'news';
        final res = await c.get(Uri.parse(config.news.feedUrl), headers: {
          'User-Agent': 'EuskaDigitalApp/1.0 (+https://www.euskadigital.eus)',
        }).timeout(const Duration(seconds: 25));
        if (res.statusCode == 200) {
          final feed = FeedParser.parse(res.body, feedId: newsId);
          final found = newEpisodes(prefs, newsId, feed.items, audioOnly: false);
          await _saveFeedCache(newsId, res.body);
          if (found.isNotEmpty) {
            total += found.length;
            await _notify(
              id: newsId.hashCode & 0x7fffffff,
              title: found.length == 1 ? 'Nueva noticia en ${config.name}' : '${found.length} noticias nuevas en ${config.name}',
              body: found.first.title,
              programId: newsPayload,
              channelId: 'news',
              channelName: 'Noticias',
              channelDescription: 'Aviso cuando se publica una noticia',
            );
          }
        }
      } catch (e) {
        debugPrint('Aviso: no se han podido revisar las noticias: $e');
      }
    }
    return total;
  }

  /// Episodios posteriores al último conocido (más recientes primero) y
  /// actualiza la referencia. La primera vez solo guarda la referencia.
  @visibleForTesting
  static List<Episode> newEpisodes(SharedPreferences prefs, String programId, List<Episode> items,
      {bool audioOnly = true}) {
    final latest = _latestOf(items, audioOnly: audioOnly);
    if (latest == null) return const [];
    final key = _kLatest(programId);
    final stored = DateTime.tryParse(prefs.getString(key) ?? '');
    prefs.setString(key, (stored != null && stored.isAfter(latest) ? stored : latest).toIso8601String());
    if (stored == null) return const [];
    final fresh = items
        .where((e) => (!audioOnly || e.hasAudio) && e.pubDate != null && e.pubDate!.isAfter(stored))
        .toList()
      ..sort((a, b) => b.pubDate!.compareTo(a.pubDate!));
    return fresh;
  }

  /// Guarda el feed donde lo busca FeedRepository, para que al abrir la app
  /// el episodio nuevo ya aparezca aunque no haya conexión.
  static Future<void> _saveFeedCache(String feedId, String body) async {
    try {
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/feeds');
      if (!await dir.exists()) await dir.create(recursive: true);
      await File('${dir.path}/$feedId.xml').writeAsString(body);
    } catch (_) {}
  }
}
