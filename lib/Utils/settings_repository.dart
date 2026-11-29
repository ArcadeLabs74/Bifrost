import 'package:flutter/foundation.dart';
import 'package:bifrost/Services/Storage/server_settings_file.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ServerDirectorySettings {
  const ServerDirectorySettings({
    required this.useDefaultDirectory,
    required this.customDirectoryPath,
  });

  static const String defaultDirectoryPath =
      '/storage/emulated/0/Bifrost';

  final bool useDefaultDirectory;
  final String customDirectoryPath;

  String get effectiveDirectoryPath {
    if (useDefaultDirectory || customDirectoryPath.trim().isEmpty) {
      return defaultDirectoryPath;
    }

    return customDirectoryPath.trim();
  }

  ServerDirectorySettings copyWith({
    bool? useDefaultDirectory,
    String? customDirectoryPath,
  }) {
    return ServerDirectorySettings(
      useDefaultDirectory:
          useDefaultDirectory ?? this.useDefaultDirectory,
      customDirectoryPath:
          customDirectoryPath ?? this.customDirectoryPath,
    );
  }
}

class AppSettings {
  static bool _userDisabledAnimations = false;
  static bool _systemDisabledAnimations = false;

  /// True when animations are turned off in Bifrost's own settings **or** in
  /// Android's accessibility settings ("Remove animations").
  static bool get disableAnimations =>
      _userDisabledAnimations || _systemDisabledAnimations;

  /// Records the in-app "disable animations" choice.
  static set disableAnimations(bool value) => _userDisabledAnimations = value;

  /// Kept in sync with `MediaQuery.disableAnimationsOf` by `BifrostApp`.
  static set systemDisabledAnimations(bool value) =>
      _systemDisabledAnimations = value;

  static final ValueNotifier<String> themeNotifier = ValueNotifier<String>('teal');

  /// 'dark' (default, Bifrost's original look), 'light' or 'system'.
  static final ValueNotifier<String> themeModeNotifier = ValueNotifier<String>('dark');
}

class SettingsRepository {
  const SettingsRepository();

  static final Future<SharedPreferences> _preferencesFuture =
      SharedPreferences.getInstance();

  static const String _useDefaultDirectoryKey = 'use_default_server_directory';
  static const String _customDirectoryPathKey = 'custom_server_directory_path';
  static const String _disableAnimationsKey = 'disable_animations';
  static const String _appThemeKey = 'app_theme';
  static const String _themeModeKey = 'app_theme_mode';
  static const String _onboardingCompletedKey = 'onboarding_completed';

  Future<SharedPreferences> get _preferences => _preferencesFuture;

  Future<ServerDirectorySettings> loadServerDirectorySettings() async {
    final SharedPreferences preferences = await _preferences;

    return ServerDirectorySettings(
      useDefaultDirectory:
          preferences.getBool(_useDefaultDirectoryKey) ?? true,
      customDirectoryPath:
          preferences.getString(_customDirectoryPathKey) ?? '',
    );
  }

  Future<void> saveServerDirectorySettings(
    ServerDirectorySettings settings,
  ) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(
      _useDefaultDirectoryKey,
      settings.useDefaultDirectory,
    );
    await preferences.setString(
      _customDirectoryPathKey,
      settings.customDirectoryPath,
    );
  }

  Future<bool> loadDisableAnimations() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_disableAnimationsKey) ?? false;
  }

  Future<void> saveDisableAnimations(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_disableAnimationsKey, value);
    AppSettings.disableAnimations = value;
  }

  Future<String> loadAppTheme() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getString(_appThemeKey) ?? 'teal';
  }

  Future<void> saveAppTheme(String value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setString(_appThemeKey, value);
    AppSettings.themeNotifier.value = value;
  }

  Future<String> loadThemeMode() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getString(_themeModeKey) ?? 'dark';
  }

  Future<void> saveThemeMode(String value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setString(_themeModeKey, value);
    AppSettings.themeModeNotifier.value = value;
  }

  Future<bool> loadOnboardingCompleted() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_onboardingCompletedKey) ?? false;
  }

  Future<void> saveOnboardingCompleted(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_onboardingCompletedKey, value);
  }

  // Discord settings are per server, so they live in the server's
  // bifrost_settings.json (see ServerSettingsFile), not SharedPreferences.
  // Older installs are migrated by ServerPreferences.adoptStableKeys.

  Future<ServerDiscordSettings> loadServerDiscordSettings(String serverPath) async {
    final Map<String, Object?> stored = await ServerSettingsFile.read(serverPath);
    T value<T>(String key, T fallback) {
      final Object? v = stored[key];
      return v is T ? v : fallback;
    }

    return ServerDiscordSettings(
      enabled: value<bool>(ServerSettingsKeys.discordEnabled, false),
      webhookUrl: value<String>(ServerSettingsKeys.discordWebhookUrl, ''),
      creatorName: value<String>(ServerSettingsKeys.discordCreatorName, 'Host'),
      notifyOnStart: value<bool>(ServerSettingsKeys.discordNotifyStart, true),
      notifyOnStop: value<bool>(ServerSettingsKeys.discordNotifyStop, true),
      notifyOnSync: value<bool>(ServerSettingsKeys.discordNotifySync, true),
    );
  }

  Future<void> saveServerDiscordSettings(
    String serverPath,
    ServerDiscordSettings settings,
  ) async {
    await ServerSettingsFile.update(serverPath, (Map<String, Object?> stored) {
      stored[ServerSettingsKeys.discordEnabled] = settings.enabled;
      stored[ServerSettingsKeys.discordWebhookUrl] = settings.webhookUrl;
      stored[ServerSettingsKeys.discordCreatorName] = settings.creatorName;
      stored[ServerSettingsKeys.discordNotifyStart] = settings.notifyOnStart;
      stored[ServerSettingsKeys.discordNotifyStop] = settings.notifyOnStop;
      stored[ServerSettingsKeys.discordNotifySync] = settings.notifyOnSync;
    });
  }
}

class ServerDiscordSettings {
  const ServerDiscordSettings({
    this.enabled = false,
    this.webhookUrl = '',
    this.creatorName = 'Host',
    this.notifyOnStart = true,
    this.notifyOnStop = true,
    this.notifyOnSync = true,
  });

  final bool enabled;
  final String webhookUrl;
  final String creatorName;
  final bool notifyOnStart;
  final bool notifyOnStop;
  final bool notifyOnSync;
}
