import 'package:bifrost/l10n/strings.dart';
import 'package:bifrost/l10n/app_localizations.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:bifrost/components/material_compat.dart';
import 'package:bifrost/components/server_navigation_drawer.dart';
import 'package:bifrost/components/theme.dart';
import 'package:bifrost/pages/bifrost_dashboard.dart';
import 'package:bifrost/pages/server_page.dart';
import 'package:bifrost/pages/server_players_page.dart';
import 'package:bifrost/pages/server_settings_page.dart';
import 'package:bifrost/pages/server_terminal_page.dart';
import 'package:bifrost/pages/server_world_page.dart';
import 'package:bifrost/services/server_manager_service.dart';
import 'package:bifrost/utils/settings_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final SettingsRepository settingsRepo = const SettingsRepository();
  AppSettings.disableAnimations = await settingsRepo.loadDisableAnimations();
  AppSettings.themeNotifier.value = await settingsRepo.loadAppTheme();
  AppSettings.themeModeNotifier.value = await settingsRepo.loadThemeMode();
  runApp(const BifrostApp());
}

class BifrostApp extends StatelessWidget {
  const BifrostApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Rebuild when the theme or light/dark mode changes, and pick up the
    // wallpaper colours for the Material You theme (Android 12+).
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[
            AppSettings.themeNotifier,
            AppSettings.themeModeNotifier,
          ]),
          builder: (BuildContext context, Widget? child) {
            final String currentTheme = AppSettings.themeNotifier.value;
            return MaterialApp(
          title: 'Bifrost',
          localizationsDelegates: appDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          debugShowCheckedModeBanner: false,
          themeMode: AppTheme.themeModeFrom(AppSettings.themeModeNotifier.value),
          theme: AppTheme.buildTheme(
            currentTheme,
            brightness: Brightness.light,
            dynamicScheme: lightDynamic,
          ),
          darkTheme: AppTheme.buildTheme(
            currentTheme,
            dynamicScheme: darkDynamic,
          ),
          // Mirror the system "Remove animations" setting into AppSettings,
          // which every animated widget checks.
          builder: (BuildContext context, Widget? child) {
            AppSettings.systemDisabledAnimations =
                MediaQuery.disableAnimationsOf(context);
            return child ?? const SizedBox.shrink();
          },
          home: const HomePage(),
          onGenerateRoute: (RouteSettings settings) {
            final String? serverPath = settings.arguments as String?;
            if (serverPath == null) {
              return null;
            }
            final ServerManagerService serverManager = ServerManagerService();
            final Widget page = switch (settings.name) {
              ServerRoutes.dashboard => ServerPage(
                  serverPath: serverPath,
                  serverManager: serverManager,
                ),
              ServerRoutes.terminal => TerminalPage(
                  serverPath: serverPath,
                  serverManager: serverManager,
                ),
              ServerRoutes.players => ServerPlayersPage(
                  serverPath: serverPath,
                  serverManager: serverManager,
                ),
              ServerRoutes.world => WorldPage(
                  serverPath: serverPath,
                  serverManager: serverManager,
                ),
              ServerRoutes.settings => ServerSettingsPage(
                  serverPath: serverPath,
                  serverManager: serverManager,
                ),
              _ => const HomePage(),
            };
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (BuildContext context) => page,
            );
          },
            );
          },
        );
      },
    );
  }
}
