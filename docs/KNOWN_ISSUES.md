# Known issues

Findings from the November 2026 code review and the December 2026 release review.

- [How to read this](#how-to-read-this)
- [Summary](#summary)
- [Fixed](#fixed)
- [Open](#open)
- [Not reviewed](#not-reviewed)

---

## How to read this

**Severity**
| Level | Meaning |
|---|---|
| 🔴 Critical | Security hole, or players can lose a world |
| 🟠 High | A main feature doesn't work |
| 🟡 Medium | Wrong behaviour in some situations, or a hidden trap |
| ⚪ Low | Minor bug, rough edge or maintenance cost |

**Status:** ✅ fixed in this change · 📝 open (documented, not fixed yet)

For 1.0.3+4, Standard and FOSS both passed Flutter 3.50.3 analysis and all 134 tests. The [device checklist](DEVELOPMENT.md#manual-test-checklist-before-a-release) remains open.

---

## Summary

| # | Problem | Severity | Status |
|---|---|---|---|
| 1 | Shared world zips could write files anywhere on the phone (zip slip) | 🔴 | ✅ |
| 2 | Restoring from Google Drive could delete the world | 🔴 | ✅ |
| 3 | Malformed whitelist/ops/ban file was overwritten on add | 🔴 | ✅ |
| 4 | Drive restore put the world one folder too deep, so the server made a new world | 🟠 | ✅ |
| 5 | Whitelist/op/ban added while stopped had no effect (empty UUID) | 🟠 | ✅ |
| 6 | Vanilla 1.17 couldn't start (launched on Java 8) | 🟠 | ✅ |
| 7 | Server status went stale when its page wasn't open | 🟠 | ✅ |
| 8 | Google Drive auto-sync almost never ran | 🟠 | ✅ |
| 9 | Drive download while the server was running always failed | 🟠 | ✅ |
| 10 | Large world restores could run out of memory | 🟡 | ✅ |
| 11 | Paper 1.16 and older was launched on Java 21 | 🟡 | ✅ |
| 12 | Deleted server's settings were inherited by a new server with the same name | 🟡 | ✅ |
| 13 | A stale Drive file ID made every later upload fail | 🟡 | ✅ |
| 14 | Starting a second server while one ran was allowed | 🟡 | ✅ |
| 15 | Player list edits while starting/stopping were lost | 🟡 | ✅ |
| 16 | RAM slider allowed all of the phone's RAM | 🟡 | ✅ |
| 17 | `level-name` could point outside the server folder, which is then deleted | 🟡 | ✅ |
| 18 | Importing a world from a folder could leave it half-copied | 🟡 | ✅ |
| 19 | Uploading a never-started world replaced a real backup with an empty one | 🟡 | ✅ |
| 20 | Reopening the app showed a running server as Offline | 🟡 | ✅ |
| 21 | Line breaks in a setting could inject extra `server.properties` lines | ⚪ | ✅ |
| 22 | `setState` after leaving a screen (several pages) | ⚪ | ✅ |
| 23 | Players page messages disappeared immediately | ⚪ | ✅ |
| 24 | Changing the servers folder hides existing servers and orphans their settings | 🟡 | ✅ |
| 25 | Per-server settings are keyed by folder path | ⚪ | ✅ |
| 26 | Shared Drive worlds give friends write access | ⚪ | ✅ |
| 27 | Server names that differ only in punctuation share one Drive file name | ⚪ | ✅ |
| 28 | Several pages are 900–1,250 lines long | ⚪ | ✅ |
| 29 | Actions report results as `String?` messages | ⚪ | ✅ |
| 30 | `ServerStorageService` does too much (≈1,400 lines) | ⚪ | ✅ |
| 31 | Some pages still read SharedPreferences keys directly | ⚪ | ✅ |
| 32 | Status and console are polled instead of pushed | ⚪ | ✅ |
| 33 | Flutter tests and analysis are missing from CI | ⚪ | ✅ |
| 34 | `lib/` folders used PascalCase | ⚪ | ✅ |
| 35 | Fixes haven't been run on a device yet | 🟡 | 📝 |
| 36 | Server-list load errors are hidden behind "No servers yet" | 🟡 | ✅ |
| 37 | "Regenerate world" runs without confirmation | 🟡 | ✅ |
| 38 | A running server could be deleted from the home screen | 🔴 | ✅ |
| 39 | A brief network drop erased a server's Drive link | 🟠 | ✅ |
| 40 | An already-running server could be started again (e.g. from the notification) | 🟡 | ✅ |
| 41 | Drive upload allowed while the server was starting or stopping | 🟡 | ✅ |
| 42 | Status flickered back to "Running" in the middle of a restart | ⚪ | ✅ |
| 43 | Server settings showed success messages in the error slot | ⚪ | ✅ |
| 44 | Raw exception text shown to users | ⚪ | ✅ |
| 45 | Terminal: no copy, history, colours or filter | ⚪ | ✅ |
| 46 | Back from a server section skipped the server dashboard | ⚪ | ✅ |
| 47 | Dark mode only; no Material You; stretched layout on tablets | ⚪ | ✅ |
| 48 | Partial Hindi localisation | ⚪ | 📝 |
| 49 | Custom expressive buttons may be under 48 dp tall | ⚪ | ✅ |
| 50 | Moving the servers folder stored the server root as `…/server/.` | 🟡 | ✅ |
| 51 | Unreachable `catch` for Paper download errors in the new-server window | ⚪ | ✅ |
| 52 | `archive` 3.x and `google_sign_in` 6.x were out of date | ⚪ | ✅ |
| 53 | Per-server settings lived in SharedPreferences, apart from the server | ⚪ | ✅ |
| 54 | `ServerManagerService` was ≈1,500 lines | ⚪ | ✅ partly |
| 55 | Drive restore can proceed while the JVM is running | 🔴 | ✅ |
| 56 | World operations can overlap launch or use stale state | 🔴 | ✅ |
| 57 | Regeneration can leave the live world missing on failure | 🟠 | ✅ |
| 58 | Drive upload ignores failed save commands | 🔴 | ✅ |
| 59 | Fresh FOSS installs cannot prepare Java 8 | 🟠 | ✅ |
| 60 | Local FOSS script removes Standard libraries | 🟠 | ✅ |
| 61 | FOSS presents unavailable Drive actions | 🟡 | ✅ |
| 62 | APK architectures exceed bundled runtime support | 🟠 | ✅ |
| 63 | Local Standard signer differs from Android OAuth configuration | 🟠 | 📝 |
| 64 | Clean builds lack RuntimeEventStreamer.kt | 🟠 | ✅ |
| 65 | FOSS excluded the C++ runtime required by Java 25 | 🟠 | ✅ |
| 66 | Start could highlight during shutdown | ⚪ | ✅ |
| 67 | Built-in Kotlin migration and Android release lint | 🟡 | 📝 |
---

## Fixed

### 1. Zip slip in world restore 🔴
**Where:** `lib/utils/zip_utility.dart`
**Problem:** Unzipping built each output path as `destination/<entry name>` without checking it. A zip entry called `../../Download/x.apk` would be written outside the world folder. With "All files access" granted, that reaches all of shared storage. World zips come from Google Drive and can be shared by other people.
**Fix:** Extraction now uses the archive package's `extractFileToDisk`, which skips any entry (or symlink) that would land outside the destination.

### 2. Drive restore could delete the world 🔴
**Where:** `ServerManagerService.downloadAndSyncWorldFromGoogleDrive`
**Problem:** The restore backed up the world, deleted it, then unzipped the download. The backup call never threw (it returns an error message instead), so a failed backup went unnoticed. If unzipping then failed (corrupt or partial download, full disk), the world was gone with no backup.
**Fix:** New `ServerStorageService.replaceWorld`:
1. Unzips into a staging folder.
2. Checks it contains `level.dat`.
3. Backs up the current world, and stops if that fails.
4. Swaps the folders with renames.

If anything fails, the current world stays in place. `importWorldFromDirectory` uses it too (#18).

### 3. Malformed player list overwritten 🔴
**Where:** `ServerStorageService.addPlayerAccessEntryOffline`
**Problem:** If `whitelist.json`, `ops.json` or a ban file couldn't be parsed, adding a player started from an empty list and saved it, which wiped every other entry.
**Fix:** An unreadable file now raises "*file* is not valid JSON, so it was left unchanged". Removing entries works the same way, and write errors are reported instead of crashing.

### 4. Restored world nested one folder too deep 🟠
**Where:** `lib/utils/zip_utility.dart`
**Problem:** `ZipFileEncoder.addDirectory` defaults to `includeDirName: true` (checked in archive 3.6.1), so uploads stored `world/level.dat`. Restoring unzipped that *into* the world folder, giving `world/world/level.dat`. The server found no world and generated a new one, so the restore looked like it had lost the world.
**Fix:** New uploads are flat (`includeDirName: false`). `replaceWorld` also accepts the old wrapped layout, so backups already on Drive restore correctly.

### 5. Offline whitelist/op/ban entries ignored 🟠
**Where:** `ServerStorageService.addPlayerAccessEntryOffline`, `ServerManagerService.addPlayerAccessEntryOffline`
**Problem:** With the server stopped, entries were written with `"uuid": ""`. Minecraft skips list entries without a valid UUID, so those players were never actually whitelisted, opped or banned.
**Fix:** A real UUID is now resolved first, from three sources in order:
1. A UUID this server has already seen (`usercache.json`, player data, or console history).
2. For `online-mode=true`, a lookup through Mojang's API, which also corrects the name's capitalisation.
3. For `online-mode=false`, the same offline UUID the server computes (`OfflinePlayer:<name>`).

See `lib/services/server/player_uuid_resolver.dart`. Names that aren't valid Minecraft names are rejected. While the server runs, the page still sends console commands.

### 6. Vanilla 1.17 launched on Java 8 🟠
**Where:** `JavaRuntimeResolver`
**Problem:** The rule was "Java 17 from 1.18", so 1.17.x got Java 8. The 1.17 server jar needs Java 16 or newer, so it couldn't start.
**Fix:** 1.17 now uses Java 17. Tested.

### 7. Stale status when the page wasn't open 🟠
**Where:** `ServerManagerService`, `ServerPage`, `TerminalPage`
**Problem:** The service's own poller stopped as soon as the server was running. After that, updates only came from timers inside `ServerPage` and `TerminalPage`. On the home screen, a crash or stop went unnoticed and the Discord "stopped" message never fired.
**Fix:** One monitor in the service runs while any server is up. The page timers are gone.

### 8. Auto-sync almost never ran 🟠
**Where:** `ServerManagerService`
**Problem:** Playtime only counted inside the poller that stopped once the server was running, so the 5-minute auto-sync rarely triggered.
**Fix:** Playtime now counts in the monitor (#7).

### 9. Drive download while running always failed 🟠
**Where:** `ServerManagerService.downloadAndSyncWorldFromGoogleDrive`
**Problem:** It waited for an unchanging copy of the server object to stop being online, then always gave up with "Could not stop server automatically".
**Fix:** It now waits for the native runtime to report the server idle.

### 10. Out of memory on large restores 🟡
**Where:** `lib/utils/zip_utility.dart`
**Problem:** The whole zip was read into memory before extracting. A world of a few hundred MB could crash the app on a phone.
**Fix:** Extraction streams from disk (same change as #1).

### 11. Old Paper launched on Java 21 🟡
**Where:** `JavaRuntimeResolver`
**Problem:** Every Paper version below 26.1 got Java 21. Paper 1.16 and older targets Java 8 and may not start on 21.
**Fix:** Paper up to 1.16 uses Java 8, and 1.17 uses Java 17. Paper 1.18 to 26.0 stays on Java 21, unchanged.

### 12. Deleted server's settings inherited 🟡
**Where:** `ServerManagerService.deleteServer`, `ServerPreferences.clearServer`
**Problem:** Deleting a server left its settings in SharedPreferences: Drive file ID, auto-sync, Discord webhook and known players. Folder names come from the server name, so a new server with the same name got the same path and inherited them. Its first Drive sync then overwrote the deleted server's backup.
**Fix:** Deleting a server now removes every setting keyed by its path.

### 13. Stale Drive file ID 🟡
**Where:** `GoogleDriveSyncService.uploadWorldSyncFile`
**Problem:** Uploads always tried the remembered file ID. If that file was deleted on Drive, every upload failed from then on.
**Fix:** On "not found" (404) it falls back to finding the user's own sync file by name, then to creating a new one. Other errors, such as rate limits, are still reported. This is in the standard build only; the FOSS stub is unchanged.

### 14. Two servers at once 🟡
**Where:** `ServerManagerService.startServer`
**Problem:** The native runtime runs one server at a time, but the app let you start another while one was running. The result was unpredictable status, and Stop acted on the wrong server.
**Fix:** Starting is refused with "Stop *name* first. Bifrost runs one server at a time."

### 15. Player list edits lost while starting or stopping 🟡
**Where:** players page, `ServerManagerService`
**Problem:** The page only checked "is online". While the server was starting or stopping, it edited the JSON files directly, and the server overwrote them.
**Fix:** File edits now require a fully stopped server, with a clear message otherwise.

### 16. RAM slider allowed all of the phone's RAM 🟡
**Where:** `AddServerWindow`, `DeviceService.maxServerRamMb`
**Problem:** The slider went up to the phone's total RAM, rounded up. A heap that size gets killed by Android's low-memory killer.
**Fix:** The maximum is now the smaller of 75% of RAM and RAM minus 1.5 GB, for example 2.5 GB on a 4 GB phone or 6 GB on an 8 GB phone. Existing servers are unchanged.

### 17. `level-name` outside the server folder 🟡
**Where:** `ServerStorageService.resolveWorldDirectoryPath`
**Problem:** The world path came straight from `level-name`. A value like `../../something` pointed outside the server, and regenerate, import and restore delete that folder.
**Fix:** Such values are rejected with an explanation.

### 18. Half-copied world imports 🟡
**Where:** `ServerStorageService.importWorldFromDirectory`
**Problem:** It deleted the world, then copied the new one in. A failed copy left a partial world.
**Fix:** It now uses `replaceWorld` (#2), and rejects importing the world folder into itself.

### 19. Empty world uploaded over a real backup 🟡
**Where:** `ServerManagerService.syncWorldToGoogleDrive`
**Problem:** The check was "does the world folder exist", but that folder is created empty when the server is made. Syncing a never-started server uploaded an empty world over the existing Drive file.
**Fix:** It now requires `level.dat`.

### 20. Running server shown as Offline after reopening 🟡
**Where:** `ServerManagerService.loadStoredServers`
**Problem:** After the app was closed and reopened while the foreground service kept a server running, the server showed as Offline.
**Fix:** On launch the app asks the runtime and re-attaches.

### 21. Line breaks in settings ⚪
**Where:** `ServerStorageService.updateServerProperty`
**Problem:** A value containing a line break (for example a pasted MOTD) was written as extra lines, which could silently set other properties.
**Fix:** Line breaks are replaced with spaces, and invalid keys are rejected.

### 22. `setState` after leaving a screen ⚪
**Where:** players page, Drive sync page, world page, server card
**Problem:** Results arriving after the user left the screen called `setState` or showed a snackbar on a disposed widget, which throws.
**Fix:** Added `mounted` / `context.mounted` checks.

### 23. Players page messages vanished ⚪
**Where:** players page
**Problem:** After an add or remove, the list reload cleared the result message straight away.
**Fix:** The reload keeps the message.

---

### 24. Changing the servers folder hid servers 🟡
**Where:** Settings → server folder, `ServerManagerService.moveServersFrom`, `ServerStorageService.moveServerFolder`
**Problem:** Changing the folder only changed where Bifrost looked. Existing servers vanished from the list.
**Fix:** If the old folder still contains servers, Bifrost offers to move them.
- The folder is renamed, or copied then deleted if it's on another storage.
- The absolute paths stored in `bifrost_server.json` (including the jar path used to launch) are rewritten.
- All saved settings follow the server.
- Moving is refused while a server is running.

### 25. Settings keyed by folder path ⚪
**Fix:** Every server has a random `id` in `bifrost_server.json`. Existing servers get one on first launch, and copied folders with a duplicate id get a new one.
- `ServerKeys` maps each folder path to `sid:<id>`, and every settings key builder uses it (`ServerPreferences`, Discord keys in `SettingsRepository`).
- Values saved under the old path-based keys are migrated once on load (`adoptStableKeys`).
- Renaming or moving a folder, even with a file manager, keeps its settings.
- Callers still pass paths.

### 26. Shared worlds gave friends write access ⚪
**Fix:** The share card has a "Friend can sync changes back" switch (on: `writer`; off: `reader`/view only). The list of people shows each person's access.

### 27. Drive file name collisions ⚪
**Fix:** When an upload falls back to finding the Drive file by name, it now picks the file whose Bifrost metadata names this exact server. It only reuses an old metadata-less file if there's exactly one. Otherwise it creates a new file rather than overwriting another server's backup.

### 28. Very large pages ⚪ (partly)
**Fix:** The server, Drive sync, world, players and server-settings pages had their widgets moved into `part` files next to them. `server_page.dart` went from 1,250 to about 540 lines.
`bifrost_setting_page.dart` went from 1,008 to about 390 lines: its four sections are widgets in `lib/pages/bifrost_setting_page/`. They still read the page's state (passed as `state`) rather than owning their own.

### 29. `String?` results ⚪
**Fix:** Every action returns `ActionResult` (`ActionSuccess` / `ActionFailure`), and `showActionResult` shows failures in error colours.

### 30. `ServerStorageService` too big ⚪
**Fix:** It is now a facade over `ServerPropertiesStore`, `WorldStore` and `PlayerListStore` (`lib/services/storage/`), with the same public API.

### 31. Direct SharedPreferences access in pages ⚪
**Fix:** All Drive settings go through `ServerPreferences` (`loadDriveLink`, `saveDriveLink`, `clearDriveLink`, `setAutoSyncEnabled` and the rest).

### 36 & 37. Load errors and regenerate confirmation 🟡
**Fix:** The home screen shows a real error state with Retry and Grant storage access. "Generate new world" asks first and says where the backup goes.

### 38. Deleting a running server 🔴
**Where:** `server_card.dart`, `ServerManagerService.deleteServer`
**Problem:** The card's Delete button only checked `isBusy`, which is false while running, so one tap deleted a live server's folder.
**Fix:** Delete requires `ServerPhase.canChangeFiles` (fully stopped), in the card and in the service.

### 39. Drive link erased on a network blip 🟠
**Where:** `GoogleDriveSyncService.getSyncFileById`, server page
**Problem:** Any error, including no network, returned null, which the page read as "file deleted" and wiped the stored link. For a shared world, the next sync then made a separate copy, breaking the share.
**Fix:** Only a 404 or a trashed file counts as deleted. Other errors are retried on the next visit.

### 40–42. Lifecycle guards ⚪–🟡
**Fix:** The server lifecycle is now an explicit state machine (`ServerPhase`). Start, stop, restart, delete, file edits and Drive upload check its guards. A restart ignores late "running" reports from the old process. See [STATE_MACHINES.md](STATE_MACHINES.md).

### 49. Tap target size ⚪
**Fix:** `MaterialExpressiveButton` keeps its visible size, but is centred in a 48 × 48 dp box whose margin also triggers it, as Material's own buttons do.

### 43–47. UI fixes ⚪
- **Error slot:** server settings only show failures in the error slot.
- **Readable errors:** `describeError` everywhere.
- **Terminal:** copy log, colours by level, filter, history, quick commands, jump to latest.
- **Back navigation:** returns to the server dashboard.
- **Theming and layout:** light and System modes (default stays Dark), a Material You theme, and centred content on wide screens.
- **Large text and recovery:** World and Players tiles reflow as text grows. World actions, player-list loading, and Drive sign-in, loading and sync show inline errors with Retry. Widget tests cover selected screens at 200% and common theme text pairs at 4.5:1. See [UI_REVIEW.md](UI_REVIEW.md#2-accessibility).

### 32. Polling instead of push ⚪
**Problem:** The monitor made two platform-channel calls every second while a server ran, even when nothing had changed.
**Fix:** New EventChannel `bifrost/local_runtime/events` (`RuntimeEventStreamer.kt`). It reads the console buffer in-process and pushes console and status events only on change (status at least every 2 s for memory). The monitor moved into `ServerMonitor` and falls back to polling if the stream fails. Playtime now uses the real time between status reports.

### 50. Server root stored as `…/server/.` after a move 🟡
**Where:** `ServerStorageService._rewriteMetadataPaths`
**Problem:** When moving servers to a new folder, the server's own root path was rewritten as `path.join(to, path.relative(from, from: from))`, which is `to/.`. Paths are compared as strings, so lookups by path could miss the moved server. The unit test for moving caught it.
**Fix:** A path equal to the old root becomes exactly the new root.

### 51. Unreachable catch clause ⚪
**Where:** `add_server_window.dart`
**Problem:** `PaperJarDownloadException` is an alias of `ServerJarDownloadException`, which `OfficialServerDownloadException` already caught, so the second handler could never run.
**Fix:** Removed. The analyzer is clean.

### 52. Dependency upgrades ⚪
**Fix:** `archive` 4.x (zip code unchanged), `google_sign_in` 7.x and `extension_google_sign_in_as_googleapis_auth` 3.x. google_sign_in 7 changed a lot: `GoogleSignIn.instance.initialize(serverClientId:)` once, `authenticate()` / `attemptLightweightAuthentication()`, and a separate authorization step for the Drive scopes. It no longer tracks the current user, so `GoogleDriveSyncService` does. Its public API is unchanged, so the FOSS stub still matches. The server client ID is the OAuth "web" client from `google-services.json`.

### 53. Per-server settings in SharedPreferences ⚪
**Fix:** They now live in `<server folder>/bifrost_settings.json` (`ServerSettingsFile`). Existing values are migrated on load. See [ARCHITECTURE.md](ARCHITECTURE.md#persistence).

### 54. Large `ServerManagerService` ⚪ (partly)
**Fix:** The monitor (`ServerMonitor`), server creation (`ServerCreator`, a `ChangeNotifier`) and Drive sync (`DriveSyncCoordinator`, a `ChangeNotifier`) were moved out. The service went from about 1,500 to about 1,200 lines, and its public API is unchanged.
**Still open:** Lifecycle, files/worlds and player lists are still in the service. A later step could make `ServerSession` a `ChangeNotifier`, so the terminal only rebuilds for its own server's console.

---

### 33. Missing CI checks ⚪
The release workflow now runs analysis, tests and verification builds with debug signing in separate Standard and FOSS jobs before publishing. It also checks Java 8, the packaged architectures and the Java 25 runtime library.

### 55. Restore could proceed while running 🔴
Drive restore checks the stop result, requires an explicit native exit state and rechecks the target immediately before replacing its world. Restart also rejects a still-running JVM.

### 56. World changes and server starts could overlap 🔴
World operations reserve the server path through cleanup. Launch reserves the starting phase before awaiting preferences. Import, regeneration, backup and deletion check current state and native activity. Tests cover simultaneous launches, stale state and failed operations.

### 57. Regeneration could leave the world missing 🟠
Regeneration now uses the world replacement transaction. The original folder is retained until the seed file commits by rename. If updating the seed fails, the original world is restored.

### 58. Drive uploads ignored save failures 🔴
Online snapshots wait for new console acknowledgements from the JVM after save-off, save-all flush and save-on. Cleanup attempts save-on even after an error. Missing confirmations stop the upload. Check log messages with the supported server versions on a phone.

### 59. FOSS Java 8 preparation failed 🟠
The Java 8 archive now includes all 20 unpacked JARs. The installer no longer runs unpack200. Test with an empty runtime cache on a phone.

### 60. FOSS script altered the Standard checkout 🟠
The Windows script isolates source and dependency changes in a temporary copy, checks Flutter exit codes and inspects native APK entries before copying the output.

### 61. FOSS offered unavailable Drive actions 🟡
Both Drive services expose availability. World and Settings omit Drive controls in FOSS, and the server dashboard skips cached sharing information. The widget suite checks the World page in both editions.

### 62. Unsupported architectures were advertised 🟠
Both build recipes target ARM64. Gradle filters the native code bundled by plugins, and CI verifies the packaged ABIs.

### 64. Missing runtime event source 🟠
The root-only `/ArcadeLabs/` ignore rule allows Git to include `RuntimeEventStreamer.kt` on Windows. The Kotlin source is now in the index.

### 65. FOSS omitted Java 25’s C++ runtime 🟠
The Java 25 launcher depends on `libc++_shared.so`. Both editions now use the selected NDK's ARM64 library instead of the old checked-in JNI directory.

---

### 34. Folder naming ⚪
Dart folders, package imports and FOSS build recipes now use lowercase paths. Both builds were checked from isolated copies.

## Open

### 63. Standard signer and Android OAuth configuration 🟠
The local 1.0.3+4 Standard release APK passed signature verification. Its SHA-1 differs from the sole Android client in `google-services.json`. The Android client matches the local debug key. The web client ID matches. Verify the distribution signer's package and fingerprint in Google Cloud, refresh the configuration and test Drive with a signed release. The live registration and CI signer have not been checked.

### 35. Changes not yet run on a device 🟡
Check the push monitor (#32), Standard Google sign-in after the google_sign_in 7 upgrade (#52), and the settings migration (#53) on an install that has old data. Test each runtime on a fresh arm64 installation of each variant.
**To do:** the manual checklist in [DEVELOPMENT.md](DEVELOPMENT.md#manual-test-checklist-before-a-release).

### 48. Localisation ⚪
The system locale selects English or Hindi. The dashboard, server controls, status announcements, navigation drawer and Settings introduction use ARB messages in `lib/l10n`. Other screens and service errors still need translation. Run `flutter gen-l10n` after changing messages.

### 67. Built-in Kotlin migration 🟡
Both 1.0.3 candidates built with Kotlin Gradle Plugin 2.4.20 and AGP 9.3.1. Both built-in Kotlin trials failed during configuration of device_info_plus 12.4.0. Check compatibility of file_picker, shared_preferences_android and url_launcher_android before enabling built-in Kotlin. Android release lint remains disabled due to the existing lint crash. Restore it after validating a compatible toolchain.

## Not reviewed

- **Kotlin and C** (`android/app/src/main/kotlin`, `cpp/`): the release review covered runtime packaging and lifecycle paths. A full native code audit remains open.
- **Every widget's layout:** UI quality is covered separately in [UI_REVIEW.md](UI_REVIEW.md).
