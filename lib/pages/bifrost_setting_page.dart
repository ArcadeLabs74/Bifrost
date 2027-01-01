import 'package:bifrost/l10n/strings.dart';
import 'package:bifrost/components/bifrost_spring_reveal.dart';
import 'package:bifrost/components/expressive_motion.dart';
import 'package:bifrost/components/readable_width.dart';
import 'package:bifrost/models/action_result.dart';
import 'package:bifrost/utils/error_text.dart';
import 'package:bifrost/components/onboarding_bottom_sheet.dart';
import 'package:bifrost/components/theme.dart';
import 'package:bifrost/pages/google_drive_sync_page.dart';
import 'package:bifrost/pages/licenses_page.dart';
import 'package:bifrost/services/battery_optimization_service.dart';
import 'package:bifrost/services/device_service.dart';
import 'package:bifrost/services/google_drive_sync_service.dart';
import 'package:bifrost/services/server_manager_service.dart';
import 'package:bifrost/services/server_storage_service.dart';
import 'package:bifrost/utils/settings_repository.dart';
import 'package:file_picker/file_picker.dart';
import 'package:bifrost/components/material_compat.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

part 'bifrost_setting_page/permissions_section.dart';
part 'bifrost_setting_page/storage_section.dart';
part 'bifrost_setting_page/preferences_section.dart';
part 'bifrost_setting_page/support_section.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final SettingsRepository _settingsRepository = const SettingsRepository();
  final ServerStorageService _serverStorageService =
      const ServerStorageService();
  final BatteryOptimizationService _batteryOptimizationService =
      const BatteryOptimizationService();
  final TextEditingController _customPathController = TextEditingController();

  bool _isLoading = true;
  bool _useDefaultDirectory = true;
  bool _hasAllFilesAccess = false;
  bool _isBatteryOptimizationIgnored = false;
  bool _disableAnimations = false;
  bool _isAggressiveOem = false;
  String _deviceManufacturer = '';
  String _appTheme = 'teal';
  String _themeMode = 'dark';
  String _resolvedDirectoryPath = ServerDirectorySettings.defaultDirectoryPath;
  String? _statusMessage;

  late final AnimationController _entranceController;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    WidgetsBinding.instance.addObserver(this);
    _loadSettings();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check permission when the user returns from system settings.
    if (state == AppLifecycleState.resumed) {
      _refreshPermissionStatus();
    }
  }

  Future<void> _refreshPermissionStatus() async {
    final bool hasAccess = await _serverStorageService.hasAllFilesAccess();
    final bool isBatteryExempt =
        await _batteryOptimizationService.isIgnoringBatteryOptimizations();
    if (mounted && (hasAccess != _hasAllFilesAccess ||
        isBatteryExempt != _isBatteryOptimizationIgnored)) {
      setState(() {
        _hasAllFilesAccess = hasAccess;
        _isBatteryOptimizationIgnored = isBatteryExempt;
      });
    }
  }

  Future<void> _loadSettings() async {
    try {
      final ServerDirectorySettings settings = await _settingsRepository
          .loadServerDirectorySettings();
      final String resolvedDirectoryPath = await _serverStorageService
          .resolveBaseDirectoryPath();
      final bool hasAccess = await _serverStorageService.hasAllFilesAccess();
      final bool isBatteryExempt =
          await _batteryOptimizationService.isIgnoringBatteryOptimizations();
      final bool disableAnimations = await _settingsRepository.loadDisableAnimations();
      final String appTheme = await _settingsRepository.loadAppTheme();
      final String themeMode = await _settingsRepository.loadThemeMode();

      final String manufacturer = await _batteryOptimizationService.getDeviceManufacturer();
      final bool isAggressive = DeviceService.isAggressiveOem(manufacturer);

      if (!mounted) return;

      setState(() {
        _useDefaultDirectory = settings.useDefaultDirectory;
        _customPathController.text = settings.customDirectoryPath;
        _resolvedDirectoryPath = resolvedDirectoryPath;
        _hasAllFilesAccess = hasAccess;
        _isBatteryOptimizationIgnored = isBatteryExempt;
        _disableAnimations = disableAnimations;
        _appTheme = appTheme;
        _themeMode = themeMode;
        _deviceManufacturer = manufacturer;
        _isAggressiveOem = isAggressive;
        _statusMessage = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Settings could not be loaded. Default storage will be used.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        if (AppSettings.disableAnimations) {
          _entranceController.value = 1.0;
        } else {
          _entranceController.forward();
        }
      }
    }
  }

  Future<void> _requestAllFilesAccess() async {
    try {
      await _serverStorageService.requestAllFilesAccess();
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Unable to open storage permission settings.';
        });
      }
    }
  }

  Future<void> _requestIgnoreBatteryOptimizations() async {
    try {
      await _batteryOptimizationService.requestIgnoreBatteryOptimizations();
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Unable to open battery optimization settings.';
        });
      }
    }
  }

  Future<void> _pickDirectory() async {
    final String? selectedPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select server storage directory',
    );
    if (selectedPath == null || selectedPath.trim().isEmpty) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _customPathController.text = selectedPath;
      _resolvedDirectoryPath = selectedPath;
      _statusMessage = null;
    });
    _saveSettingsQuietly();
  }

  Future<void> _saveSettingsQuietly() async {
    final String customPath = _customPathController.text.trim();
    try {
      // Remember where servers lived before, to offer moving them if the
      // folder changes.
      final String previousDirectoryPath =
          await _serverStorageService.resolveBaseDirectoryPath();
      final ServerDirectorySettings settings = ServerDirectorySettings(
        useDefaultDirectory: _useDefaultDirectory,
        customDirectoryPath: _useDefaultDirectory ? '' : customPath,
      );
      await _settingsRepository.saveServerDirectorySettings(settings);
      await _settingsRepository.saveDisableAnimations(_disableAnimations);
      await _settingsRepository.saveAppTheme(_appTheme);
      await _settingsRepository.saveThemeMode(_themeMode);

      final String resolvedDirectoryPath = await _serverStorageService
          .resolveBaseDirectoryPath();

      if (!mounted) return;

      setState(() {
        _resolvedDirectoryPath = resolvedDirectoryPath;
        _statusMessage = null;
      });

      if (_samePath(previousDirectoryPath, resolvedDirectoryPath)) {
        return;
      }
      final List<String> oldServers =
          await _serverStorageService.listServerFolders(previousDirectoryPath);
      if (oldServers.isNotEmpty && mounted) {
        await _offerToMoveServers(previousDirectoryPath, oldServers.length);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = describeError(error);
      });
    }
  }

  static bool _samePath(String a, String b) {
    String clean(String value) => value.replaceAll(RegExp(r'[\\/]+$'), '');
    return clean(a) == clean(b);
  }

  /// The servers folder changed but the old one still has servers: they
  /// would disappear from the list unless moved.
  Future<void> _offerToMoveServers(String previousDirectoryPath, int count) async {
    final String servers = count == 1 ? '1 server' : '$count servers';
    final bool? move = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          icon: const Icon(Icons.drive_file_move_rounded),
          title: Text('Move $servers to the new folder?'),
          content: Text(
            'The old folder still has $servers:\n$previousDirectoryPath\n\n'
            'If you don\'t move them, they won\'t appear in Bifrost until you '
            'switch back. Moving keeps their worlds and settings.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Leave them'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Move'),
            ),
          ],
        );
      },
    );
    if (move != true || !mounted) {
      return;
    }
    setState(() {
      _statusMessage = 'Moving $servers…';
    });
    final ActionResult result =
        await ServerManagerService().moveServersFrom(previousDirectoryPath);
    if (!mounted) return;
    setState(() {
      _statusMessage = result.message;
    });
  }

  Future<void> _launchKofiUrl() async {
    final Uri url = Uri.parse('https://ko-fi.com/arcadelabs');
    try {
      bool launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        launched = await launchUrl(
          url,
          mode: LaunchMode.platformDefault,
        );
      }
      if (!launched) {
        _copyKofiFallback();
      }
    } catch (e) {
      debugPrint('Error launching URL (externalApplication): $e');
      try {
        final bool launchedDefault = await launchUrl(
          url,
          mode: LaunchMode.platformDefault,
        );
        if (!launchedDefault) {
          _copyKofiFallback();
        }
      } catch (err) {
        debugPrint('Error launching URL (platformDefault): $err');
        _copyKofiFallback();
      }
    }
  }

  void _copyKofiFallback() {
    Clipboard.setData(const ClipboardData(text: 'https://ko-fi.com/arcadelabs'));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.greenAccent),
            SizedBox(width: 12),
            Expanded(
              child: Text('Could not open browser. Link copied: ko-fi.com/arcadelabs'),
            ),
          ],
        ),
        duration: Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _setDefaultDirectory(bool value) {
    setState(() {
      _useDefaultDirectory = value;
      if (value) {
        _resolvedDirectoryPath = ServerDirectorySettings.defaultDirectoryPath;
        _statusMessage = null;
      } else if (_customPathController.text.trim().isNotEmpty) {
        _resolvedDirectoryPath = _customPathController.text.trim();
      }
    });
    _saveSettingsQuietly();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _customPathController.dispose();
    super.dispose();
  }

  /// Lets the section widgets in `bifrost_setting_page/` update this state.
  void _update(VoidCallback change) => setState(change);

  Widget _stagger(int index, Widget child) {
    final double start = (index * 0.3).clamp(0.0, 0.6);
    final double end = (start + 0.5).clamp(0.0, 1.0);
    return AnimatedBuilder(
      animation: _entranceController,
      builder: (BuildContext context, Widget? c) {
        final double positionT = Interval(
          start,
          end,
          curve: ExpressiveMotion.defaultSpatial,
        ).transform(_entranceController.value);
        final double opacityT = Interval(
          start,
          end,
          curve: ExpressiveMotion.defaultEffects,
        ).transform(_entranceController.value);
        return Opacity(
          opacity: opacityT,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - positionT)),
            child: c,
          ),
        );
      },
      child: child,
    );
  }

  Color _getThemeColor(String theme) {
    return AppTheme.getThemeColor(theme);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.strings.settings)),
      body: ReadableWidth(child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                const BifrostSpringReveal(child: _SettingsIntro()),
                const SizedBox(height: 16),

                // ---- SECTION 1: System & Permissions ----
                _stagger(0, _PermissionsSection(state: this)),
                const SizedBox(height: 12),

                // ---- SECTION 2: Storage & Backups ----
                _stagger(1, _StorageSection(state: this)),
                const SizedBox(height: 12),

                // ---- SECTION 3: Application Preferences ----
                _stagger(2, _PreferencesSection(state: this)),
                const SizedBox(height: 12),

                // ---- SECTION 4: Support & Project ----
                _stagger(3, _SupportSection(state: this)),
              ],
            )),
    );
  }
}


class _SettingsIntro extends StatelessWidget {
  const _SettingsIntro();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    return Card.filled(
      margin: EdgeInsets.zero,
      color: colors.secondaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.tune_rounded, color: colors.onSecondaryContainer),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: Text(
                context.strings.intro,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colors.onSecondaryContainer,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.strings.introDetails,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSecondaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
