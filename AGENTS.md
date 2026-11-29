# AGENTS.md

Guidance for coding agents (and humans) working in this repository. Read this first, then the linked docs for detail.

## What this is

Bifrost is a Flutter app that runs a Minecraft Java server on an Android phone. Dart UI and services live in `lib/`. A native JVM launcher (Kotlin + C) lives in `android/app/src/main/`. Start with [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Commands

```bash
flutter pub get
flutter analyze        # must be clean
flutter test           # test/unit (logic) and test/widget (UI pieces)
flutter build apk --release
```

The JVM, foreground service and storage only work on an arm64 Android device. Unit tests use fakes and run anywhere.

## Invariants: don't break these

1. **Server state goes through `ServerPhase`** (`lib/Models/server_phase.dart`). Only `ServerManagerService._updateServer` changes a phase. Check guards (`canStart`, `canStop`, `canRestart`, `canChangeFiles`) before acting. Never add a flag that duplicates the phase. → [docs/STATE_MACHINES.md](docs/STATE_MACHINES.md)
2. **Actions return `ActionResult`** (`ActionSuccess` / `ActionFailure`), not `String?`. Show them with `showActionResult(context, result)`.
3. **Pages don't touch platform channels, SharedPreferences keys or timers.** Use the Dart service wrappers, `ServerPreferences`, and the service's monitor.
4. **World folders are replaced only through `ServerStorageService.replaceWorld`.** It stages, validates, backs up and swaps. Never delete a world folder and then write a new one.
5. **FOSS parity:** `lib/Services/google_drive_sync_service_foss.dart` must have the same public API as `google_drive_sync_service.dart`. → [docs/BUILD_AND_RELEASE.md](docs/BUILD_AND_RELEASE.md)
6. **Errors shown to users go through `describeError(error)`**, never `error.toString()`.
7. **Keep `pubspec.yaml`'s Windows (CRLF) line endings.**

## Where things go

See the table in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md#where-does-new-code-go). In short:
- pure logic: `lib/Services/Server/`, with a unit test
- disk access: `lib/Services/Storage/`
- per-server settings: `ServerPreferences`
- screens: `lib/Pages/`, with large widgets in `part` files next to the page

## Known issues

Everything found so far, with status: [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md). UI gaps: [docs/UI_REVIEW.md](docs/UI_REVIEW.md). Update them when you fix or find something.
