# Bifrost developer documentation

Bifrost is a Flutter app that runs a Minecraft Java Edition server on an Android phone. These docs are for people working on the code. For using the app, see the [main README](../README.md).

| Document | Read it when you want to… |
|---|---|
| [ARCHITECTURE.md](ARCHITECTURE.md) | Understand how the app fits together: layers, folders, state, the server monitor, key flows, storage |
| [NATIVE_RUNTIME.md](NATIVE_RUNTIME.md) | Understand how Java runs on Android: bundled runtimes, the C launcher, foreground service, platform channels |
| [Rune runtime blueprint](MOBILE_RUNTIME_BLUEPRINT.md) | Plan reproducible RuneJDK builds, faster restarts, recoverable updates, and device benchmarks |
| [DEVELOPMENT.md](DEVELOPMENT.md) | Add a feature, follow the conventions, write and run tests, see the roadmap |
| [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md) | Build the standard or FOSS APK, sign it, publish a release, keep F-Droid working |
| [STATE_MACHINES.md](STATE_MACHINES.md) | Understand the server lifecycle, creation and sync state machines, and their rules |
| [KNOWN_ISSUES.md](KNOWN_ISSUES.md) | See every known problem, how serious it is, and whether it's fixed |
| [UI_REVIEW.md](UI_REVIEW.md) | See how the UI rates and what it's missing |

## In one minute

```
Pages / Components  ──►  ServerManagerService  ──►  Storage · Jar providers · Preferences · Discord · Drive
   (Flutter UI)          (ChangeNotifier,             │
                          one per app)                ▼
                                               LocalRuntimeService ──MethodChannel──► Kotlin ──JNI──► C launcher ──fork──► JVM
```

- **One coordinator.** `ServerManagerService` owns the server list and all live state. Pages call it and rebuild when it notifies them.
- **Small, focused helpers.** Console parsing, Java version choice, state labels, preferences and notifications each live in their own file under `lib/Services/Server/`. The pure-Dart ones have unit tests.
- **One monitor.** While a server is up, the native side pushes console output and status changes over an EventChannel (with a polling fallback). Pages don't poll.
- **Real JVM.** The bundled OpenJDK (8/17/21/25) is started in a forked process through `JLI_Launch`, and a foreground service keeps it alive.
- **Two builds.** Standard (with Google Drive) and FOSS (Drive replaced by a stub), made from the same source.
