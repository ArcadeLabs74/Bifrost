// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settings => 'Settings';

  @override
  String get deleteTitle => 'Delete Server';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get newServer => 'New Server';

  @override
  String get prepareFiles => 'Preparing server files...';

  @override
  String get loadError => 'Couldn\'t load your servers';

  @override
  String get filesSafe => 'Your server files have not been deleted.';

  @override
  String get retry => 'Retry';

  @override
  String get grantStorage => 'Grant storage access';

  @override
  String get errorLabel => 'Error';

  @override
  String get start => 'Start';

  @override
  String get stop => 'Stop';

  @override
  String get restart => 'Restart server';

  @override
  String get server => 'Server';

  @override
  String get dashboard => 'Dashboard';

  @override
  String get terminal => 'Terminal';

  @override
  String get players => 'Players';

  @override
  String get world => 'World';

  @override
  String get configuration => 'Configuration';

  @override
  String get serverSettings => 'Server Settings';

  @override
  String get intro => 'Make Bifrost yours';

  @override
  String get introDetails => 'Manage device access, server storage, and how Bifrost looks.';

  @override
  String get openFolder => 'Open Folder';

  @override
  String get console => 'Console';

  @override
  String get downloading => 'Downloading Server';

  @override
  String get cancelDownload => 'Cancel Download';

  @override
  String get emptyTitle => 'No servers yet';

  @override
  String get emptyBody => 'Host your first Minecraft world on this device. Tap New Server to choose a version and get started.';

  @override
  String get loadingWorld => 'Loading world';

  @override
  String get preparing => 'Preparing server';

  @override
  String get offline => 'Offline';

  @override
  String get starting => 'Starting';

  @override
  String get running => 'Running';

  @override
  String get stopping => 'Stopping';

  @override
  String get restarting => 'Restarting';

  @override
  String get stopped => 'Stopped';

  @override
  String statusText(String value) {
    return 'Status: $value';
  }

  @override
  String deletePrompt(String name) {
    return 'Delete $name? This removes the server card and its local files.';
  }
}
