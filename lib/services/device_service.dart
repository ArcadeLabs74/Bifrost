import 'dart:math' as math;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

class DeviceService {
  const DeviceService();

  static double? _cachedTotalRamMb;
  static bool? _cachedIsRamFallbackUsed;

  static const List<String> _aggressiveOems = <String>[
    'oneplus',
    'oppo',
    'realme',
    'xiaomi',
    'redmi',
    'poco',
    'huawei',
    'honor',
    'samsung',
    'vivo',
  ];

  static bool isAggressiveOem(String manufacturer) {
    final String lower = manufacturer.toLowerCase();
    return _aggressiveOems.any(lower.contains);
  }

  static String formatMbAsGb(double mb) {
    final double gb = mb / 1024.0;
    if (gb == gb.roundToDouble()) {
      return '${gb.toInt()} GB';
    }
    return '${gb.toStringAsFixed(1)} GB';
  }

  static Future<double> getTotalRamMb() async {
    if (_cachedTotalRamMb != null) {
      return _cachedTotalRamMb!;
    }

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      _cachedTotalRamMb = 4096.0;
      _cachedIsRamFallbackUsed = true;
      return 4096.0;
    }

    try {
      final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
      final AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
      final double safeTotal = math.max(
        (androidInfo.physicalRamSize > 0 ? androidInfo.physicalRamSize : 4096).toDouble(),
        1024.0,
      );
      _cachedTotalRamMb = safeTotal;
      _cachedIsRamFallbackUsed = androidInfo.physicalRamSize <= 0;
      return safeTotal;
    } catch (_) {
      _cachedTotalRamMb = 4096.0;
      _cachedIsRamFallbackUsed = true;
      return 4096.0;
    }
  }

  /// Largest heap (`-Xmx`) Bifrost lets a server use on a phone with
  /// [totalRamMb] of RAM: the smaller of 75% of RAM and RAM minus 1.5 GB,
  /// rounded down to [stepMb], and never below one step.
  ///
  /// Android, the app and the JVM's own overhead need the rest. Giving the
  /// heap all of the phone's RAM gets the server killed by Android's
  /// low-memory killer under load.
  static double maxServerRamMb(double totalRamMb, {double stepMb = 512}) {
    final double byShare = totalRamMb * 0.75;
    final double byReserve = totalRamMb - 1536;
    final double limit = math.min(byShare, byReserve);
    final double snapped = (limit / stepMb).floorToDouble() * stepMb;
    return math.max(stepMb, snapped);
  }

  static bool get isRamFallbackUsed => _cachedIsRamFallbackUsed ?? false;

  static double? get cachedTotalRamMb => _cachedTotalRamMb;
}
