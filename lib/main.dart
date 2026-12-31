import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:audio_service/audio_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'config/app_config.dart';
import 'services/alerts_store.dart';
import 'services/audio_handler.dart';
import 'services/car_library.dart';
import 'services/download_manager.dart';
import 'services/episode_alerts.dart';
import 'services/feed_repository.dart';
import 'services/library_store.dart';
import 'services/player_service.dart';
import 'services/schedule_service.dart';
import 'services/settings_store.dart';
import 'services/twitch_alerts.dart';
import 'services/twitch_live_service.dart';
import 'ui/app_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await initializeDateFormatting('es');

  final config = await AppConfig.load();
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsStore(prefs);
  final library = LibraryStore(prefs);
  final feeds = FeedRepository(
    config,
    // Lo que ya se ha visto en la app no se notifica después.
    onFeedLoaded: (id, feed) {
      if (config.programById(id) != null) EpisodeAlerts.rememberSeen(prefs, id, feed.items);
      if (id == FeedRepository.newsId) EpisodeAlerts.rememberSeen(prefs, id, feed.items, audioOnly: false);
    },
  )..init();

  // Reproductor, con sus controles en la notificación, la pantalla de
  // bloqueo y Android Auto.
  final player = PlayerService(config, library, settings);
  await AudioService.init(
    builder: () => EuskaAudioHandler(player, CarLibrary(config, feeds)),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'eus.euskadigital.app.audio',
      androidNotificationChannelName: 'Reproducción',
      androidNotificationOngoing: true,
      androidNotificationIcon: 'drawable/ic_stat_notification',
    ),
  );

  // Avisos de episodios nuevos (tarea en segundo plano + notificaciones).
  await Workmanager().initialize(episodeAlertsDispatcher);
  await EpisodeAlerts.initNotifications();
  await EpisodeAlerts.syncSchedule(prefs);
  await TwitchAlerts.syncSchedule(prefs);
  EpisodeAlerts.pendingProgram.value ??= await EpisodeAlerts.launchProgram();

  runApp(MultiProvider(
    providers: [
      Provider.value(value: config),
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: library),
      ChangeNotifierProvider.value(value: feeds),
      ChangeNotifierProvider(create: (_) => AlertsStore(prefs)),
      ChangeNotifierProvider(create: (_) => ScheduleService(config, prefs)),
      if (config.twitch != null)
        ChangeNotifierProvider<TwitchLiveService?>(
          create: (_) => TwitchLiveService(
            config.twitch!.channel,
            onLiveChanged: (live) => TwitchAlerts.rememberState(prefs, live),
          ),
        )
      else
        Provider<TwitchLiveService?>.value(value: null),
      ChangeNotifierProvider(create: (_) => DownloadManager(library, settings)),
      ChangeNotifierProvider.value(value: player),
    ],
    child: const EuskaDigitalApp(),
  ));
}

class EuskaDigitalApp extends StatelessWidget {
  const EuskaDigitalApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<SettingsStore, ThemeMode>((s) => s.themeMode);
    return MaterialApp(
      title: 'EuskaDigital',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      locale: const Locale('es'),
      supportedLocales: const [Locale('es'), Locale('eu')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AppShell(),
    );
  }
}
