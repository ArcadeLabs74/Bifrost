# State machines

Bifrost has a few things that move through a lifecycle. This page lists each one: where it lives, its states, which transitions are allowed, and the rules that protect it. If you are changing behaviour that depends on "what is this server doing right now", start here.

- [Summary](#summary)
- [1. Server lifecycle: `ServerPhase`](#1-server-lifecycle-serverphase)
- [2. Server creation: `ServerCreationStage`](#2-server-creation-servercreationstage)
- [3. Google Drive sync: `SyncActivity`](#3-google-drive-sync-syncactivity)
- [4. Server monitor](#4-server-monitor)
- [5. Server list loading](#5-server-list-loading)
- [6. Screen-local flags](#6-screen-local-flags)
- [Changing a state machine](#changing-a-state-machine)

---

## Summary

| Machine | Type | Defined in | Owner |
|---|---|---|---|
| Server lifecycle | `enum ServerPhase` | `lib/Models/server_phase.dart` | `ServerManagerService._updateServer` |
| Server creation | `enum ServerCreationStage` | `lib/Models/server_phase.dart` | `ServerManagerService.createServer` |
| Drive sync | `enum SyncActivity` | `lib/Models/server_phase.dart` | `ServerManagerService.syncWorldToGoogleDrive` / `downloadAndSyncWorldFromGoogleDrive` |
| Monitor | `ServerMonitor` | `ServerManagerService` | `start` / `stop` / `tick` / `handleEvent` |
| List loading | `isLoadingServers` + `loadErrorMessage` | `ServerManagerService` | `loadStoredServers` |

Before November 2026, the server lifecycle was implicit: status strings like `'Running'`, a separate `isBusy` flag, and native strings like `'idle'`, changed from about eight places with no rules. That allowed starting a running server, deleting a running server's folder, and syncing a world while it was being written. See [KNOWN_ISSUES.md](KNOWN_ISSUES.md).

---

## 1. Server lifecycle: `ServerPhase`

```mermaid
stateDiagram-v2
    [*] --> offline
    offline --> starting: start
    stopped --> starting: start
    error --> starting: start
    starting --> running: runtime reports running
    starting --> stopping: stop
    running --> stopping: stop
    running --> restarting: restart
    restarting --> starting: old process exited
    stopping --> stopped: runtime reports stopped
    stopping --> running: stop failed
    starting --> error: crash / launch failed
    running --> error: crash
    stopping --> error: stop failed
    restarting --> error: restart failed
    running --> stopped: /stop typed in console
    error --> stopped: runtime reports stopped
    stopped --> offline: runtime idle
    error --> offline: runtime idle
```

The full table is `ServerPhase.allowedNext`. The main paths are shown above.

### What each phase allows

| Phase | Label | `isActive` | Start | Stop | Restart | Change files¹ |
|---|---|---|---|---|---|---|
| `offline` | Offline | – | ✅ | – | – | ✅ |
| `starting` | Starting | ✅ | – | ✅ | – | – |
| `running` | Running | ✅ | – | ✅ | ✅ | – |
| `stopping` | Stopping | ✅ | – | – | – | – |
| `restarting` | Restarting | ✅ | – | – | – | – |
| `stopped` | Stopped | – | ✅ | – | – | ✅ |
| `error` | Error | – | ✅ | ✅² | – | ✅ |

¹ Deleting the server, importing, regenerating or restoring a world, and editing whitelist/ops/ban files directly.
² `stopServer` also accepts `error`, because a failed stop can leave the process alive.

### Rules

1. **One place changes the phase:** `ServerManagerService._updateServer(phase: …)`. Nothing else assigns a phase.
2. **User actions check guards first.** `startServer`, `stopServer`, `restartServer`, `deleteServer`, the offline player-list edits and Drive upload return an `ActionFailure` with a readable reason when the phase doesn't allow them. The reason is also shown on the server as `runtimeMessage`.
3. **Runtime reports are facts.** Phases reported by the native runtime (`fromNative: true`) are applied even if the transition isn't in the table. Unexpected transitions are logged in debug builds (`ServerPhase: unexpected …`) because they point to a bug. The one exception: `restarting` ignores `starting`/`running` reports, which come from the old process before it has stopped and would make the UI flicker.
4. **Derived, not stored.** `BifrostServer.status`, `isOnline` and `isBusy` are getters over `phase` (plus `isTestingRuntime` for `isBusy`). Never add a separate flag that can disagree with the phase.
5. **Console badge.** A phase change resets `consoleLabel` to the phase's default (`'Live'`, `'Crashed'`…) unless the same update passes a specific one (`'Launch Failed'`).

### Side effects of transitions

| Transition | Effect |
|---|---|
| any → `running` | Discord "server started" (if enabled) |
| `running`/`stopping` → `stopped`/`offline` | Discord "server stopped" (if enabled) |
| any change on the last started server | Android notification updated |
| into an active phase | Monitor started (`_startMonitoring`) |

---

## 2. Server creation: `ServerCreationStage`

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> preparing: createServer
    preparing --> resolving: folder created
    resolving --> downloading: version found
    downloading --> finishing: jar downloaded
    finishing --> idle: metadata written
    preparing --> idle: failed / cancelled
    resolving --> idle: failed / cancelled
    downloading --> idle: failed / cancelled
```

- `isCreatingServer` is `creationStage.isActive`.
- Each stage's `label` is shown on the download card ("Finding the server download…"). While downloading, the jar's file name is shown instead.
- **Cancelling** sets a flag that is checked between stages and on every download progress callback. The partly created folder is then deleted.
- Only one creation runs at a time. The dashboard disables server actions while one is running.

---

## 3. Google Drive sync: `SyncActivity`

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> uploading: syncWorldToGoogleDrive
    idle --> downloading: downloadAndSyncWorldFromGoogleDrive
    uploading --> idle
    downloading --> idle
```

- `isSyncing` is `syncActivity.isActive`. A second sync request while one runs returns "Sync already in progress."
- **Upload** is refused while the server is `starting`, `stopping` or `restarting`, because the world is being written without the `save-off` guard. While `running`, the upload pauses autosave around the zip.
- **Download** stops the server first (if active) and waits for the runtime to go idle, then replaces the world through `ServerStorageService.replaceWorld`.
- The server and Drive pages still keep their own animation flags (`_isLocalSyncing`, `_activeSyncMode`). They are presentation only. Use `syncActivity` for decisions.

---

## 4. Server monitor

`ServerMonitor` (`lib/Services/Server/server_monitor.dart`), owned by `ServerManagerService`:

| Field | Meaning |
|---|---|
| `isActive` | The monitor is running |
| `mode` / `activeMode` | Requested mode (`push`, `poll`, `manual` in tests) and the one in use. Push drops to poll if the event stream fails. |
| `serverPath` | Server being watched |
| `_subscription` | The event stream subscription (push) |
| `_timer`, `_tickInFlight`, `_tickCount` | Poll mode: periodic timer, overlap guard, even ticks refresh status |

It starts when a server enters an active phase or is found active on launch, and stops when the runtime reports a non-active state or a channel error occurs. See [ARCHITECTURE.md](ARCHITECTURE.md#the-server-monitor).

---

## 5. Server list loading

The dashboard decides what to show from three values, in this order:

1. `isLoadingServers`: spinner
2. `loadErrorMessage != null`: error screen with Retry and Grant storage access
3. `servers.isEmpty`: "No servers yet"
4. otherwise: the list

It is small enough that an enum would add little. Keep the order above if you change it.

---

## 6. Screen-local flags

Pages keep short-lived flags such as `_isLoading`, `_isSaving`, `_isSending`, `_isBusy` and `_isSharing`. Each covers one async call on one screen and is reset in a `finally`. They are deliberately **not** promoted to shared state machines. If a flag starts being read by another screen, or decides whether an action is allowed, move it into the service as a typed state.

---

## Changing a state machine

1. Change the enum in `lib/Models/server_phase.dart`: the values, labels, guards and `allowedNext`.
2. Add or adjust tests in `test/unit/server_phase_test.dart` (rules) and `test/unit/server_manager_service_test.dart` (behaviour).
3. Update the diagram and tables on this page.
4. Run `flutter test`. The transition tests check that every guarded action leads somewhere allowed and every active phase can fail.
