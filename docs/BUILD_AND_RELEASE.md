# Build and release

- [Requirements](#requirements)
- [Debug builds](#debug-builds)
- [Standard release APK](#standard-release-apk)
- [FOSS release APK](#foss-release-apk)
- [GitHub Actions release](#github-actions-release)
- [F-Droid](#f-droid)
- [Releasing a new version](#releasing-a-new-version)

---

## Requirements

| Tool | Version |
|---|---|
| Flutter | stable. CI pins **3.50.3** (`.github/workflows/release.yml`), and F-Droid reads the same value |
| Dart SDK | `^3.13.0` (from `pubspec.yaml`) |
| Java (for Gradle) | 17 or later; CI uses 17 |
| Gradle wrapper | 9.5.0 (checksum pinned in `gradle-wrapper.properties`) |
| Android Gradle Plugin | 9.3.1 |
| Kotlin Gradle Plugin | 2.4.20 |
| Android SDK + NDK | NDK version comes from Flutter (`flutter.ndkVersion`); CMake 3.22.1+ for `jre_launcher.c` |
| Device | Android, **arm64-v8a** (only arm64 runtimes are bundled) |

Flutter 3.50 requires newer Android build tooling. Bifrost keeps Flutter’s [legacy Kotlin and Android DSL compatibility settings](https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions) for this upgrade. The Gradle daemon runs on Java 17 or later, while Java and Kotlin source still target JVM 11. Existing framework Material imports go through `material_compat.dart` until a separate UI-library migration; the Flutter analyzer remains strict.

---

## Debug builds

```bash
flutter pub get
flutter run            # on a connected arm64 Android device
```

The JVM, foreground service and storage permissions only exist on Android. Desktop and web targets are not supported for running servers.

---

## Standard release APK

Includes Google Drive sync.

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
# → build/app/outputs/flutter-apk/app-release.apk
```

**Signing.** `android/app/build.gradle.kts` uses the `release` signing config when `android/key.properties` exists, and the debug key otherwise. `key.properties` must contain:

```properties
storePassword=…
keyPassword=…
keyAlias=…
storeFile=bifrost-release.jks   # relative to android/app/
```

`key.properties`, `*.jks` and `*.keystore` are gitignored. Never commit them.

---

## FOSS release APK

F-Droid and Google-free ROMs need a build without Google Play Services. Apply the following steps only in a disposable source copy.

1. Delete `android/app/src/main/jniLibs` (prebuilt `libc++_shared.so` and `libunpack200.so`).
2. Remove `google_sign_in` and `extension_google_sign_in_as_googleapis_auth` from `pubspec.yaml`.
3. Copy `lib/Services/google_drive_sync_service_foss.dart` over `lib/Services/google_drive_sync_service.dart`.
4. Remove the `com.google.gms.google-services` plugin from `android/app/build.gradle.kts` and `android/settings.gradle.kts`.
5. `flutter clean && flutter pub get && flutter build apk --release --target-platform android-arm64`.

On Windows, run `./build_foss_release.ps1` from a Git checkout. The script copies the current source files into a unique folder under `build/`, runs analysis and tests, builds `build/foss-release/Bifrost-foss-v<version>.apk` and cleans up the temporary copy. A Windows Gradle daemon can keep a lint-cache JAR locked until it exits. The script reports any remaining folder. It reads the original signing configuration in place. Use `-Offline` for cached Dart dependencies. Check that the APK uses the expected distribution certificate before sharing it.

Both editions use the NDK copy of `libc++_shared.so` for Java 25. Java 8 ships with unpacked JARs. When updating the runtime, unpack each `.jar.pack` with Java 8’s `unpack200 -Hfalse input.jar.pack output.jar` before creating the tar archive. Validate each JAR and include only the unpacked files. Increment the runtime version when replacing installed Java contents.

> **Rule:** `google_drive_sync_service_foss.dart` must keep the same public members, with the same signatures, as `google_drive_sync_service.dart`. If you add a method to the real service and forget the stub, the standard build still passes but the FOSS build fails.

---

## GitHub Actions release

`.github/workflows/release.yml` runs when a tag matching `v*` is pushed:

1. Sets up Java 17 (Temurin) and Flutter 3.50.3.
2. Decodes the keystore from the `KEYSTORE_BASE64` secret and writes `key.properties` from `KEYSTORE_PASSWORD`, `KEY_PASSWORD` and `KEY_ALIAS`.
3. Builds the standard APK → `Bifrost-<tag>.apk`.
4. Applies the FOSS edits above and builds again → `Bifrost-foss-<tag>.apk`.
5. Publishes both to a GitHub Release for the tag.

`.github/workflows/codeql.yml` runs code scanning separately.

The `checks` matrix runs for pull requests, pushes to main and version tags. It checks the Java 8 archive, runs analysis and tests and builds both variants without release secrets. It verifies the ARM64 native libraries in the resulting APKs. Tag publication depends on both jobs passing.

Before releasing Standard, compare the SHA-1 from `apksigner verify --print-certs` on the distribution APK with the Android OAuth client for `com.arcadelabs.bifrost`. Register the distribution certificate in the existing Google project if missing, download an updated `google-services.json` and verify sign-in, upload and restore with that exact APK. A local debug fingerprint only covers debug-signed installs.

---

## F-Droid

`com.arcadelabs.bifrost.yml` is the F-Droid metadata. Its `prebuild` steps are the same FOSS edits. It reads the Flutter version from `release.yml` (`flutter-version:`), so **change the Flutter version only in `release.yml`**. F-Droid follows it. Updates are detected from tags, and the version is read from `pubspec.yaml`.

---

## Releasing a new version

1. Bump `version:` in `pubspec.yaml` (for example `1.0.1+2` → `1.0.2+3`). The number after `+` must increase every release, because F-Droid and Android use it as the version code.
2. Update `CHANGELOG.md` and the release badge or links in `README.md`.
3. Run `flutter analyze` and `flutter test`.
4. Commit, then tag and push:
   ```bash
   git tag v1.0.2
   git push origin v1.0.2
   ```
5. Check the GitHub Release has both APKs. Install each on a device and start a server once.
