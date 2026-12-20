import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

final language = AppLanguage();
String tr(String zh, String en) =>
    language.value.languageCode == 'en' ? en : zh;

class AppLanguage extends ValueNotifier<Locale> with WidgetsBindingObserver {
  AppLanguage() : super(const Locale('zh', 'CN'));
  String choice = 'system';
  Future<void> init() async {
    choice = (await SharedPreferences.getInstance()).getString('language') ??
        'system';
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  void refresh() {
    final code = choice == 'system'
        ? WidgetsBinding.instance.platformDispatcher.locale.languageCode
        : choice;
    value = code == 'zh' ? const Locale('zh', 'CN') : const Locale('en', 'US');
  }

  @override
  void didChangeLocales(List<Locale>? locales) => refresh();

  Future<void> select(String code) async {
    choice = code;
    refresh();
    await (await SharedPreferences.getInstance()).setString('language', code);
  }
}
