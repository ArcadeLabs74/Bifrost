import 'package:flutter/foundation.dart';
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
  static bool disableAnimations = false;
  static final ValueNotifier<String> themeNotifier = ValueNotifier<String>('teal');
}

class SettingsRepository {
  const SettingsRepository();

  static final Future<SharedPreferences> _preferencesFuture =
      SharedPreferences.getInstance();

  static const String _useDefaultDirectoryKey = 'use_default_server_directory';
  static const String _customDirectoryPathKey = 'custom_server_directory_path';
  static const String _disableAnimationsKey = 'disable_animations';
  static const String _appThemeKey = 'app_theme';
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

  Future<bool> loadOnboardingCompleted() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_onboardingCompletedKey) ?? false;
  }

  Future<void> saveOnboardingCompleted(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_onboardingCompletedKey, value);
  }

  static String discordEnabledKey(String path) => 'discord_enabled_$path';
  static String discordWebhookUrlKey(String path) => 'discord_webhook_url_$path';
  static String discordCreatorNameKey(String path) => 'discord_creator_name_$path';
  static String discordNotifyStartKey(String path) => 'discord_notify_on_start_$path';
  static String discordNotifyStopKey(String path) => 'discord_notify_on_stop_$path';
  static String discordNotifySyncKey(String path) => 'discord_notify_on_sync_$path';

  Future<ServerDiscordSettings> loadServerDiscordSettings(String serverPath) async {
    final SharedPreferences preferences = await _preferences;
    return ServerDiscordSettings(
      enabled: preferences.getBool(discordEnabledKey(serverPath)) ?? false,
      webhookUrl: preferences.getString(discordWebhookUrlKey(serverPath)) ?? '',
      creatorName: preferences.getString(discordCreatorNameKey(serverPath)) ?? 'Host',
      notifyOnStart: preferences.getBool(discordNotifyStartKey(serverPath)) ?? true,
      notifyOnStop: preferences.getBool(discordNotifyStopKey(serverPath)) ?? true,
      notifyOnSync: preferences.getBool(discordNotifySyncKey(serverPath)) ?? true,
    );
  }

  Future<void> saveServerDiscordSettings(
    String serverPath,
    ServerDiscordSettings settings,
  ) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(discordEnabledKey(serverPath), settings.enabled);
    await preferences.setString(discordWebhookUrlKey(serverPath), settings.webhookUrl);
    await preferences.setString(discordCreatorNameKey(serverPath), settings.creatorName);
    await preferences.setBool(discordNotifyStartKey(serverPath), settings.notifyOnStart);
    await preferences.setBool(discordNotifyStopKey(serverPath), settings.notifyOnStop);
    await preferences.setBool(discordNotifySyncKey(serverPath), settings.notifyOnSync);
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
