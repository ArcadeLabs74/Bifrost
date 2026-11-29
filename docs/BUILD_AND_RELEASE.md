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
| Flutter | stable. CI pins **3.44.0** (`.github/workflows/release.yml`), and F-Droid reads the same value |
| Dart SDK | `^3.9.2` (from `pubspec.yaml`) |
| Java (for Gradle) | 17 |
| Android SDK + NDK | NDK version comes from Flutter (`flutter.ndkVersion`); CMake 3.22.1+ for `jre_launcher.c` |
| Device | Android, **arm64-v8a** (only arm64 runtimes are bundled) |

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
flutter build apk --release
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

F-Droid and Google-free ROMs need a build without Google Play Services. The FOSS build is made by **editing the source tree temporarily**:

1. Delete `android/app/src/main/jniLibs` (prebuilt `libc++_shared.so` and `libunpack200.so`).
2. Remove `google_sign_in` and `extension_google_sign_in_as_googleapis_auth` from `pubspec.yaml`.
3. Copy `lib/Services/google_drive_sync_service_foss.dart` over `lib/Services/google_drive_sync_service.dart`.
4. Remove the `com.google.gms.google-services` plugin from `android/app/build.gradle.kts` and `android/settings.gradle.kts`.
5. `flutter clean && flutter pub get && flutter build apk --release`.

On Windows, `build_foss_release.ps1` does all of this. It backs up the changed files, builds into `build/foss-release/Bifrost-foss-v<version>.apk`, and puts the originals back.

On Linux or macOS, follow the manual steps in the main README, then restore with `git checkout -- pubspec.yaml lib/Services/google_drive_sync_service.dart android/`.

> **Rule:** `google_drive_sync_service_foss.dart` must keep the same public members, with the same signatures, as `google_drive_sync_service.dart`. If you add a method to the real service and forget the stub, the standard build still passes but the FOSS build fails.

---

## GitHub Actions release

`.github/workflows/release.yml` runs when a tag matching `v*` is pushed:

1. Sets up Java 17 (Temurin) and Flutter 3.44.0.
2. Decodes the keystore from the `KEYSTORE_BASE64` secret and writes `key.properties` from `KEYSTORE_PASSWORD`, `KEY_PASSWORD` and `KEY_ALIAS`.
3. Builds the standard APK → `Bifrost-<tag>.apk`.
4. Applies the FOSS edits above and builds again → `Bifrost-foss-<tag>.apk`.
5. Publishes both to a GitHub Release for the tag.

`.github/workflows/codeql.yml` runs code scanning separately.

`.github/workflows/tests.yml` runs `flutter analyze` and `flutter test` on every push and pull request. It is separate from `release.yml`, so a failing test shows up on the commit without blocking a tag.

**Once the tests are reliably green**, make releases depend on them too by adding this step to `release.yml` after "Set up Flutter":

```yaml
      - name: Run tests
        run: |
          flutter pub get
          flutter test
```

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
