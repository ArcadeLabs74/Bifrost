<p align="center">
  <img src="./Assets/readme/hero.svg" width="100%" alt="Bifrost — Minecraft Java Server Manager for Android. Turn your phone into a server your friends can join online.">
</p>

<p align="center">
  <a href="https://github.com/GopikChenth/Bifrost/releases/tag/v1.0.2"><img src="https://img.shields.io/badge/Release-v1.0.2-blue?style=flat-square&logo=github" alt="Release v1.0.2"></a>
  <img src="https://img.shields.io/badge/Android-5.0%2B-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android 5.0+">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Built With Flutter">
  <img src="https://img.shields.io/badge/License-GPL--3.0-orange?style=flat-square" alt="License GPL-3.0">
  <img src="https://img.shields.io/badge/Runtimes-Java%208%20%7C%2017%20%7C%2021%20%7C%2025-ED8B00?style=flat-square&logo=openjdk&logoColor=white" alt="Java 8, 17, 21, 25">
  <img src="https://img.shields.io/badge/Edition-FOSS%20Available-8957E5?style=flat-square" alt="FOSS Available">
  <img src="https://img.shields.io/github/stars/GopikChenth/Bifrost?style=flat-square&color=yellow" alt="GitHub Stars">
</p>

<p align="center">
  <a href="#quick-start"><b>Quick Start</b></a> •
  <a href="#core-features"><b>Features</b></a> •
  <a href="#how-it-works"><b>How It Works</b></a> •
  <a href="#setting-up-playitgg-for-online-play"><b>Playit.gg Tunnel Setup</b></a> •
  <a href="#world-backups--cloud-sync"><b>Cloud Sync</b></a> •
  <a href="#development--building"><b>Building (Standard &amp; FOSS)</b></a> •
  <a href="https://github.com/GopikChenth/Bifrost/releases/tag/v1.0.2"><b>Download APKs</b></a>
</p>

<br>

**Bifrost** is a self-hosted Minecraft Java Edition server manager built with Flutter that runs natively on your Android phone. Instead of paying monthly server rental subscriptions or waiting in queues on shared free tiers, your phone becomes the actual server host that your friends can join.

Bifrost manages the server files, automates OpenJDK runtime matching, and supervises the live JVM process in a background foreground service. Paired with Playit.gg tunneling, friends can connect to your world from anywhere across the globe without port forwarding.

---

<p align="center">
  <img src="./Assets/readme/section-features.svg" width="100%" alt="Section: Core Features">
</p>

<br>

<table align="center" width="100%">
  <tr>
    <td width="50%" valign="top">
      <h4>☕ Native Multi-JVM Execution</h4>
      <p>Bundles official OpenJDK 8, 17, 21, and 25 runtimes directly for Android. Bifrost automatically matches and launches the exact Java version required by your Minecraft Vanilla or Paper server.</p>
    </td>
    <td width="50%" valign="top">
      <h4>💻 Live Interactive Terminal</h4>
      <p>Real-time terminal with live ANSI-colored log streaming and direct stdin command piping. Dispatch console commands (<code>/op</code>, <code>/gamemode</code>, <code>/save-all</code>) on the fly.</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h4>🌐 Zero-Config Multiplayer</h4>
      <p>Play locally over your Wi-Fi network (<code>:25565</code>) or connect through Playit.gg for secure public tunneling without router configuration, static IPs, or port forwarding.</p>
    </td>
    <td width="50%" valign="top">
      <h4>☁️ Google Drive &amp; Local World Sync</h4>
      <p>Automatic world backups with safe in-memory save guarantees. Sync your world to Google Drive or share it directly with friends with one tap.</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h4>👥 In-App Player Administration</h4>
      <p>Clean GUI for managing Operators, Whitelists, and Player/IP bans. Review active players and configure access privileges without manually editing JSON files.</p>
    </td>
    <td width="50%" valign="top">
      <h4>🔔 Discord Webhook Integration</h4>
      <p>Connect your Discord channel webhook to broadcast real-time server events: server startup, shutdown, player joins, and cloud backup notifications.</p>
    </td>
  </tr>
</table>

---

<p align="center">
  <img src="./Assets/readme/section-how-it-works.svg" width="100%" alt="Section: How It Works">
</p>

```
┌──────────────────┐       ┌──────────────────────┐       ┌─────────────────────┐
│ 1. Setup Server  │ ────> │ 2. Start Java Engine │ ────> │ 3. Supervised Run   │
│ Vanilla or Paper │       │ Isolated OpenJDK JVM │       │ Android Foreground  │
└──────────────────┘       └──────────────────────┘       └─────────────────────┘
                                                                     │
                   ┌─────────────────────────────────────────────────┴───────────────┐
                   ▼                                                                 ▼
      ┌─────────────────────────┐                                       ┌─────────────────────────┐
      │   Local Network Play    │                                       │   Global Internet Play  │
      │   Same Wi-Fi (:25565)   │                                       │   Playit.gg Tunnel      │
      └─────────────────────────┘                                       └─────────────────────────┘
```

1. **Artifact Provisioning:** Select your server platform (Vanilla or Paper) and version. Bifrost fetches the official server JAR directly from upstream APIs with SHA checksum verification.
2. **Runtime Binding:** When you tap **Start**, Bifrost resolves the matching Java runtime (Java 8 for legacy, 17 for 1.18+, 21 for 1.20.5+) and forks a managed child process.
3. **Foreground Service:** A persistent Android foreground service keeps the server alive with CPU wakelocks, preventing Android from killing your server when the screen locks.
4. **Graceful Shutdown:** Stopping the server sends an intentional `/stop` sequence so Minecraft cleanly flushes world chunks and player data to disk.

---

<p align="center">
  <img src="./Assets/readme/section-playit.svg" width="100%" alt="Section: Why Playit.gg Is Needed">
</p>

Most home and mobile networks sit behind Carrier-Grade NAT (CGNAT), meaning external players cannot connect directly to your phone's private IP address. 

**Playit.gg** establishes a secure outbound UDP/TCP tunnel between your phone and a global edge relay. Playit assigns a public domain name (e.g. `your-world.gl.joinmc.link`), allowing friends anywhere in the world to join without needing port forwarding or router access.

<p align="center">
  <img src="./Assets/readme/workflow.svg" width="100%" alt="Connection flow: Your Server → Playit.gg relay → Friend, bidirectional, no port forwarding required">
</p>

---

<p align="center">
  <img src="./Assets/readme/section-setup.svg" width="100%" alt="Section: Setting Up Playit.gg">
</p>

Setting up Playit.gg takes only a few minutes and only needs to be completed once.

#### Step 1: Install Playit.gg
Download and install the Playit desktop client for your computer from [playit.gg/download/windows](https://playit.gg/download/windows).

#### Step 2: Authenticate
Open the Playit application and click the login link to pair the agent with your account.

<p align="center">
  <img src="readme_images/1.jpg" width="48%" alt="Playit setup step 1">
  <img src="readme_images/2.jpg" width="48%" alt="Playit setup step 2">
</p>

#### Step 3: Claim Agent & Create Tunnel
Wait for the agent status to turn active, then click **Create Tunnel**.

<p align="center">
  <img src="readme_images/3.png" width="48%" alt="Playit setup step 3">
  <img src="readme_images/4.png" width="48%" alt="Playit setup step 4">
</p>

#### Step 4: Configure Tunnel Settings
* **Tunnel Type:** `Minecraft Java`
* **Origin Config:** Enter your phone's local IPv4 address (found in your phone's Wi-Fi network settings).
* **Port:** `25565`
* **Proxy Protocol:** `None`

<p align="center">
  <img src="readme_images/5.jpg" width="31%" alt="Playit setup step 5">
  <img src="readme_images/6.png" width="31%" alt="Playit setup step 6">
  <img src="readme_images/7.jpg" width="31%" alt="Playit setup step 7">
</p>

#### Step 5: Copy Your Server Address
Once created, copy the generated public address from your Playit dashboard and share it with your friends!

<p align="center">
  <img src="readme_images/8.png" width="48%" alt="Playit setup step 8">
  <img src="readme_images/10.png" width="48%" alt="Playit setup step 10">
</p>

> [!TIP]
> Your friends only need to enter the Playit address into their Minecraft Java multiplayer server menu. They do not need to install Playit, run extra software, or be on your Wi-Fi!

---

## Daily Operation & Best Practices

### Memory & Performance Sizing
Minecraft Java requires sufficient RAM to allocate heap space:
* **Recommended for 1–3 players:** 1536 MB – 2048 MB RAM
* **Recommended for 4–8 players (Paper):** 2560 MB – 3072 MB RAM

> [!TIP]
> We recommend using **Paper** for multiplayer servers on Android. Paper includes aggressive chunk generation optimizations and entity tick grouping, using significantly less CPU and RAM than Vanilla.

### Battery Optimization
Some phone manufacturers (such as OnePlus, Xiaomi, Oppo, Realme, and Samsung) enforce aggressive background task management.
* Open Bifrost's **Settings → Battery Optimization**.
* Set Bifrost to **Unrestricted** / **No restrictions** so Android does not terminate the background JVM when your phone screen turns off.

### World Backups & Cloud Sync
* Tap **World Options → Export Backup** to create a zipped archive of your world folder.
* Connect your Google Drive account in **Cloud Sync** to synchronize your world safely. Bifrost automatically runs `/save-all` prior to creating an archive to ensure chunk integrity.

---

<p align="center">
  <img src="./Assets/readme/section-development.svg" width="100%" alt="Section: Development and Building">
</p>

### Prerequisites

* [Flutter SDK](https://flutter.dev) (stable channel, 3.24+)
* Android SDK &amp; NDK
* OpenJDK 17

### 1. Standard Release Build
Compiles the complete release version (includes Google Drive sync via Google Play Services):

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```
Output: `build/app/outputs/flutter-apk/app-release.apk`

---

### 2. GMS-Free FOSS Edition Build
F-Droid and privacy-focused Android systems require builds free of proprietary Google Play Services libraries.

#### Option A: Automated Build (Windows PowerShell)
```powershell
.\build_foss_release.ps1
```
The script uses an isolated copy, runs analysis and tests, and saves the APK to `build/foss-release/`.

#### Option B: Manual Build (Linux / macOS / Windows Bash)
```bash
# Work in a disposable clone. These steps change the checkout.
# 1. Exclude legacy native binaries. Gradle supplies libc++ from the NDK.
rm -rf android/app/src/main/jniLibs

# 2. Remove Google Sign-In dependencies from pubspec
sed -i -e '/google_sign_in/d' -e '/extension_google_sign_in_as_googleapis_auth/d' pubspec.yaml

# 3. Swap in the GMS-free FOSS Google Drive Sync stub
cp lib/Services/google_drive_sync_service_foss.dart lib/Services/google_drive_sync_service.dart

# 4. Strip the Google Services Gradle plugin
sed -i -e '/com.google.gms.google-services/d' android/app/build.gradle.kts android/settings.gradle.kts

# 5. Clean and compile
flutter clean
flutter pub get
flutter build apk --release --target-platform android-arm64
```

---

### 3. Tests &amp; Developer Docs
```bash
flutter test
```
How the app is built (architecture, the native JVM launcher, build variants, conventions, testing) is documented in [`docs/`](docs/README.md).

---

## Acknowledgments &amp; References

Bifrost is inspired by and references open-source initiatives across the Android Minecraft ecosystem:

* [Amethyst (AngelAuraMC)](https://github.com/AngelAuraMC/Amethyst-Android) — Java runtime isolation on Android
* [PojavLauncher](https://github.com/PojavLauncherTeam/PojavLauncher) — Native Android JVM execution techniques
* [FoldCraftLauncher](https://github.com/FCL-Team/FoldCraftLauncher) — Android Minecraft client architecture
* [Playit.gg](https://playit.gg) — Zero-port-forwarding secure tunneling infrastructure

---

## License

This project is licensed under the **GNU General Public License v3.0** — see the [LICENSE](LICENSE) file for complete details.