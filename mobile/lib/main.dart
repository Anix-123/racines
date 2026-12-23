import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'store.dart';
import 'widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RacinesApp());
}

class RacinesApp extends StatefulWidget {
  const RacinesApp({super.key});
  @override
  State<RacinesApp> createState() => _RacinesAppState();
}

class _RacinesAppState extends State<RacinesApp> {
  final AppStore store = AppStore();

  @override
  void initState() {
    super.initState();
    store.init();
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Racines — L'arbre de votre famille",
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          if (store.loading) {
            return const _Splash();
          }
          if (!store.connected) {
            return AuthScreen(store: store);
          }
          return HomeShell(store: store);
        },
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.park_rounded, size: 64, color: kGreen),
            SizedBox(height: 12),
            Text('Racines', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: kGreen)),
            SizedBox(height: 16),
            CircularProgressIndicator(color: kGreen),
          ],
        ),
      ),
    );
  }
}
