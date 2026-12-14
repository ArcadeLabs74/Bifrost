# Development guide

How to work on Bifrost: conventions, testing, and what's left to improve.

- [Getting started](#getting-started)
- [Where does new code go?](#where-does-new-code-go)
- [Conventions](#conventions)
- [Testing](#testing)
- [Common tasks](#common-tasks)
- [Known issues and roadmap](#known-issues-and-roadmap)

---

## Getting started

```bash
git clone https://github.com/GopikChenth/Bifrost.git
cd Bifrost
flutter pub get
flutter analyze
flutter test
flutter run   # needs an arm64 Android device
```

Read [ARCHITECTURE.md](ARCHITECTURE.md) first. It's the map for everything below.

---

## Where does new code go?

| You're adding… | Put it in… |
|---|---|
| A new screen | `lib/Pages/<name>_page.dart`. If it's per-server, add a route constant to `ServerRoutes` and a case in `main.dart`'s `onGenerateRoute` |
| A reusable widget | `lib/Components/` |
| A data class | `lib/Models/`, immutable with `copyWith` if needed |
| Logic with no Flutter or platform dependency (parsing, rules, maths) | `lib/Services/Server/` (or a new focused file) as **pure Dart**, with a unit test |
| A new saved value for a server | A key in `ServerSettingsKeys` and methods in `ServerPreferences` (stored in the server's `bifrost_settings.json`) |
| A new native capability | A method in the matching Dart wrapper (`LocalRuntimeService`, …) **and** in the Kotlin handler. Pages never use `MethodChannel` directly |
| A new server type (Fabric, Purpur, …) | A class that `implements ServerJarProvider`, registered in `ServerManagerService._jarProviderFor`, and in Java selection if it needs different rules |
| An outgoing notification (another webhook, …) | `ServerEventNotifier` |
| Anything the whole app reacts to | A method or field on `ServerManagerService` that calls `notifyListeners()` |

**Keep `ServerManagerService` a coordinator.** If a new feature needs more than a few lines of logic there, put that logic in its own class under `lib/Services/Server/` and call it. That's how `ConsoleParser`, `JavaRuntimeResolver` and the rest came about.

---

## Conventions

- **Types everywhere.** The codebase writes explicit types (`final String x = …`, `<String>[]`). Match it.
- **Errors.** Service methods throw their own exception type (`ServerStorageException`, `LocalRuntimeServiceException`, `ServerJarDownloadException`). `ServerManagerService` catches them and returns a user-facing `String?` message.
- **Background work never surfaces errors on its own.** Monitor ticks, webhooks and console fetches catch and log (`debugPrint`) instead of throwing.
- **No timers in pages.** The service's monitor keeps live data fresh. A page should call `refreshServerStatusFor` once in `initState` and listen.
- **Respect `AppSettings.disableAnimations`** in any new animation.
- **FOSS parity.** Any change to `GoogleDriveSyncService`'s public API must be mirrored in `google_drive_sync_service_foss.dart`.
- Lints: `package:flutter_lints/flutter.yaml` (see `analysis_options.yaml`). Keep `flutter analyze` clean.

---

## Testing

```bash
flutter test                      # all tests
flutter test test/unit/console_parser_test.dart
```

The `checks` matrix in `.github/workflows/release.yml` runs analysis, tests and APK builds for both editions on pull requests, main and version tags.

| File | Covers |
|---|---|
| `test/unit/console_parser_test.dart` | Join/leave/UUID detection, ANSI stripping, 500-line cap |
| `test/unit/java_runtime_resolver_test.dart` | Version parsing; Java 8/17/21/25 choice for Vanilla and Paper |
| `test/unit/server_session_test.dart` | `ServerSession` presence and history; `ServerStateLabels`; LAN address choice |
| `test/unit/server_manager_service_test.dart` | The coordinator with fakes: start/stop, monitor ticks, crash detection, playtime, re-attaching after relaunch, create failures |
| `test/unit/server_phase_test.dart` | Server lifecycle state machine: native mapping, guards, transition table, model getters |
| `test/widget/ui_basics_test.dart` | `ReadableWidth`, `showActionResult`, light/dark/Material You themes |
| `test/unit/world_and_players_test.dart` | Safe world replacement (real temp folders), `level-name` check, player list protection and UUIDs, property sanitising, settings cleanup on delete, RAM cap |

### Testing `ServerManagerService`

Build it with `ServerManagerService.withDependencies(...)` and pass fakes:

```dart
final ServerManagerService manager = ServerManagerService.withDependencies(
  serverStorageService: FakeStorage(),   // implements ServerStorageService
  localRuntimeService: FakeRuntime(),    // implements LocalRuntimeService
  eventNotifier: RecordingNotifier(),    // extends ServerEventNotifier
  monitorMode: MonitorMode.manual,       // drive ticks/events by hand
);
await manager.loadStoredServers();
await manager.startServer(manager.servers.first);
await manager.monitorTick();
```

- Fakes `implements` the real class and override `noSuchMethod`, so they only need to define the methods the test uses.
- Call `SharedPreferences.setMockInitialValues({})` and `ServerSettingsFile.clearCache()` in `setUp`.
- With `MonitorMode.manual` no timer or event stream is created. `monitorTick()` runs one poll step (even-numbered ticks refresh status, the others fetch console only), and `manager.monitor.handleEvent(...)` applies one pushed event.
- Always `dispose()` the manager in `tearDown`.

See `test/unit/server_manager_service_test.dart` for complete fakes you can copy.

### Manual test checklist (before a release)

1. Create a Vanilla and a Paper server, and cancel one download halfway.
2. Start, open the terminal, run `/list`, then stop. Check the status, memory and console.
3. Join from another device. The player should appear as online, and in the Players page.
4. Swipe the app away while a server runs, reopen it, and check the status shows **Running**.
5. Use the notification's Stop and Start buttons.
6. Kill the server with `/stop` while on the home screen. The card should show **Stopped**, and the Discord stop message should fire if enabled.
7. Standard build: Drive upload and download, including a download while the server is running, and restoring a backup made by an older version (wrapped `world/` zip).
8. Add a player to the whitelist and ops while the server is stopped, with `online-mode` on and off, then start the server and check they work.
9. FOSS build: install, and check that Drive sync shows "not available".

---

## Common tasks

**Add a server property toggle.** Add the UI to `server_settings_page.dart` and call `serverManager.updateServerProperty(server: …, key: 'pvp', value: 'false')`. That method writes `server.properties` and sets the "restart to apply" message.

**Change the console history size.** `ConsoleParser.maxConsoleLines`.

**Change the auto-sync interval.** `ServerManagerService.autoSyncPlaytimeSeconds`, and the help text in `google_drive_sync_page.dart` that says "5 minutes".

**Support a new Minecraft or Java version.** Add an archive under `android/app/src/main/assets/app_runtime/java/jreNN/`, register it in `BundledRuntimeCatalog.kt`, and update `JavaRuntimeResolver` and its tests.

---

## Known issues and roadmap

Every known problem, fixed or open, is tracked in [KNOWN_ISSUES.md](KNOWN_ISSUES.md), with severity, location and suggested fix. UI gaps are in [UI_REVIEW.md](UI_REVIEW.md). Update both when you fix or find something.
