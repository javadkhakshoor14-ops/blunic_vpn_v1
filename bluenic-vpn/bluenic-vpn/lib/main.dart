import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'config.dart';
import 'core/app_state.dart';
import 'ui/home_shell.dart';
import 'ui/splash_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  await runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (FlutterErrorDetails d) {
      FlutterError.presentError(d);
    };
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await AppState.I.preload();
    runApp(const BluenicApp());
  }, (Object e, StackTrace st) {
    debugPrint('Uncaught error: $e');
  });
}

class BluenicApp extends StatelessWidget {
  const BluenicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Obs(builder: (ctx) {
      final s = AppState.I;
      return MaterialApp(
        title: kAppName,
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messengerKey,
        locale: Locale(s.lang),
        supportedLocales: const <Locale>[Locale('fa'), Locale('en')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        themeMode: s.themeMode,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        builder: (context, child) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
              statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
              systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
              systemNavigationBarContrastEnforced: false,
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
        home: const RootGate(),
        // Links such as vless://... can arrive as the "initial route"; ignore them.
        onGenerateInitialRoutes: (String initialRoute) => <Route<dynamic>>[
          MaterialPageRoute<void>(builder: (_) => const RootGate()),
        ],
      );
    });
  }
}

class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      await Future.wait(<Future<void>>[
        AppState.I.init(),
        Future<void>.delayed(const Duration(milliseconds: 2000)),
      ]);
    } catch (_) {}
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      child: _ready
          ? const HomeShell(key: ValueKey<String>('shell'))
          : const SplashScreen(key: ValueKey<String>('splash')),
    );
  }
}
