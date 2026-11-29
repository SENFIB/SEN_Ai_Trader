import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'engine.dart';
import 'ui.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(App(Engine(prefs)));
}

class App extends StatelessWidget {
  final Engine engine;
  const App(this.engine, {super.key});

  ThemeData _theme(Brightness b) => ThemeData(
        useMaterial3: true,
        brightness: b,
        colorSchemeSeed: const Color(0xFF00BFA5),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: engine,
      builder: (_, __) => MaterialApp(
        title: 'SEN Ai Trader',
        debugShowCheckedModeBanner: false,
        themeMode: engine.dark ? ThemeMode.dark : ThemeMode.light,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        locale: const Locale('fa'),
        supportedLocales: const [Locale('fa'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (ctx, child) => Column(children: [
          const RiskBanner(), // همیشه ثابت بالای برنامه
          Expanded(
            child: MediaQuery.removePadding(
                context: ctx, removeTop: true, child: child!),
          ),
        ]),
        home: HomePage(engine),
      ),
    );
  }
}
