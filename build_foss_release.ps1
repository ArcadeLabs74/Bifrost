# Build from working-tree sources, including new files that Git can see.
[CmdletBinding()]
param([switch]$Offline)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$previousSigningRoot = $env:BIFROST_SIGNING_ROOT
$tempRoot = Join-Path $root 'build'
$work = Join-Path $tempRoot ("bifrost-foss-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null

function Invoke-FlutterChecked {
    & flutter @args
    if ($LASTEXITCODE -ne 0) { throw "Flutter failed ($LASTEXITCODE) running $args" }
}

try {
    $files = git -C $root -c core.quotepath=false ls-files --cached --others --exclude-standard -- android Assets lib test pubspec.yaml pubspec.lock analysis_options.yaml .metadata
    if ($LASTEXITCODE -ne 0) { throw 'Unable to list project files.' }
    foreach ($file in $files) {
        if ($file -like 'android/app/src/main/jniLibs/*' -or $file -eq 'android/app/google-services.json') { continue }
        $source = Join-Path $root $file
        if (!(Test-Path -LiteralPath $source -PathType Leaf)) { continue }
        $target = Join-Path $work $file
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
        [IO.File]::Copy($source, $target, $true)
    }

    Push-Location $work
    try {
        $env:BIFROST_SIGNING_ROOT = Join-Path $root 'android'
        foreach ($name in 'pubspec.yaml','android/app/build.gradle.kts','android/settings.gradle.kts') {
            $path = Join-Path $work $name
            $contents = [IO.File]::ReadAllText($path)
            $contents = $contents -replace '(?m)^.*(?:google_sign_in|com\.google\.gms\.google-services).*\r?\n?', ''
            [IO.File]::WriteAllText($path, $contents)
        }
        Copy-Item -LiteralPath lib/Services/google_drive_sync_service_foss.dart -Destination lib/Services/google_drive_sync_service.dart -Force
        if ($Offline) { Invoke-FlutterChecked pub get --offline }
        else { Invoke-FlutterChecked pub get }
        Invoke-FlutterChecked analyze --no-pub
        Invoke-FlutterChecked test --no-pub --reporter expanded
        Invoke-FlutterChecked build apk --release --target-platform android-arm64 --no-pub
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $apk = [IO.Compression.ZipFile]::OpenRead((Join-Path $work 'build/app/outputs/flutter-apk/app-release.apk'))
        try {
            if (!$apk.GetEntry('lib/arm64-v8a/libc++_shared.so') -or
                !$apk.GetEntry('lib/arm64-v8a/libbifrost_jre_launcher.so') -or
                ($apk.Entries.FullName -match '^lib/(?!arm64-v8a/)')) {
                throw 'APK is missing the Java runtime libraries or contains unsupported architectures.'
            }
        } finally {
            $apk.Dispose()
        }
        $version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([^+]+)').Matches[0].Groups[1].Value
        $outputDir = Join-Path $root 'build/foss-release'
        [IO.Directory]::CreateDirectory($outputDir) | Out-Null
        $output = Join-Path $outputDir "Bifrost-foss-v$version.apk"
        Copy-Item -LiteralPath build/app/outputs/flutter-apk/app-release.apk -Destination $output -Force
        Write-Host "FOSS APK built at $output"
    } finally {
        Pop-Location
    }
} finally {
    $env:BIFROST_SIGNING_ROOT = $previousSigningRoot
    $resolved = (Resolve-Path -LiteralPath $work).Path
    if ($resolved -eq $work -and [IO.Path]::GetFileName($resolved) -match '^bifrost-foss-[a-f0-9]{32}$') {
        # A Gradle daemon can briefly retain a lint cache on Windows.
        Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $resolved) { Write-Warning "Temporary files remain at $resolved" }
    }
}
