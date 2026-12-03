import 'package:euskadigital/services/twitch_alerts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('avisa una sola vez por directo', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(await TwitchAlerts.justStarted(prefs, false), isFalse); // sin directo
    expect(await TwitchAlerts.justStarted(prefs, true), isTrue); // empieza: aviso
    expect(await TwitchAlerts.justStarted(prefs, true), isFalse); // sigue: no repite
    expect(await TwitchAlerts.justStarted(prefs, true), isFalse);
    expect(await TwitchAlerts.justStarted(prefs, false), isFalse); // termina
    expect(await TwitchAlerts.justStarted(prefs, true), isTrue); // otro directo: aviso
  });

  test('no avisa de un directo que ya se vio con la app abierta', () async {
    final prefs = await SharedPreferences.getInstance();
    await TwitchAlerts.rememberState(prefs, true);
    expect(await TwitchAlerts.justStarted(prefs, true), isFalse);
  });

  test('desactivado por defecto', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(TwitchAlerts.isEnabled(prefs), isFalse);
  });
}
