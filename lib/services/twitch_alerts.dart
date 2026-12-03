import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../config/app_config.dart';
import 'episode_alerts.dart';
import 'twitch_live_service.dart';

/// Identificador de la tarea periódica. En iOS debe coincidir con
/// `BGTaskSchedulerPermittedIdentifiers` de `Info.plist`.
const twitchAlertsTask = 'eus.euskadigital.app.twitchLive';

/// Aviso cuando el canal de Twitch empieza un directo, comprobando cada 15
/// minutos en segundo plano (el mínimo de Android; en iOS decide el sistema).
class TwitchAlerts {
  TwitchAlerts._();

  static const _kEnabled = 'alerts.twitch';
  static const _kLastLive = 'alerts.twitch.lastLive';
  static const _channelId = 'twitch_live';

  /// Valor del aviso al pulsarlo: abre el directo.
  static const payload = '__twitch__';

  static bool isEnabled(SharedPreferences prefs) => prefs.getBool(_kEnabled) ?? false;

  static Future<void> setEnabled(SharedPreferences prefs, bool on) async {
    await prefs.setBool(_kEnabled, on);
    await syncSchedule(prefs);
  }

  static Future<void> syncSchedule(SharedPreferences prefs) async {
    try {
      if (!isEnabled(prefs)) {
        await Workmanager().cancelByUniqueName(twitchAlertsTask);
      } else {
        await Workmanager().registerPeriodicTask(
          twitchAlertsTask,
          twitchAlertsTask,
          frequency: const Duration(minutes: 15),
          initialDelay: const Duration(minutes: 15),
          constraints: Constraints(networkType: NetworkType.connected),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        );
      }
    } catch (e) {
      debugPrint('No se ha podido programar el aviso de directos: $e');
    }
  }

  /// La app (abierta) ha visto el estado del canal: así el aviso en segundo
  /// plano no repite un directo que ya se ha visto.
  static Future<void> rememberState(SharedPreferences prefs, bool live) => prefs.setBool(_kLastLive, live);

  /// Guarda el estado y dice si el directo acaba de empezar (solo se avisa
  /// una vez por directo).
  @visibleForTesting
  static Future<bool> justStarted(SharedPreferences prefs, bool live) async {
    final wasLive = prefs.getBool(_kLastLive) ?? false;
    await prefs.setBool(_kLastLive, live);
    return live && !wasLive;
  }

  /// Comprueba el canal y avisa si acaba de empezar un directo.
  /// Devuelve `true` si ha mostrado el aviso.
  static Future<bool> checkNow({required AppConfig config, required SharedPreferences prefs, http.Client? client}) async {
    final twitch = config.twitch;
    if (twitch == null || !isEnabled(prefs)) return false;
    await prefs.reload();
    final bool live;
    try {
      live = await TwitchLiveService.probe(twitch.channel, client ?? http.Client());
    } catch (e) {
      debugPrint('Aviso de directos: sin conexión ($e)');
      return false;
    }
    if (!await justStarted(prefs, live)) return false;
    await EpisodeAlerts.plugin.show(
      _channelId.hashCode & 0x7fffffff,
      '${config.name} está en directo',
      'Toca para verlo en la app',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Directos en vídeo',
          channelDescription: 'Aviso cuando empieza un directo en vídeo',
          importance: Importance.high,
          color: Color(0xFFFC0001),
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: payload,
    );
    return true;
  }
}
