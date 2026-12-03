import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'episode_alerts.dart';
import 'twitch_alerts.dart';

/// Preferencias del usuario.
class SettingsStore extends ChangeNotifier {
  SettingsStore(this._prefs);

  final SharedPreferences _prefs;

  ThemeMode get themeMode =>
      ThemeMode.values.byName(_prefs.getString('themeMode') ?? ThemeMode.system.name);
  set themeMode(ThemeMode v) {
    _prefs.setString('themeMode', v.name);
    notifyListeners();
  }

  bool get wifiOnlyDownloads => _prefs.getBool('wifiOnlyDownloads') ?? true;
  set wifiOnlyDownloads(bool v) {
    _prefs.setBool('wifiOnlyDownloads', v);
    notifyListeners();
  }

  LiveQuality get liveQuality => _prefs.getString('liveQuality') == 'low' ? LiveQuality.low : LiveQuality.high;
  set liveQuality(LiveQuality v) {
    _prefs.setString('liveQuality', v.name);
    notifyListeners();
  }

  /// Aviso cuando empieza un directo en Twitch (comprobación en segundo plano).
  bool get twitchAlerts => TwitchAlerts.isEnabled(_prefs);

  /// Devuelve `false` si el usuario no da permiso para las notificaciones.
  Future<bool> setTwitchAlerts(bool on) async {
    if (on && !await EpisodeAlerts.requestPermission()) return false;
    await TwitchAlerts.setEnabled(_prefs, on);
    notifyListeners();
    return true;
  }

  double get playbackSpeed => _prefs.getDouble('playbackSpeed') ?? 1.0;
  set playbackSpeed(double v) {
    _prefs.setDouble('playbackSpeed', v);
    notifyListeners();
  }
}
