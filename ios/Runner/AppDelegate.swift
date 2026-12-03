import Flutter
import UIKit
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // Notificaciones locales visibles también con la app abierta.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate

    // Plugins disponibles en las tareas de segundo plano (avisos).
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }

    // iOS exige registrar las tareas en segundo plano durante el arranque;
    // si se registran después (al activar un aviso), la app se cierra.
    // Los identificadores deben coincidir con Info.plist y con Dart.
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "eus.euskadigital.app.newEpisodes",
      earliestBeginInSeconds: NSNumber(value: 3 * 60 * 60))
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "eus.euskadigital.app.twitchLive",
      earliestBeginInSeconds: NSNumber(value: 15 * 60))

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
