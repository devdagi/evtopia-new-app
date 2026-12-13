import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/network/api_client.dart';
import 'providers/auth_provider.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/register_screen.dart';
import 'screens/edit_profile_screen.dart';
import 'screens/complete_profile_screen.dart';
import 'screens/verify_email_screen.dart';
import 'screens/change_password_screen.dart';
import 'screens/blog_detail_screen.dart';
import 'screens/blogs_screen.dart';
import 'screens/liked_evs_screen.dart';
import 'models/notification_model.dart';
import 'screens/notification_detail_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/post_car_screen.dart';
import 'screens/my_car_screen.dart';
import 'screens/about_screen.dart';
import 'screens/our_service_screen.dart';
import 'screens/dealers_screen.dart';
import 'screens/dealer_profile_screen.dart';
import 'screens/apps_screen.dart';
import 'package:connectivity_wrapper/connectivity_wrapper.dart';
import 'widgets/auth_required.dart';
import 'widgets/app_update_checker.dart';
import 'widgets/connectivity_banner.dart';
import 'providers/connectivity_provider.dart';
import 'core/navigation/root_navigator.dart';
import 'core/theme/app_theme.dart';
import 'providers/theme_provider.dart';
import 'providers/app_language_provider.dart';

/// Root widget: Login, or Verify Email (post-registration), or Home.
class AuthWrapper extends ConsumerWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final onboardingDone = ref.watch(onboardingDoneProvider);
    if (!authState.isInitializing && authState.canShowMainApp) markOnboardingSeenQuietly();
    // The splash stays up while the saved session is being restored.
    return SplashGate(
      ready: !authState.isInitializing,
      child: !onboardingDone && !authState.isInitializing && !authState.canShowMainApp
          // First launch after install: the welcome screens, then login.
          ? OnboardingScreen(onDone: () => ref.read(onboardingDoneProvider.notifier).state = true)
          : _home(authState),
    );
  }

  Widget _home(AuthState authState) {
    // While restoring session: if a token exists, show a brief loader instead of
    // Welcome — otherwise offline launches flash the login screen before restore.
    if (authState.isInitializing) {
      final hasToken = ApiClient().token != null && ApiClient().token!.isNotEmpty;
      if (hasToken) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
      return const LoginScreen();
    }
    if (authState.canShowMainApp) {
      if (authState.isAuthenticated &&
          authState.user?.profileIncomplete == true) {
        return const CompleteProfileScreen();
      }
      return const MainShellScreen();
    }
    return const LoginScreen();
  }
}

/// Smooth slide + fade transition for auth flow (login → register → forgot → OTP → reset).
Route<T> _buildAuthRoute<T>(Widget page, [RouteSettings? settings]) {
  return PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      const curve = Curves.easeOutCubic;
      final curvedAnimation = CurvedAnimation(
        parent: animation,
        curve: curve,
        reverseCurve: Curves.easeInCubic,
      );
      final fade = Tween<double>(begin: 0, end: 1).animate(curvedAnimation);
      final slide = Tween<Offset>(
        begin: const Offset(0.04, 0),
        end: Offset.zero,
      ).animate(curvedAnimation);
      return FadeTransition(
        opacity: fade,
        child: SlideTransition(
          position: slide,
          child: child,
        ),
      );
    },
  );
}

MaterialPageRoute<T> _authRoute<T>(
  RouteSettings settings,
  Widget child, {
  required String intendedRoute,
}) {
  return MaterialPageRoute<T>(
    settings: settings,
    builder: (_) => AuthRequired(
      intendedRoute: intendedRoute,
      child: child,
    ),
  );
}

class EvtopiaApp extends ConsumerWidget {
  const EvtopiaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final lang = ref.watch(appLanguageProvider);

    return ConnectivityAppWrapper(
      app: MaterialApp(
        navigatorKey: rootNavigatorKey,
        title: 'Evtopia',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        locale: Locale(lang),
        supportedLocales: const [Locale('en'), Locale('am')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        initialRoute: '/',
        builder: (context, child) {
          final isConnected = ref.watch(connectivityProvider);
          return AppUpdateChecker(
            child: Stack(
              children: [
                child!,
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    transitionBuilder: (Widget child, Animation<double> animation) {
                      return SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, -1),
                          end: Offset.zero,
                        ).animate(CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                          reverseCurve: Curves.easeInBack,
                        )),
                        child: child,
                      );
                    },
                    child: !isConnected
                        ? const ConnectivityBanner(key: ValueKey('offline_banner'))
                        : const SizedBox.shrink(key: ValueKey('online_placeholder')),
                  ),
                ),
              ],
            ),
          );
        },
        onGenerateRoute: (settings) {
          switch (settings.name) {
            case '/':
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const AuthWrapper(),
              );
            case '/login':
              return _buildAuthRoute(const LoginScreen(), settings);
            case '/register':
              return _buildAuthRoute(const RegisterScreen(), settings);
            case '/home':
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const MainShellScreen(),
              );
            case '/edit-profile':
              return _authRoute(
                settings,
                const EditProfileScreen(),
                intendedRoute: '/edit-profile',
              );
            case '/complete-profile':
              return _authRoute(
                settings,
                const CompleteProfileScreen(),
                intendedRoute: '/complete-profile',
              );
            case '/change-password':
              return _authRoute(
                settings,
                const ChangePasswordScreen(),
                intendedRoute: '/change-password',
              );
            case '/liked-evs':
              return _authRoute(
                settings,
                const LikedEvsScreen(),
                intendedRoute: '/liked-evs',
              );
            case '/notifications':
              return _authRoute(
                settings,
                const NotificationsScreen(),
                intendedRoute: '/notifications',
              );
            case '/notification-detail': {
              final notification =
                  settings.arguments is NotificationModel
                      ? settings.arguments as NotificationModel
                      : null;
              if (notification == null) break;
              return _authRoute(
                settings,
                NotificationDetailScreen(notification: notification),
                intendedRoute: '/notifications',
              );
            }
            case '/blogs':
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const BlogsScreen(),
              );
            case '/blog-detail': {
              final args = settings.arguments;
              final id = args is int
                  ? args
                  : args is num
                      ? args.toInt()
                      : int.tryParse(args?.toString() ?? '');
              if (id == null) break;
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => BlogDetailScreen(postId: id),
              );
            }
            case '/post-car':
              return _authRoute(
                settings,
                const PostCarScreen(),
                intendedRoute: '/post-car',
              );
            case '/my-car':
              return _authRoute(
                settings,
                const MyCarScreen(),
                intendedRoute: '/my-car',
              );
            case '/about':
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const AboutScreen(),
              );
            case '/apps':
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const AppsScreen(),
              );
            case '/our-service':
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const OurServiceScreen(),
              );
            case '/dealers':
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const DealersScreen(),
              );
            case '/dealer-profile': {
              final slug = settings.arguments?.toString() ?? '';
              if (slug.isEmpty) break;
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => DealerProfileScreen(slug: slug),
              );
            }
            case '/verify-email':
              return _buildAuthRoute(const VerifyEmailScreen(), settings);
            default:
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const AuthWrapper(),
              );
          }
          return null;
        },
      ),
    );
  }
}
