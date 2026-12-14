# Architecture

Bifrost is a Flutter app that turns an Android phone into a Minecraft Java Edition server host. This document explains how the code is organised and how data moves through it.

- [The three layers](#the-three-layers)
- [Folder map](#folder-map)
- [State management](#state-management)
- [ServerManagerService](#servermanagerservice)
- [The server monitor](#the-server-monitor)
- [Key flows](#key-flows)
- [Persistence](#persistence)
- [Build variants](#build-variants)

---

## The three layers

```mermaid
flowchart TD
    subgraph UI["Flutter UI (lib/Pages, lib/Components)"]
        Home[HomePage / dashboard]
        Server[ServerPage]
        Term[TerminalPage]
        Others[Players / World / Settings / Drive pages]
    end

    subgraph Logic["Dart services (lib/Services)"]
        SMS[ServerManagerService<br/>ChangeNotifier singleton]
        Session[ServerSession per server]
        Parse[ConsoleParser · JavaRuntimeResolver<br/>ServerStateLabels]
        Store[ServerStorageService<br/>files on disk]
        Jars[PaperJarService · OfficialServerDownloadService]
        Prefs[ServerPreferences<br/>bifrost_settings.json]
        Events[ServerEventNotifier<br/>Discord webhooks]
        Drive[GoogleDriveSyncService]
        LRS[LocalRuntimeService]
    end

    subgraph Native["Android (android/app/src/main)"]
        Kotlin[MainActivity · LocalRuntimeManager<br/>ServerForegroundService]
        C[jre_launcher.c<br/>fork + JLI_Launch]
        JRE[(Bundled OpenJDK 8/17/21/25)]
    end

    UI -- calls methods / listens --> SMS
    SMS --> Session
    SMS --> Parse
    SMS --> Store
    SMS --> Jars
    SMS --> Prefs
    SMS --> Events
    SMS --> Drive
    SMS --> LRS
    LRS -- MethodChannel bifrost/local_runtime --> Kotlin
    Kotlin -- JNI --> C
    C --> JRE
```

1. **Flutter UI.** Screens and widgets. They hold only presentation state (animations, form fields, snackbars) and get everything else from `ServerManagerService`.
2. **Dart services.** Business logic, file I/O and network calls. `ServerManagerService` coordinates them all; the rest each do one job.
3. **Native Android.** Kotlin unpacks the bundled Java runtimes, starts the JVM through a small C launcher, keeps it alive in a foreground service, and answers platform-channel calls. See [NATIVE_RUNTIME.md](NATIVE_RUNTIME.md).

---

## Folder map

```
lib/
├── main.dart                     App entry: loads settings, theme, named routes
├── Components/                   Reusable widgets and themes
│   ├── server_navigation_drawer.dart   ServerRoutes constants + per-server drawer
│   ├── theme.dart                      BifrostTheme implementations + AppTheme
│   ├── add_server_window.dart          "New server" flow (full-screen)
│   └── …                               cards, buttons, progress, transitions
├── Models/                       Plain immutable data classes
│   ├── bifrost_server.dart             A server as the UI sees it (phase + derived status)
│   ├── server_phase.dart               State machines: ServerPhase, ServerCreationStage, SyncActivity
│   ├── action_result.dart              ActionSuccess / ActionFailure returned by actions
│   ├── add_server_result.dart          Output of the "new server" form
│   ├── server_jar_artifact.dart        Jar metadata + ServerJarProvider interface
│   └── player_record.dart, google_drive_user.dart
├── Pages/                        One file per screen
├── Services/
│   ├── server_manager_service.dart     The coordinator (see below)
│   ├── Server/                         Focused pieces split out of the coordinator
│   │   ├── server_session.dart             Per-server runtime state
│   │   ├── server_monitor.dart             Keeps status/console in sync (push, poll fallback)
│   │   ├── server_creator.dart             ChangeNotifier: new-server flow + download progress
│   │   ├── drive_sync_coordinator.dart     ChangeNotifier: Drive upload/restore, SyncActivity
│   │   ├── console_parser.dart             Pure: joins/leaves/UUIDs from console text
│   │   ├── java_runtime_resolver.dart      Pure: Minecraft version → Java 8/17/21/25
│   │   ├── server_state_labels.dart        Pure: native state → UI labels
│   │   ├── server_preferences.dart         All per-server settings (+ migration, cleanup on delete)
│   │   ├── player_uuid_resolver.dart       Player name → UUID (Mojang lookup / offline UUID)
│   │   └── server_event_notifier.dart      Discord webhooks + LAN address lookup
│   ├── server_storage_service.dart     Facade: server folders + delegates to Storage/
│   ├── Storage/                        server_properties_store, world_store (replaceWorld),
│   │                                   player_list_store, storage_files (shared helpers),
│   │                                   server_settings_file (bifrost_settings.json)
│   ├── local_runtime_service.dart      Platform channel to the native JVM runtime
│   ├── paper_jar_service.dart          ServerJarProvider for Paper
│   ├── vanilla_jar_service.dart        ServerJarProvider for Mojang's official jars
│   ├── google_drive_sync_service.dart  Google Sign-In + Drive (standard build)
│   ├── google_drive_sync_service_foss.dart  Stub with the same API (FOSS build)
│   ├── discord_webhook_service.dart    Raw webhook HTTP calls
│   └── battery_optimization_service.dart, storage_access_service.dart,
│       file_manager_service.dart, device_service.dart
└── Utils/                        Helpers: settings repository, zip, jar downloader,
                                  colours, native model classes
test/unit/                        Unit tests (see DEVELOPMENT.md)
```

---

## State management

There is no state-management package. The app uses Flutter's built-in tools:

| What | How |
|---|---|
| Servers and their live state | `ServerManagerService` (a `ChangeNotifier` singleton). Pages subscribe with `addListener` + `setState` or `ListenableBuilder`. |
| Theme and "disable animations" | `AppSettings.themeNotifier` (`ValueNotifier<String>`) and `AppSettings.disableAnimations`, loaded in `main()` from `SettingsRepository`. |
| Screen-local state | `StatefulWidget` + `setState`. |

Two parts of the service are their own `ChangeNotifier`s: `ServerCreator` (creating a server, download progress) and `DriveSyncCoordinator` (`serverManager.driveSync`). The service forwards their changes, so pages can keep listening to `ServerManagerService` alone.

`ServerManagerService()` always returns the same instance, so every page sees the same data. Pages receive it as a constructor argument (`widget.serverManager`). Routes in `main.dart` pass the server's folder path as the route argument, and pages look the server up with `serverByPath`.

---

## ServerManagerService

`lib/Services/server_manager_service.dart` is the single source of truth. Pages call its methods; it delegates the real work and notifies listeners.

**Public API by area**

| Area | Methods / fields |
|---|---|
| Server list | `servers`, `serverByPath`, `loadStoredServers`, `isLoadingServers` |
| Creating | `createServer`, `cancelCreateServer`, `isCreatingServer`, `downloadProgress`, `activeDownloadServerName`, `activeDownloadFileName`, `generateUniqueServerName` |
| Lifecycle | `startServer`, `stopServer`, `restartServer`, `testRuntime`, `deleteServer`, `lastStartedServerPath` |
| Live data | `consoleOutputFor`, `onlinePlayersFor`, `knownPlayersFor`, `memoryUsageFor`, `playtimeFor`, `refreshServerStatusFor`, `fetchConsoleDeltasFor`, `sendServerCommand` |
| Files & config | `readServerProperties`, `updateServerProperty`, `updateOnlineMode`, `isEulaAccepted`, `acceptEula` |
| Worlds | `resolveWorldDirectoryPath`, `exportWorldBackup`, `importWorldFromDirectory`, `regenerateWorld` |
| Players | `readPlayerAccessLists`, `add/removePlayerAccessEntryOffline`, `readPlayedPlayers`, `readPlayerRecords` |
| Google Drive | `syncWorldToGoogleDrive`, `downloadAndSyncWorldFromGoogleDrive`, `createAndSyncServerFromSharedFile`, `isSyncing`, `lastSyncTimeFor` |

Methods that perform an action return an `ActionResult` (`ActionSuccess` or `ActionFailure`, each with a message). Pages show it with `showActionResult`. Lifecycle actions check `ServerPhase` guards first and explain refusals the same way.

**Dependencies.** The default `ServerManagerService()` factory builds the shared instance. `ServerManagerService.withDependencies(...)` accepts every collaborator (jar providers, storage, runtime, preferences, event notifier, Drive service, monitor mode and interval), so tests can pass fakes.

**Per-server state.** `BifrostServer` (immutable, in `_servers`) holds the server's identity (name, version, type), its lifecycle `phase` (a `ServerPhase`: see [STATE_MACHINES.md](STATE_MACHINES.md)) and its last message. `status`, `isOnline` and `isBusy` are derived from the phase. Everything else that changes at runtime is in one `ServerSession` per server path: console buffer and read offset, online and known players, memory, playtime and last sync time.

---

## The server monitor

`ServerMonitor` (`lib/Services/Server/server_monitor.dart`), owned by `ServerManagerService`, keeps the UI in sync with the JVM.

- **Starts** when a server is started, stopped or restarted, when a page calls `refreshServerStatusFor` and the server is active, and on app launch if the foreground service is still running a server (`loadStoredServers` → `_reattachToActiveServer`).
- **Push (default).** It listens to the `bifrost/local_runtime/events` EventChannel, passing the console offset it already has. On the native side `RuntimeEventStreamer.kt` reads the console buffer in-process every 250 ms and sends an event only when there's new output, the state or message changes, or 2 s have passed (memory usage). No platform-channel calls happen while nothing changes.
- **Poll (fallback).** If the stream errors or isn't available, the monitor switches to the old timer: console every second, status every second tick.
- **Stops itself** when the native state leaves `starting` / `running` / `stopping` (for example `stopped`, `error` or `idle`), or after an error.

Pages don't run their own timers. They call `refreshServerStatusFor` once when opened, for an immediate update, and then just listen.

```mermaid
sequenceDiagram
    participant UI as Page
    participant SMS as ServerManagerService
    participant N as Native runtime
    UI->>SMS: startServer(server)
    SMS->>N: startServer(jar, ram, javaMajor)
    N-->>SMS: state=starting
    SMS->>SMS: start monitor
    SMS->>N: listen to events (console offset)
    loop while active, only when something changed
        N-->>SMS: console event (new lines)
        SMS->>SMS: ConsoleParser → online/known players
        opt state/message changed, or every 2 s
            N-->>SMS: status event (state, memory)
            SMS->>SMS: labels, playtime, Discord on change
        end
        SMS-->>UI: notifyListeners()
    end
    N-->>SMS: state=stopped
    SMS->>SMS: stop monitor
```

**Playtime and auto-sync.** While the server is `running` with at least one player online, each status report adds the time since the previous one (at most 5 s) to the session's playtime. At `autoSyncPlaytimeSeconds` (300 s) the counter resets. If auto-sync is enabled for that server and a Google account is signed in, the world is uploaded to Drive. The Drive page shows this counter as progress towards the next sync.

---

## Key flows

### Creating a server
`AddServerWindow` returns an `AddServerResult`, and `HomePage` passes it to `createServer`:
1. `ServerStorageService.createServerStructure` creates the folder, `server.properties` and metadata.
2. The `ServerJarProvider` for the chosen type resolves the version and downloads the jar. Progress is reported to the UI; `cancelCreateServer` aborts the download.
3. `writeDownloadMetadata` records the artifact (URL, hash, build).
4. If anything fails, the partly created folder is deleted.

### Starting a server
`startServer`:
1. Resets the session's console and online players, and remembers this as the last started server (used by the notification buttons).
2. `prepareServerLaunch` finds the downloaded jar from the server's metadata, repairs the launch folder if needed (e.g. a stale Paper cache), and converts the memory label to a RAM limit in MB. EULA acceptance is handled separately (`isEulaAccepted` / `acceptEula`, shown through `EulaWindow`).
3. `JavaRuntimeResolver.runtimeMajorFor` picks Java 8, 17, 21 or 25.
4. `LocalRuntimeService.startServer` asks the native side to launch it, and the monitor starts.

### Console and players
Console text arrives as deltas (`getServerConsoleOutput(offset)`), or occasionally as a full buffer inside a status response. Either way it is passed through `ConsoleParser.scan`, which returns:
- join/leave events, applied in order to `ServerSession.onlinePlayers`
- every player name mentioned, added to `knownPlayers` and saved in preferences
- name → UUID pairs, saved in preferences

The buffer keeps the last 500 lines (`ConsoleParser.maxConsoleLines`).

### Google Drive sync
- **Upload:** requires a generated world (`level.dat`). If the server is running, it pauses autosave with `save-off`, flushes with `save-all flush` and waits for new console acknowledgements for each command. It zips the world **flat** (entries relative to the world folder) into the temp folder, then restores saving with `save-on` even when creating the archive fails. A missing acknowledgement aborts the upload. It uploads to the remembered Drive file, falling back to a search by name and then a new file if that one is gone. It records the time, file ID and owner.
- **Download:** reserves the world, checks the stop result and waits for native shutdown. It checks again after downloading the zip, before replacing files. `ServerStorageService.replaceWorld` then:
  1. unzips into a staging folder (streamed; entries that escape the folder are skipped)
  2. checks it contains `level.dat` (at the root, or inside one wrapper folder as in older Bifrost zips)
  3. backs up the current world to `backups/`
  4. swaps the folders by renaming

  If any step fails, the current world is left untouched. It also records whether the world was *received* (owned by someone else).

`importWorldFromDirectory` uses the same `replaceWorld` routine.

### Player lists
While the server is **running**, whitelist, op and ban changes are sent as console commands, and the server resolves UUIDs itself. While it is **fully stopped**, Bifrost edits the JSON files directly. Each entry gets a real UUID from `PlayerUuidResolver`: one the server has already seen, otherwise Mojang's API (online mode) or the computed offline UUID (offline mode). Minecraft ignores entries without a valid UUID. While the server is starting or stopping, edits are refused. A list file that can't be parsed is never overwritten.

### Discord notifications
`_updateServer` detects status changes and calls `ServerEventNotifier.onStatusChanged`:
- **Running:** a "started" embed with the LAN address.
- **Running/Stopping → Stopped/Offline:** a "stopped" embed.

Sync results go to `onWorldSynced`. All of them are optional per server, and failures are only logged.

---

## Persistence

| What | Where |
|---|---|
| Server folders, jars, worlds, `server.properties`, `ops.json`, `whitelist.json`, bans | Disk, under the base directory chosen in Settings (default external storage path). Owned by `ServerStorageService`. |
| App settings (theme, animations, base directory) | `SettingsRepository` (SharedPreferences) |
| Per-server settings (Drive link, auto-sync, Discord, known players and UUIDs) | `<server folder>/bifrost_settings.json`, read and written only through `ServerPreferences` and `SettingsRepository`'s Discord methods (via `ServerSettingsFile`) |
| Which server the notification buttons act on | `last_started_server_path` in SharedPreferences (app-wide) |

Because per-server settings sit in the server's folder, they move, rename and get deleted with it. They are not inside the world folder, so Drive uploads never include them (for example the Discord webhook).

`bifrost_settings.json` is a flat object whose keys match the old SharedPreferences prefixes: `gdrive_file_id`, `gdrive_last_sync`, `gdrive_is_received`, `gdrive_owner_email`, `gdrive_autosync`, `gdrive_last_verified`, `gdrive_version`, `gdrive_type`, `discord_*`, `known_players`, plus `known_player_uuids: {name: uuid}`. Writes are serialised per server and atomic (temp file + rename).

**Migration.** Older versions kept these in SharedPreferences under `<prefix>_<path>` or `<prefix>_sid:<id>`. On every load, `ServerPreferences.adoptStableKeys` moves any such values into the file and deletes them; values already in the file win. `ServerKeys` is kept only to find those old keys.

---

## Build variants

There are two APKs from one codebase:

| | Standard | FOSS (F-Droid) |
|---|---|---|
| Google Drive sync | Yes (`google_sign_in`, `googleapis`) | No. `google_drive_sync_service_foss.dart` replaces the real service and throws "not available" |
| Google Services Gradle plugin | Yes | Removed |
| Java 25 C++ runtime | Android NDK | Android NDK |

The FOSS stub must keep **exactly the same public API** as the real `GoogleDriveSyncService`. Any member you add to one must be added to the other, or the FOSS build breaks. See [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md).
