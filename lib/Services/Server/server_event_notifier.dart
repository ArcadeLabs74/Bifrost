import 'dart:io';

import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Services/discord_webhook_service.dart';
import 'package:bifrost/Utils/app_colors.dart';
import 'package:bifrost/Utils/error_text.dart';
import 'package:bifrost/Utils/settings_repository.dart';
import 'package:flutter/foundation.dart';

/// Sends outside notifications (currently Discord webhooks) when a server
/// changes state or a world sync finishes.
///
/// Every method swallows its own errors: a failed webhook must never break
/// starting, stopping or syncing a server. To test `ServerManagerService`
/// without network calls, inject a subclass that overrides these methods.
class ServerEventNotifier {
  const ServerEventNotifier({
    SettingsRepository settingsRepository = const SettingsRepository(),
    DiscordWebhookService discordWebhookService = const DiscordWebhookService(),
  }) : _settingsRepository = settingsRepository,
       _discord = discordWebhookService;

  final SettingsRepository _settingsRepository;
  final DiscordWebhookService _discord;

  /// Called whenever a server's [ServerPhase] changes from [from] to [to].
  ///
  /// Returns a message if a notification was attempted and failed, so the
  /// caller can show it in the server's activity log; otherwise null.
  Future<String?> onStatusChanged(
    BifrostServer server,
    ServerPhase from,
    ServerPhase to,
  ) async {
    try {
      final ServerDiscordSettings settings =
          await _settingsRepository.loadServerDiscordSettings(server.path);
      if (!settings.enabled || settings.webhookUrl.trim().isEmpty) {
        return null;
      }
      final int embedColor = _themeColor();

      if (to == ServerPhase.running) {
        if (settings.notifyOnStart) {
          await _discord.sendServerStartedNotification(
            webhookUrl: settings.webhookUrl,
            serverName: server.name,
            creatorName: settings.creatorName,
            version: server.version,
            type: server.type,
            address: await resolveLanAddress(),
            themeColor: embedColor,
          );
        }
      } else if ((to == ServerPhase.stopped || to == ServerPhase.offline) &&
          (from == ServerPhase.running || from == ServerPhase.stopping)) {
        if (settings.notifyOnStop) {
          await _discord.sendServerStoppedNotification(
            webhookUrl: settings.webhookUrl,
            serverName: server.name,
            creatorName: settings.creatorName,
            themeColor: embedColor,
          );
        }
      }
    } catch (error) {
      debugPrint('Failed to send Discord lifecycle notification: $error');
      return 'Discord notification failed: ${describeError(error)}';
    }
    return null;
  }

  /// Called after every Google Drive upload or download, successful or not.
  /// Returns a message if the notification failed; otherwise null.
  Future<String?> onWorldSynced(BifrostServer server, String statusMessage) async {
    try {
      final ServerDiscordSettings settings =
          await _settingsRepository.loadServerDiscordSettings(server.path);
      if (!settings.enabled ||
          settings.webhookUrl.trim().isEmpty ||
          !settings.notifyOnSync) {
        return null;
      }
      await _discord.sendWorldSyncedNotification(
        webhookUrl: settings.webhookUrl,
        serverName: server.name,
        creatorName: settings.creatorName,
        statusMessage: statusMessage,
        themeColor: _themeColor(),
      );
    } catch (error) {
      debugPrint('Failed to send Discord sync notification: $error');
      return 'Discord notification failed: ${describeError(error)}';
    }
    return null;
  }

  int _themeColor() =>
      AppColors.getThemeColorValue(AppSettings.themeNotifier.value);

  /// Best guess at the `ip:25565` address friends on the same Wi-Fi can use.
  /// Prefers 192.168.x.x addresses; returns null if none are usable.
  static Future<String?> resolveLanAddress() async {
    try {
      final List<NetworkInterface> interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      return pickLanAddress(<String>[
        for (final NetworkInterface networkInterface in interfaces)
          for (final InternetAddress address in networkInterface.addresses)
            address.address,
      ]);
    } catch (_) {
      return null;
    }
  }

  /// Pure selection logic behind [resolveLanAddress], split out for tests.
  static String? pickLanAddress(List<String> addresses, {int port = 25565}) {
    final List<String> candidates = addresses.where(isUsableLanAddress).toList();
    if (candidates.isEmpty) {
      return null;
    }
    final String ip = candidates.firstWhere(
      (String address) => address.startsWith('192.168.'),
      orElse: () => candidates.first,
    );
    return '$ip:$port';
  }

  static bool isUsableLanAddress(String address) {
    return !address.startsWith('127.') &&
        !address.startsWith('169.254.') &&
        !address.startsWith('0.');
  }
}
