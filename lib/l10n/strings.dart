import 'package:bifrost/models/server_phase.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_localizations.dart';
import 'app_localizations_en.dart';

// The app uses the framework Material widgets via material_compat.
const appDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  // ignore: deprecated_member_use
  ...GlobalMaterialLocalizations.delegates,
];

extension LocalizedText on BuildContext {
  AppLocalizations get strings =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      AppLocalizationsEn();

  String phaseLabel(ServerPhase phase) => switch (phase) {
    ServerPhase.offline => strings.offline,
    ServerPhase.starting => strings.starting,
    ServerPhase.running => strings.running,
    ServerPhase.stopping => strings.stopping,
    ServerPhase.restarting => strings.restarting,
    ServerPhase.stopped => strings.stopped,
    ServerPhase.error => strings.errorLabel,
  };
}
