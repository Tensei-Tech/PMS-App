// lib/main.dart
// App entry point: multi-provider setup, named routing, lifecycle handling.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'; // PLATFORM FIX: Web-only URL strategy guard
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/news_provider.dart';
import 'providers/case_provider.dart';
import 'providers/module_registry.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';
import 'theme/app_theme.dart';
import 'utils/app_constants.dart';
import 'utils/font_preloader.dart';
import 'utils/pdf_loading_helper.dart';
import 'utils/notification_service.dart';
import 'services/fcm_service.dart';
import 'providers/notification_provider.dart';
import 'screens/login_screen.dart';
import 'screens/pms_splash_screen.dart';
import 'screens/register_screen.dart';
import 'screens/register_pin_setup_screen.dart';
import 'screens/pending_approval_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/transfer_request_screen.dart';
import 'screens/transfer_status_screen.dart';
import 'screens/pending_transfers_screen.dart';
import 'screens/login_security_screen.dart';
import 'screens/app_settings_screen.dart';
import 'screens/classification_list_screen.dart';
import 'screens/standalone_selection_screen.dart';
import 'services/api_config.dart';
import 'services/app_preloader.dart';
import 'services/backend_case_service.dart';
import 'widgets/app_update_gate.dart';
import 'widgets/connectivity_banner.dart';
import 'services/ui_config_service.dart';
import 'services/case_service.dart';
import 'providers/connectivity_provider.dart';
import 'package:flutter_web_plugins/url_strategy.dart'; // PLATFORM FIX: Web path URL routing parity

import 'dart:ui';

// ── FCM Background Message Handler ──────────────────────────────────────────
// Must be a top-level function (not a class method) per firebase_messaging docs.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Ensure Firebase is initialized for background isolate.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('[FCM] Background message: ${message.notification?.title}');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await UiConfigService.initialize();

  // Pre-warm backend immediately on startup to avoid standby delays
  ApiConfig.prewarmBackend();
  unawaited(BackendCaseService().fetchActDataMap());
  unawaited(CaseService().fetchDesignations());
  unawaited(CaseService().fetchGroupCategories(1));
  unawaited(CaseService().fetchGroupCategories(2));

  // Catch all Flutter framework errors so they show in console, not white screen.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('[FLUTTER ERROR] ${details.exceptionAsString()}');
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('[ASYNC ERROR] $error\n$stack');
    return true; // handled
  };

  try {
    if (kIsWeb) {
      usePathUrlStrategy(); // PLATFORM FIX: enable clean URLs on web without hash
    }

    // Initialize Firebase (Supports all platforms including Web)
    try {
      await Future.any([
        Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
        Future.delayed(const Duration(seconds: 5)).then((_) {
          throw TimeoutException('Firebase initialization timed out');
        }),
      ]);
    } catch (e) {
      debugPrint('[MAIN] Firebase initialization timed out/failed: $e');
    }

    // Register FCM background message handler (must be called before runApp).
    // PLATFORM FIX: Background messaging is NOT supported on web.
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );
    }

    // System chrome setup (fast, no await needed)
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    // Initialize local notifications (calendar reminders)
    // PLATFORM FIX: flutter_local_notifications does not support web.
    if (!kIsWeb) {
      NotificationService().initialize();
    }

    // Initialize FCM push notifications BEFORE runApp
    // so the foreground stream is ready when NotificationProvider starts listening.
    try {
      unawaited(FcmService().initialize());
    } catch (e) {
      debugPrint('[MAIN] FCM init failed (non-fatal): $e');
    }
  } catch (e, stack) {
    debugPrint('[MAIN] Pre-runApp initialization error: $e');
    debugPrint('[MAIN] Stack: $stack');
  }

  // Web: load the Poppins weights before the first frame, so the text does
  // not redraw (blink) a few seconds after the app opens.
  if (kIsWeb) await preloadAppFonts();

  runApp(
    MultiProvider(
      providers: [
        // Critical providers (fast initialization)
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => ConnectivityProvider()),
        ChangeNotifierProvider(create: (_) => NewsProvider()),
        ChangeNotifierProvider(create: (_) => CaseProvider()),
        ChangeNotifierProvider(
          create: (_) {
            final np = NotificationProvider();
            // Start listening to FCM stream after provider is created.
            np.startListening();
            return np;
          },
        ),
        // Lazy-loaded module providers (initialized but not pre-fetching data)
        ...moduleProviders,
      ],
      child: const PoliceMgmtApp(),
    ),
  );
}

class PoliceMgmtApp extends StatefulWidget {
  const PoliceMgmtApp({super.key});

  @override
  State<PoliceMgmtApp> createState() => _PoliceMgmtAppState();
}

/// ISSUE 3: WidgetsBindingObserver detects app lifecycle changes for auto-lock.
class _PoliceMgmtAppState extends State<PoliceMgmtApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  late final AppLifecycleListener _lifecycleListener;

  // The animated splash plays once when the app opens; the sign-in check
  // runs underneath it.
  final SplashStyle _splashStyle = launchSplashStyle();
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycleListener = AppLifecycleListener(onResume: _handleAppResume);
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // No PIN or fingerprint prompt on resume: the user stays on the screen
  // they were using. Only the network status is refreshed.
  void _handleAppResume() {
    if (!mounted) return;
    unawaited(
      context.read<ConnectivityProvider>().checkConnection(background: true),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final auth = context.read<AuthProvider>();

    // User requested to NOT lock when app is in 'recents' (inactive/paused)
    /*
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Immediate lock on background
      auth.lockApp();
    } else
    */
    if (state == AppLifecycleState.detached) {
      // App fully closed → lock immediately
      auth.lockApp();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final auth = context.watch<AuthProvider>();
    _preloadDashboardData(auth);

    return MaterialApp(
      title: 'Police Management System',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navKey,
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      theme: AppTheme.lightTheme(fontScale: settings.fontScale),
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
      locale: settings.locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,

      // ── Named routes ───────────────────────────────────────────────────────
      routes: {
        AppRoutes.login: (_) => const LoginScreen(),
        AppRoutes.register: (ctx) {
          final auth = ctx.read<AuthProvider>();
          // Registration is pre-auth only — never stack it on an active dashboard.
          if (auth.isSessionActive) return const DashboardScreen();
          return const RegisterScreen();
        },
        AppRoutes.registerPendingApproval: (_) => const PendingApprovalScreen(),
        AppRoutes.forgotPassword: (_) => const ForgotPasswordScreen(),
        AppRoutes.dashboard: (_) => const DashboardScreen(),
        AppRoutes.profile: (_) => const ProfileScreen(),
        AppRoutes.transferRequest: (_) => const TransferRequestScreen(),
        AppRoutes.pendingTransfers: (_) => const PendingTransfersScreen(),
        AppRoutes.transferStatus: (_) => const TransferStatusScreen(),
        AppRoutes.loginSecurity: (_) => const LoginSecurityScreen(),
        AppRoutes.appSettings: (_) => const AppSettingsScreen(),
        AppRoutes.standaloneCategories: (_) =>
            const StandaloneSelectionScreen(),
      },
      onGenerateRoute: (settings) {
        if (settings.name == AppRoutes.registerPinSetup) {
          final draft = settings.arguments as RegistrationDraft;
          return AppTheme.fadeSlideRoute(
            page: RegisterPinSetupScreen(draft: draft),
          );
        }
        // Classification list with type argument
        if (settings.name == AppRoutes.classificationList) {
          final type = settings.arguments as String? ?? 'All';
          return AppTheme.fadeSlideRoute(
            page: ClassificationListScreen(classificationType: type),
          );
        }
        return null;
      },

      // ── Initial route based on auth state ─────────────────────────────────
      // isRegistered → show PIN screen (lock screen),
      // else → show Login (fresh install)
      home: _buildHome(auth),
      builder: (context, child) {
        final settings = context.watch<SettingsProvider>();
        // User interaction ping for inactivity timer + global font scaler.
        return MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(settings.fontScale)),
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) =>
                context.read<AuthProvider>().onUserInteraction(),
            onPointerMove: (_) =>
                context.read<AuthProvider>().onUserInteraction(),
            onPointerSignal: (_) =>
                context.read<AuthProvider>().onUserInteraction(),
            // Update gate sits above the lock screen so a required update
            // cannot be bypassed.
            child: ConnectivityBannerWrapper(
              navigatorKey: _navKey,
              child: AppUpdateGate(
                child: _AppLockNavigator(
                  navigatorKey: _navKey,
                  splashDone: _splashDone,
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Signed in (at app start, while the splash plays, or right after login):
  /// load the dashboard's data now, so it is there when the dashboard opens.
  void _preloadDashboardData(AuthProvider auth) {
    if (!auth.isInitialized || !auth.isSessionActive || auth.uid.isEmpty) {
      return;
    }
    AppPreloader.start(
      PreloadTarget(
        uid: auth.uid,
        stateCode: auth.stateCode,
        station: auth.activeStation,
      ),
    );
  }

  Widget _buildHome(AuthProvider auth) {
    // Keep the splash up until it has played and the sign-in is checked.
    if (!_splashDone || !auth.isInitialized) {
      return PmsSplashScreen(
        style: _splashStyle,
        onFinished: () {
          if (mounted) setState(() => _splashDone = true);
        },
      );
    }

    if (auth.isSessionActive && auth.isAccountActive) {
      return const DashboardScreen();
    }
    return const LoginScreen();
  }
}

/// Widget that listens to auth state and navigates to PIN screen when locked.
/// Uses navigatorKey instead of context to avoid "context does not include a Navigator" error.
class _AppLockNavigator extends StatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget? child;

  /// While the splash is playing, do not jump to the login screen.
  final bool splashDone;
  const _AppLockNavigator({
    required this.navigatorKey,
    this.splashDone = true,
    this.child,
  });

  @override
  State<_AppLockNavigator> createState() => _AppLockNavigatorState();
}

class _AppLockNavigatorState extends State<_AppLockNavigator> {
  bool _wasLocked = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (!auth.isInitialized || !widget.splashDone) {
      return widget.child ?? const SizedBox.shrink();
    }

    // Handle navigation when app becomes locked
    if (!auth.isSessionActive && auth.isRegistered) {
      if (!_wasLocked) {
        _wasLocked = true;
        // Use navigatorKey instead of Navigator.of(context) to avoid context issues
        // Schedule navigation after build completes
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              auth.isInitialized &&
              !auth.isSessionActive &&
              auth.isRegistered) {
            final nav = widget.navigatorKey.currentState;
            if (nav != null) {
              nav.pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
            }
          }
        });
      }
    } else if (auth.isSessionActive) {
      _wasLocked = false;
    }

    return widget.child ?? const SizedBox.shrink();
  }
}
