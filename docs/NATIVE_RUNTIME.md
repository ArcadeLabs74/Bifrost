# Native runtime (Android)

How Bifrost runs a real Java process on a phone. The code lives in `android/app/src/main/`.

> **Source note:** The C launcher and the Dart side of every channel were read directly when this document was written. The Kotlin descriptions come from the file names and from the channel calls they answer. Check the Kotlin itself before changing anything subtle.

- [Overview](#overview)
- [Bundled Java runtimes](#bundled-java-runtimes)
- [Choosing a Java version](#choosing-a-java-version)
- [Launching the JVM](#launching-the-jvm)
- [Foreground service and notification](#foreground-service-and-notification)
- [Platform channels](#platform-channels)
- [Permissions](#permissions)

---

## Overview

```mermaid
flowchart LR
    Dart[LocalRuntimeService<br/>Dart] -- "bifrost/local_runtime" --> MA[MainActivity.kt]
    MA --> LRM[LocalRuntimeManager.kt]
    LRM --> Cat[BundledRuntimeCatalog.kt]
    LRM --> Tar[TarXzExtractor.kt]
    LRM --> Bridge[LocalJvmBridge.kt]
    Bridge -- JNI launchJVM --> C[jre_launcher.c]
    C -- fork --> Child[(Child process:<br/>JLI_Launch → server.jar)]
    LRM --> FGS[ServerForegroundService.kt]
```

| File | Role |
|---|---|
| `kotlin/.../MainActivity.kt` | Flutter activity. Registers the method channels and sends calls to the managers below. |
| `kotlin/.../LocalRuntimeManager.kt` | Prepares runtimes, starts and stops the server, tracks its state, buffers console output, takes stdin commands, reports memory. |
| `kotlin/.../BundledRuntimeCatalog.kt` | Knows which Java versions are bundled and where their archives are. |
| `kotlin/.../TarXzExtractor.kt` | Unpacks the `.tar.xz` runtime archives on first use. |
| `kotlin/.../LocalJvmBridge.kt` | Declares the JNI function implemented in C. |
| `kotlin/.../RuntimeEventStreamer.kt` | Pushes console output and status changes over the `bifrost/local_runtime/events` EventChannel while Dart listens. |
| `kotlin/.../ServerForegroundService.kt` | Keeps the process alive in the background, with a notification that has Start/Stop buttons. |
| `kotlin/.../StorageAccessManager.kt` | "All files access" checks and requests. |
| `cpp/jre_launcher.c`, `utils.c` | Native launcher built as `libbifrost_jre_launcher.so` (see `cpp/CMakeLists.txt`). |

---

## Bundled Java runtimes

The OpenJDK runtimes ship inside the APK as assets:

```
assets/app_runtime/java/
├── jre8/   bin-arm64.tar.xz   universal.tar.xz   version
├── jre17/  …
├── jre21/  …
└── jre25/  …
```

The Java 8 universal archive includes ready-to-use JARs, including `lib/rt.jar`. Java 25 needs `libc++_shared.so`, which Gradle supplies from the selected NDK in both editions.

Each runtime is split into an architecture-specific part (`bin-arm64`) and a shared part (`universal`). On first use they are unpacked into app storage. `prepareBundledRuntimeHome` (and the "Test runtime" button, which calls `runJavaVersion`) checks the result: the home folder, the `release` file, `libjli`, `libjvm` and `modules`. These are the flags shown in `LocalRuntimeStatus`.

These archives make up most of the APK's size, and only **arm64-v8a** binaries are bundled.

See the [Rune runtime blueprint](MOBILE_RUNTIME_BLUEPRINT.md) for the RuneJRE 8 build plan, proposed startup and recovery improvements, and device benchmark matrix.

---

## Choosing a Java version

The choice is made in Dart, in `lib/Services/Server/java_runtime_resolver.dart`, and passed to the native side as `runtimeMajor`.

| Minecraft version | Vanilla | Paper |
|---|---|---|
| ≤ 1.16 | Java 8 | Java 8 |
| 1.17 | Java 17 (1.17 needs Java 16+) | Java 17 |
| 1.18 – 1.19 | Java 17 | Java 21 |
| 1.20 – 1.21 | Java 21 | Java 21 |
| 26.0 | Java 25 | Java 21 |
| 26.1+ | Java 25 | Java 25 |

Version strings are parsed by `MinecraftVersion.parse`: `1.21.4` → feature 21, minor 4; `26.1` → feature 26, minor 1. A string with no numbers falls back to feature 20 (Java 21).

Until November 2026, vanilla 1.17 was launched on Java 8 (it can't start there) and Paper 1.17 and older on Java 21. Both were fixed; see [KNOWN_ISSUES.md](KNOWN_ISSUES.md) #6 and #11. Any change here needs a matching test in `test/unit/java_runtime_resolver_test.dart`.

---

## Launching the JVM

`jre_launcher.c` exposes one JNI function, `Java_com_arcadelabs_bifrost_LocalJvmBridge_launchJVM`. In outline:

1. **Copy the arguments** (JVM options, classpath, `-jar server.jar`, …) so they stay valid across `fork()`.
2. **`fork()`.** The JVM runs in a child process. If Minecraft calls `exit()` or crashes, only the child dies. The app survives and reads the exit code with `waitpid()`.
3. **In the child:**
   - Turn off ARM heap pointer tagging (MTE/TBI). The JVM's native code strips the pointer's top byte, which otherwise causes `SIGABRT` on Android 12+.
   - Reset signal handlers and close file descriptors inherited from the app.
   - `dlopen` the runtime's core libraries. Java 8 and Java 9+ have different library layouts, so there are two lists.
   - `dlopen` `libjli.so` (from `lib/` or `lib/aarch64/jli/`), look up `JLI_Launch`, and call it. That is the same entry point the `java` command uses.
4. **In the parent:** wait for the child, then report its exit code. That code ends up in `LocalServerStatus.lastExitCode`.

Console output and stdin go between the child and `LocalRuntimeManager`. Dart reads output incrementally with `getServerConsoleOutput(lastTotalRead)`: the native side returns only the new text, the running byte total, and a `reset` flag when its buffer restarts. Commands go the other way through `sendServerCommand`.

### Native states

`getServerStatus` returns a `state` string that the Dart side maps to UI labels in `server_state_labels.dart`:

| Native `state` | `BifrostServer.status` | Console label | Monitor stays active? |
|---|---|---|---|
| `idle` | Offline | Ready | no |
| `starting` | Starting | Bootstrapping | yes |
| `running` | Running | Live | yes |
| `stopping` | Stopping | Stopping | yes |
| `stopped` | Stopped | Stopped | no |
| `error` | Error | Crashed | no |

---

## Foreground service and notification

`ServerForegroundService` uses `foregroundServiceType="specialUse"` and a custom notification layout (`res/layout/notification_custom.xml`) with Start and Stop buttons.

- Dart updates the notification with `updateNotification(name, type, version, status)` whenever the last started server's status changes, and removes it with `cancelNotification`.
- When a button is tapped, the native side calls **into** Dart on the `bifrost/local_runtime` channel with `startServerFromNotification` or `stopServerFromNotification`. `ServerManagerService` acts on the server saved in `last_started_server_path`.

Because the service keeps running after the UI is gone, `ServerManagerService.loadStoredServers` asks the runtime on launch whether a server is still active. If one is, it reconnects to it and resumes monitoring.

Some phone makers kill background apps aggressively. `BatteryOptimizationService` and `DeviceService` detect those brands and walk the user through the battery-optimization exemption during onboarding.

---

## Platform channels

| Channel | Method | Direction | Dart wrapper |
|---|---|---|---|
| `bifrost/local_runtime` | `getRuntimeStatus`, `prepareBundledRuntimeHome`, `runJavaVersion` | Dart → native | `LocalRuntimeService` |
| | `startServer`, `stopServer`, `getServerStatus`, `getServerConsoleOutput`, `sendServerCommand` | Dart → native | |
| | `updateNotification`, `cancelNotification` | Dart → native | |
| | `startServerFromNotification`, `stopServerFromNotification` | native → Dart | `setNotificationCallback` |
| `bifrost/local_runtime/events` (EventChannel) | listen with `{lastTotalRead}`; events `{type: console, output, totalWritten, reset}` and `{type: status, …getServerStatus}` | native → Dart | `LocalRuntimeService.serverEvents` |
| `bifrost/storage_access` | `hasAllFilesAccess`, `requestAllFilesAccess`, `getDefaultExternalBasePath` | Dart → native | `StorageAccessService` |
| `bifrost/battery_optimization` | `isIgnoringBatteryOptimizations`, `requestIgnoreBatteryOptimizations`, `getDeviceManufacturer`, `openAppDetailsSettings` | Dart → native | `BatteryOptimizationService` |
| `bifrost/file_manager` | `openFolder` | Dart → native | `FileManagerService` |

Each Dart wrapper turns `PlatformException` into its own exception type (`LocalRuntimeServiceException`, `StorageAccessException`, …) and parses result maps into typed models (`lib/Utils/local_runtime_models.dart`). **Pages never touch a `MethodChannel` directly.** Keep it that way: add a method to the wrapper, then call the wrapper.

---

## Permissions

| Permission | Why |
|---|---|
| `INTERNET` | Downloading jars, players connecting, Drive, Discord |
| `MANAGE_EXTERNAL_STORAGE` (+ legacy read/write on old Android) | Server folders live in shared storage, where users can reach them with a file manager |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE` | Keeping the server alive in the background |
| `POST_NOTIFICATIONS` | The server notification |
| `WAKE_LOCK` | Stop the CPU from sleeping while a server runs |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Battery-optimization exemption prompt |
