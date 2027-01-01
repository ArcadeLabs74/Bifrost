# Rune — Mobile Java runtime blueprint

**Rune** is Bifrost's planned OpenJDK distribution for Android ARM64. **RuneJDK** is the name for the source and build project. **RuneJRE** identifies the runtime packages by Java major, starting with RuneJRE 8 and followed by RuneJRE 21, 17 and 25. The third-party runtimes bundled today remain the comparison baseline.

Bifrost can make legacy Minecraft servers faster to restart and make Java runtime updates recoverable. This plan starts with Java 8, measures each change against the shipped runtime, and uses the resulting build process as a template for Java 17, 21 and 25.

The changes below are proposals. The version and size figures describe the archives already in the repository.

## What ships today

Bifrost uses Flutter for the UI and Kotlin and C for the Android runtime. The foreground service manages a child process that starts HotSpot through `JLI_Launch`. Runtime work fits behind that boundary. Profile the UI during startup and heavy console output before considering a Compose rewrite for performance. [Native runtime architecture](NATIVE_RUNTIME.md)

| Java slot | Version in the bundled release file | Combined compressed archives | Reference boot JDK | Reference Android NDK |
|---|---|---:|---|---|
| 8 | 8u442 | 19.8 MiB | The recipe bootstraps Java 8 | r10e |
| 17 | 17.0.10 | 20.7 MiB | JDK 17 | r27b |
| 21 | 21.0.1 | 24.6 MiB | JDK 21 | r27b |
| 25 | 25.0.3 | 36.4 MiB | JDK 24 | r28 |

Sizes come from the sum of `universal.tar.xz` and `bin-arm64.tar.xz` in each bundled slot. The boot JDK and NDK columns describe one published Android build recipe. The repository's runtime metadata establishes the shipped Java versions but leaves the original toolchain, configure flags, and complete patch sets unverified. [Reference Android build recipes](https://github.com/Project-crafting/openjdk-android-hostcraft#what-gets-built)

The Android port makes HotSpot and the class libraries work on Android ARM64. The Java major determines which bytecode and Java APIs are available. Older server builds and plugins can also depend on behavior or APIs from an older Java version. Keep Bifrost's version selection in the [runtime resolver](../lib/services/server/java_runtime_resolver.dart) and use the [resolver tests](../test/unit/java_runtime_resolver_test.dart) to guard that contract. A replacement Java 8 build fills the existing Java 8 slot.

## Java 8 build recipe

1. **Record the baseline.** Save hashes of the shipped split archives, the extracted file list, and the contents of the `release` file. The shipped Java 8 metadata identifies source revision `1a6e3a5ea32d+`. Treat it as a provenance clue and verify the patched source before claiming an exact reproduction.
2. **Build an ARM64 release runtime on Linux.** Start with the legacy Android OpenJDK 8 recipe and target `aarch64-linux-android`. Set up Bash, GNU Make, Autoconf, Git, tar, xz, and the recipe's host compiler and native dependencies. Pin the source revision, patch series, bootstrapping inputs, Android NDK, host tools, and native dependency versions in CI. Keep the JRE cross-compiler configuration separate from the NDK selected by the APK build. [Pojav Java 8 build recipe](https://github.com/TeamPojavLauncher/pojav-android-openjdk-build-multiarch/tree/buildjre8)
3. **Keep the launcher contract.** Produce `universal.tar.xz`, `bin-arm64.tar.xz`, and a new runtime version marker. Verify `lib/rt.jar`, `lib/aarch64/jli/libjli.so`, and `lib/aarch64/server/libjvm.so`. Check that the new `libjli.so` exports `JLI_Launch`. If the build produces Pack200 files, unpack them on the build host before archiving and verify the resulting JARs. [Bifrost release packaging](BUILD_AND_RELEASE.md#foss-release-apk)
4. **Make the output traceable.** Publish the pinned recipe, source and patch references, applicable notices, archive hashes, and compatibility results together. Record what has been reproduced and whether independent builds produce identical artifacts.
5. **Prove the drop-in replacement.** Build both APK editions. On an ARM64 phone with an empty runtime install, run the runtime version check, start a legacy Vanilla server and a Java 8-compatible Paper server with representative plugins, join each, save the world, stop cleanly, and restart. Verify that the original build can still open the test world and start it after rollback.

The current Java 8 archives expand to about 96 MiB of regular files. Most of the extracted size is in `rt.jar` at about 54 MiB and `libjvm.so` at about 12 MiB. Java 8 predates `jlink`. For the first candidate, keep the class library intact and test archive compression settings, unused command-line tools, and removable debug sections. Check the launcher exports and native dependencies after any stripping. [OpenJDK's `jlink` proposal](https://openjdk.org/jeps/282)

## Warm restart and runtime recovery

### Reuse verified Paperclip output

[LocalRuntimeManager](../android/app/src/main/kotlin/com/arcadelabs/bifrost/LocalRuntimeManager.kt) currently attempts to delete `libraries`, `versions`, and `cache` at every launch. The cleanup was introduced to recover from stale extraction paths. Its unconditional use means an ordinary restart can repeat work.

Identify which artifacts a supported Paperclip build owns before enabling reuse. Store a verified cache record scoped to the server, exact JAR contents, Java major, and cache layout. Record it after successful startup and validate the expected artifact paths before reuse. A changed JAR, missing or malformed artifact, or interrupted first extraction should invalidate only the affected Paperclip output.

Scope cleanup to known Paper-generated files. Leave world data, plugins, settings, and unrecognized files outside that operation. Vanilla and custom JARs should bypass Paper-specific cleanup. If ownership or integrity cannot be established, report the failure or let Paperclip handle its own output. Test the first start, normal restart, JAR replacement, interrupted extraction, and a server directory containing unrelated files with the same generic cache names.

### Install a JRE beside the working copy

Today the installer reuses a runtime when its version marker matches and the required files exist. When replacement is needed, it deletes the installed directory before unpacking. An interrupted extraction can therefore remove a usable runtime.

1. Extract the candidate to a staged directory on the same filesystem as the installed home.
2. Verify the candidate's archive identity, layout, required files, and Java major. Exercise the candidate with the existing launcher in the runtime test path before marking the install usable.
3. Publish the selected home atomically after validation. Serialize installation and activation with runtime use so a running JVM never has its files replaced.
4. Keep the previous validated home for that Java major until the replacement has started successfully. Clean up abandoned staging directories and retire obsolete copies once safe.

Test an interrupted unpack, insufficient disk space, invalid files or version metadata, repeated installation of the same version, and rollback. Verify that a failed candidate leaves the previous runtime selectable and that fallback stays within the Java major assigned to the server.

## Optimization and benchmark plan

Measure one change at a time with the same phone, Android version, server JAR, world snapshot, plugin set, heap cap, and workload. Run on at least a lower-memory ARM64 phone and a midrange phone. Compare repeated trials and keep cold and warm runs separate.

| What to measure | How to compare |
|---|---|
| APK and installed JRE size | Record compressed bytes and the extracted runtime's disk usage. Include the space needed for a staged update. |
| First launch | Clear the runtime install and generated server artifacts in a disposable test copy. Time runtime extraction separately from JVM launch and time to the server's Running state. |
| Warm restart | Stop cleanly and restart the same server with its runtime, world, and validated Paperclip cache in place. Record whether any artifact had to be rebuilt. |
| Memory pressure | Record peak JVM-process PSS and swap during startup and play. Compare the current initial heap of up to 512 MiB with a lower-heap candidate while keeping the maximum fixed. Check growth and GC pauses before changing defaults. |
| Sustained play | Compare median and p95 milliseconds per tick after the phone warms up. Record thermal conditions and include an exploration or save workload. |
| Recovery and compatibility | Record the results for clean installation, interrupted update, rollback, Vanilla, and Paper with plugins. Run both the Standard and FOSS APKs. |

Use [Android memory diagnostics](https://developer.android.com/tools/dumpsys#meminfo) for the JVM child and [Paper's profiling guidance](https://docs.papermc.io/paper/profiling/) on Paper versions where the profiler supports the runtime. Keep newer-Java collector experiments separate from the Java 8 baseline. [JDK 21 G1 tuning guide](https://docs.oracle.com/en/java/javase/21/gctuning/garbage-first-garbage-collector-tuning.html)

For the modular Java 17, 21 and 25 images, evaluate `jlink` after the drop-in baseline is proven. Test Vanilla, Paper, and plugins that can load modules at runtime before removing them. Java 25 also needs the compatible ARM64 `libc++_shared.so` in both APK editions. [OpenJDK runtime images](https://openjdk.org/jeps/282) · [Bifrost's bundled runtime layout](NATIVE_RUNTIME.md#bundled-java-runtimes)

## Prior art

| Project | What it demonstrates |
|---|---|
| [MineWrap OpenJDK builds](https://github.com/Project-crafting/openjdk-android-hostcraft) | Headless Android builds for Java 8, 17, 21 and 25, plus archive verification. MineWrap reports using them to host servers through an in-process JVM. |
| [Pojav's OpenJDK 8 port](https://github.com/PojavLauncherTeam/openjdk-multiarch-jdk8u) | Android ARM64 Java 8 patches and a packaging recipe originally used for the Minecraft client. |
| [Minexa](https://github.com/lovehutaocute/Minexa) | Android server hosting with a native launch path for Pojav and FCL runtimes across several Java versions. |
| [Termux Java 8](https://github.com/FahmiArrohmann/termux-java8) | An ARM64 Java 8 package intended for a legacy Forge server in Termux. |
| [NLauncher Android JRE](https://github.com/Unxkki/nlauncher-jre-android) | A headless Java 21 image with a documented module set and source provenance. |

These are build and compatibility references. No public comparison with Bifrost's shipped archives on the same phone and workload was found during this review.

## Order of work

1. Measure Java 8 as shipped and establish a reproducible drop-in build.
2. Test verified Paperclip cache reuse and recoverable runtime installation separately against that baseline.
3. Publish compatibility results and before-and-after numbers. Promote changes that improve measured startup, storage, or memory while preserving the server and recovery checks.
4. Apply the repeatable build and verification process to Java 21, then Java 17 and 25 as their build inputs and device tests are ready.

Bifrost already consumes working third-party archives and tests their packaged form. Its release workflow builds APKs from those inputs. A source build adds ongoing responsibility for upstream updates, Android port patches, and device compatibility. Start with a reproducible drop-in build so any later performance gain can be measured against a known working control. [Current release checks](../.github/workflows/release.yml) · [Previous Java 8 packaging fix, issue 59](KNOWN_ISSUES.md)
