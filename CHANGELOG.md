# Changelog

## Unreleased

### 1.0.3 candidate (build 4)

- Updated the Start and Stop controls, status indicators, online player display and terminal.
- Added a licenses page and improved large-text layouts and screen-reader status announcements.
- Added Hindi translations for the dashboard, server controls, navigation and Settings introduction. Some screens still use English.
- Standard and FOSS now use lowercase Dart package paths.

## 1.0.2 (2026-12-22)

### Highlights
- Protect world imports, regeneration and backups from overlapping server starts. Roll back regeneration if the new seed cannot be saved.
- Require server confirmation for Drive save commands and verify shutdown before restoring a backup.
- Package ARM64 runtimes, unpack Java 8 JARs in advance and supply Java 25’s C++ library from the Android NDK.
- Hide unavailable Drive actions in FOSS. Build FOSS in isolation and check both editions before publishing.

Full details for every item are in [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md).

### Changed
- Redesigned the first-server dashboard, server cards, and Settings overview. Server controls use official Material 3 Expressive springs and respect reduced motion.
- Replaced remaining hardcoded animation curves (`Curves.*` / `Cubic`) across components and pages with Google's Material 3 Expressive spatial and effects spring curves via `ExpressiveMotion`.
- Updated release CI to Flutter 3.50.3 and Android tooling to Gradle 9.5.0, AGP 9.3.1, and Kotlin 2.4.20.
- **Live console and status are pushed from the phone's runtime** instead of being asked for twice a second, which means less battery use and faster updates. If push isn't available, the app falls back to polling.
- **Each server's settings (Drive link, auto-sync, Discord webhook, known players) are now saved in its own folder** as `bifrost_settings.json`, so they move and get deleted with the server. Existing settings are moved over automatically.
- Updated `archive` (4.x) and Google Sign-In (`google_sign_in` 7.x).
- `ServerManagerService` and the Settings page were split into smaller pieces (`ServerMonitor`, `ServerCreator`, `DriveSyncCoordinator`, and the settings sections in `lib/pages/bifrost_setting_page/`).

### Fixed: this round
- **Moving the servers folder** stored each server's root as `…/server/.`, which could make the moved server hard to find.
- The analyzer is clean again (an unreachable error handler and some unused imports).

### Security
- **World zips can no longer write outside the world folder.** A crafted world shared through Google Drive could previously place files anywhere the app could reach ("zip slip").

### Fixed: data safety
- **Restoring a world from Google Drive can no longer delete your world.** The download is unpacked and checked first. The current world is backed up, and only then replaced. Any failure leaves it untouched.
- **A damaged whitelist/ops/ban file is no longer wiped** when adding a player. You get an error instead.
- **Uploading a server that was never started no longer replaces your Drive backup with an empty world.**
- **Deleting a server now removes its saved settings**, so a new server with the same name doesn't take over the old one's Drive backup or Discord webhook.
- **Importing a world from a folder** is now all-or-nothing.

### Fixed: features that didn't work
- **Google Drive restores now load the right world.** Backups were stored one folder too deep, so the server ignored them and made a new world. Existing backups restore correctly too.
- **Whitelist, op and ban changes made while the server is stopped now take effect.** Players now get a real UUID, which Minecraft requires.
- **Minecraft 1.17 servers start.** They were launched on Java 8; they now use Java 17. Old Paper (1.16 and earlier) now uses Java 8 instead of 21.
- **Server status stays up to date on every screen**, and the Discord "server stopped" message fires.
- **Google Drive auto-sync triggers** after 5 minutes of play.
- **Downloading a world from Drive while the server is running works.**
- **Reopening the app reconnects to a server that is still running.**
- **Drive sync recovers** if its backup file was deleted on Drive, instead of failing every time.

### Fixed: later rounds
- **A running server can no longer be deleted.** The Delete button was enabled on running servers.
- **A brief network drop no longer erases a server's Google Drive link** (which could break sharing).
- **Starting a server that is already running** (for example from the notification) is refused with an explanation.
- **Drive upload waits** while a server is starting or stopping.
- **No status flicker** in the middle of a restart.
- Server settings no longer show success messages as errors.

### Added
- **Light mode** with a Dark / Light / System setting (Dark stays the default), and a **Material You** theme that uses your wallpaper colours.
- **Terminal:** copy log, colour-coded warnings and errors, filter, command history, quick-command chips, jump to latest.
- **Moving servers** when you change the servers folder, keeping their worlds and settings.
- **Share permission choice:** friends can view only, or sync changes back.
- A real **error screen** when servers can't be loaded, with Retry and Grant storage access.
- A **confirmation before generating a new world**, and success messages that say where the backup was saved.
- **Download card steps** while creating a server ("Finding the server download…", "Downloading…", "Finishing up…").
- Wide-screen layout: content stays at a readable width on tablets and in landscape.
- Pull-to-refresh on the server and player lists.
- **Activity log** on each server's dashboard: status changes, refused or failed actions, Drive syncs, and Discord webhook failures.
- Servers keep their settings when their folder is renamed or moved, even outside Bifrost (stable server ids).
- Larger touch targets for the round action buttons.

### Changed
- Only one server can run at a time; starting a second one explains why it can't.
- **Back** from Terminal, Players, World or Settings returns to that server's dashboard.
- Android's system **"Remove animations"** setting is respected.
- Status chips are announced to screen readers as "Status: …".
- Player list file edits wait until the server is fully stopped.
- The RAM slider leaves room for Android (for example, at most 2.5 GB on a 4 GB phone), so servers aren't killed for using too much memory.
- Line breaks in server settings are turned into spaces.
- Players page result messages no longer vanish, and leaving a screen mid-action no longer throws errors.

### Internal
- Explicit state machines: `ServerPhase` (server lifecycle, with guards and a transition table), `ServerCreationStage` and `SyncActivity`. See `docs/STATE_MACHINES.md`.
- Actions return `ActionResult` instead of `String?`.
- `ServerStorageService` split into `ServerPropertiesStore`, `WorldStore` and `PlayerListStore`; large pages split into `part` files.
- `AGENTS.md` / `CLAUDE.md` for coding agents; `tests.yml` CI workflow; widget tests.
- New dependency: `dynamic_color` (Material You).
- `ServerManagerService` was split into focused parts under `lib/services/server/`, with a single server monitor and injectable dependencies.
- New: `ServerStorageService.replaceWorld`, `PlayerUuidResolver`, `ServerPreferences.clearServer`, `DeviceService.maxServerRamMb`.
- `crypto` is now a direct dependency (it was already in the lock file).
- Unit tests in `test/unit/`; developer docs in `docs/`.

## 1.0.1
- See the [GitHub release](https://github.com/GopikChenth/Bifrost/releases/tag/v1.0.1).
