# CLAUDE.md

App oficial de EuskaDigital (radio en directo, podcasts y noticias) para Android e iOS, hecha con Flutter. El repositorio es público.

## Cómo se trabaja

- Los cambios entran por PR contra `main`, desde una rama nueva por tarea. No se hace push directo a `main`.
- Excepción: si **todos** los ficheros que cambia un push son `.md`, puede ir directamente a `main`. El CI no se lanza en ese caso. Si hay un solo fichero de otro tipo, el cambio entero va por PR y pipeline.
- Se fusiona solo con el CI en verde.
- Antes de empezar y antes de cada push: `git fetch` y `git pull --rebase`.
- No se hace push forzado sobre una rama compartida sin que lo pida quien da las instrucciones.
- Ramas, commits y títulos de PR siguen la convención `feat`, `fix`, `docs`, `chore`, `refactor`, `test` o `ci`:
  - Rama: `tipo/descripcion-breve`, p. ej. `fix/icono-notificacion`.
  - Commit y título de PR: `tipo: descripción`, en castellano y breve, p. ej. `fix: corregir el icono de la notificación`.
- Antes de abrir la PR:

```bash
flutter pub get
flutter analyze
flutter test --exclude-tags screenshots
```

## Versiones de herramientas

Son las que usan el CI y las releases. No se cambian de paso dentro de otra tarea.

| Herramienta | Versión |
|---|---|
| Flutter | 3.35.7 (canal stable) |
| Java en CI | 17 (el código Android compila para Java 11) |
| Gradle | 8.12 |
| Android Gradle Plugin | 8.9.1 |
| Kotlin | 2.1.0 |
| `minSdk` | 24 |

- Al subir Flutter, se cambia en todos los workflows a la vez.
- `workmanager_android` (0.9.2) y `workmanager_platform_interface` (0.9.3) están fijadas: `workmanager_android` 0.9.3 rompe la compilación. Con Flutter 3.38 o posterior se puede pasar a `workmanager` ^0.10 y quitar las dos líneas.

## Publicar una versión

1. Subir `version` en `pubspec.yaml` (nombre y número de compilación, p. ej. `3.0.4+304`).
2. Escribir las notas en `.github/release/notas-X.Y.Z.md` y las de Google Play en `distribution/whatsnew/whatsnew-es-ES` (máximo 500 caracteres).
3. Con todo en `main`, crear la etiqueta `vX.Y.Z` o lanzar a mano el workflow `Release`.
4. Una versión publicada no se rehace: para corregir algo se sube el número.
5. Google Play va aparte y a mano: workflows `Google Play` y `Publicar versión en Google Play`.

## GitHub Actions

- La cuenta es gratuita y el almacenamiento de artefactos está limitado a 500 MB.
- Todo `upload-artifact` lleva `retention-days: 1`.
- Los binarios que haya que conservar van en una release, no en un artefacto.

## Secretos

Las claves de firma y las credenciales de Google Play y Appetize están en los secretos del repositorio. Nunca se escriben en el código ni en los logs.
