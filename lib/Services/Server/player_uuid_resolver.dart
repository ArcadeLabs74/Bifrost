import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// A player's canonical name and UUID.
class ResolvedPlayer {
  const ResolvedPlayer({required this.name, required this.uuid});

  final String name;

  /// Dashed form, e.g. `069a79f4-44e9-4726-a5be-fca90e38aaf5`.
  final String uuid;
}

class PlayerUuidException implements Exception {
  const PlayerUuidException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Works out the UUID Minecraft uses for a player name.
///
/// Whitelist, ops and ban files need a valid UUID per entry; the server
/// ignores entries without one. When the server is running Bifrost sends
/// console commands instead, and the server resolves UUIDs itself.
class PlayerUuidResolver {
  const PlayerUuidResolver();

  static final RegExp _validName = RegExp(r'^[A-Za-z0-9_]{1,16}$');

  static bool isValidPlayerName(String name) => _validName.hasMatch(name);

  /// UUID an offline-mode (`online-mode=false`) server assigns to [name]:
  /// a version-3 UUID of `OfflinePlayer:<name>`, the same as Java's
  /// `UUID.nameUUIDFromBytes`. Case-sensitive, like the server.
  static String offlineUuid(String name) {
    final List<int> bytes = List<int>.of(
      md5.convert(utf8.encode('OfflinePlayer:$name')).bytes,
    );
    bytes[6] = (bytes[6] & 0x0f) | 0x30; // version 3
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // IETF variant
    return formatUuid(
      bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join(),
    );
  }

  /// Inserts dashes into a 32-character hex UUID. Already-dashed input is
  /// returned lower-cased.
  static String formatUuid(String hex) {
    final String compact = hex.replaceAll('-', '').toLowerCase();
    if (compact.length != 32) {
      return hex.toLowerCase();
    }
    return '${compact.substring(0, 8)}-${compact.substring(8, 12)}-'
        '${compact.substring(12, 16)}-${compact.substring(16, 20)}-'
        '${compact.substring(20)}';
  }

  /// Resolves [name] for a server in online or offline mode.
  ///
  /// Online mode asks Mojang for the account. That needs internet, and
  /// fails with a clear message if the account doesn't exist.
  Future<ResolvedPlayer> resolve(String name, {required bool onlineMode}) async {
    final String trimmed = name.trim();
    if (!isValidPlayerName(trimmed)) {
      throw PlayerUuidException(
        '"$trimmed" is not a valid Minecraft name (1–16 letters, numbers or _).',
      );
    }
    if (!onlineMode) {
      return ResolvedPlayer(name: trimmed, uuid: offlineUuid(trimmed));
    }
    return _lookupMojang(trimmed);
  }

  Future<ResolvedPlayer> _lookupMojang(String name) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final HttpClientRequest request = await client.getUrl(
        Uri.https('api.mojang.com', '/users/profiles/minecraft/$name'),
      );
      request.headers.add('User-Agent', 'bifrost (https://github.com/GopikChenth/Bifrost)');
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final String body = await utf8.decoder.bind(response).join();

      if (response.statusCode == 404 || response.statusCode == 204 || body.trim().isEmpty) {
        throw PlayerUuidException('No Minecraft account is named "$name".');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw PlayerUuidException(
          'Mojang lookup for "$name" failed (HTTP ${response.statusCode}). Try again later.',
        );
      }

      final Object? decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic> || decoded['id'] is! String) {
        throw PlayerUuidException('Mojang returned an unexpected answer for "$name".');
      }
      return ResolvedPlayer(
        name: (decoded['name'] as String?) ?? name,
        uuid: formatUuid(decoded['id'] as String),
      );
    } on PlayerUuidException {
      rethrow;
    } catch (error) {
      throw PlayerUuidException(
        'Could not reach Mojang to look up "$name". Check your internet connection, '
        'or start the server and add the player from there.',
      );
    } finally {
      client.close(force: true);
    }
  }
}
