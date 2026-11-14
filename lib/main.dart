import 'package:flutter/material.dart';
import 'package:bifrost/Components/server_navigation_drawer.dart';
import 'package:bifrost/Components/theme.dart';
import 'package:bifrost/Pages/bifrost_dashboard.dart';
import 'package:bifrost/Pages/server_page.dart';
import 'package:bifrost/Pages/server_players_page.dart';
import 'package:bifrost/Pages/server_settings_page.dart';
import 'package:bifrost/Pages/server_terminal_page.dart';
import 'package:bifrost/Pages/server_world_page.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:bifrost/Utils/settings_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final SettingsRepository settingsRepo = const SettingsRepository();
  AppSettings.disableAnimations = await settingsRepo.loadDisableAnimations();
  AppSettings.themeNotifier.value = await settingsRepo.loadAppTheme();
  runApp(const BifrostApp());
}

class BifrostApp extends StatelessWidget {
  const BifrostApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppSettings.themeNotifier,
      builder: (BuildContext context, String currentTheme, Widget? child) {
        return MaterialApp(
          title: 'Bifrost',
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.dark,
          darkTheme: AppTheme.buildTheme(currentTheme),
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
  }
}
