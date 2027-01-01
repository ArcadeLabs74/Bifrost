// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get settings => 'सेटिंग';

  @override
  String get deleteTitle => 'सर्वर हटाएँ';

  @override
  String get cancel => 'रद्द करें';

  @override
  String get delete => 'हटाएँ';

  @override
  String get newServer => 'नया सर्वर';

  @override
  String get prepareFiles => 'सर्वर की फ़ाइलें तैयार हो रही हैं…';

  @override
  String get loadError => 'आपके सर्वर लोड नहीं हो सके';

  @override
  String get filesSafe => 'आपके सर्वर की फ़ाइलें सुरक्षित हैं।';

  @override
  String get retry => 'फिर कोशिश करें';

  @override
  String get grantStorage => 'स्टोरेज की अनुमति दें';

  @override
  String get errorLabel => 'त्रुटि';

  @override
  String get start => 'शुरू';

  @override
  String get stop => 'रोकें';

  @override
  String get restart => 'सर्वर फिर शुरू करें';

  @override
  String get server => 'सर्वर';

  @override
  String get dashboard => 'डैशबोर्ड';

  @override
  String get terminal => 'टर्मिनल';

  @override
  String get players => 'खिलाड़ी';

  @override
  String get world => 'दुनिया';

  @override
  String get configuration => 'कॉन्फ़िगरेशन';

  @override
  String get serverSettings => 'सर्वर सेटिंग';

  @override
  String get intro => 'Bifrost को अपने हिसाब से बदलें';

  @override
  String get introDetails => 'डिवाइस की अनुमतियाँ, सर्वर का स्टोरेज और Bifrost का रूप बदलें।';

  @override
  String get openFolder => 'फ़ोल्डर खोलें';

  @override
  String get console => 'कंसोल';

  @override
  String get downloading => 'सर्वर डाउनलोड हो रहा है';

  @override
  String get cancelDownload => 'डाउनलोड रद्द करें';

  @override
  String get emptyTitle => 'अभी कोई सर्वर नहीं है';

  @override
  String get emptyBody => 'इस डिवाइस पर अपनी पहली Minecraft दुनिया होस्ट करें। वर्शन चुनने और शुरू करने के लिए नया सर्वर दबाएँ।';

  @override
  String get loadingWorld => 'दुनिया लोड हो रही है';

  @override
  String get preparing => 'सर्वर तैयार हो रहा है';

  @override
  String get offline => 'ऑफ़लाइन';

  @override
  String get starting => 'शुरू हो रहा है';

  @override
  String get running => 'चालू';

  @override
  String get stopping => 'रुक रहा है';

  @override
  String get restarting => 'फिर शुरू हो रहा है';

  @override
  String get stopped => 'बंद';

  @override
  String statusText(String value) {
    return 'स्थिति: $value';
  }

  @override
  String deletePrompt(String name) {
    return 'क्या आप $name हटाना चाहते हैं? सर्वर कार्ड और उसकी स्थानीय फ़ाइलें हट जाएँगी।';
  }
}
