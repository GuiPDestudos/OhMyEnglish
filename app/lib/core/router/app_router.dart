import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/domain/user.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/lesson/presentation/lesson_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/review/presentation/review_screen.dart';
import '../../features/tracks/presentation/home_screen.dart';
import '../../features/tracks/presentation/track_screen.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const onboarding = '/onboarding';
  static const home = '/home';
  static const profile = '/profile';
  static const review = '/review';
  static String track(String id) => '/tracks/$id';
  static String lesson(String id) => '/lessons/$id';
}

/// Regra de redirecionamento (pura, testável).
///
/// Sem token → `/login`; com token e sem trilha → `/onboarding`; enquanto a
/// sessão é verificada (ou falhou por rede) → `/splash`.
String? authRedirect(AsyncValue<User?> auth, String location) {
  if (auth.hasError || (auth.isLoading && !auth.hasValue)) {
    return location == Routes.splash ? null : Routes.splash;
  }
  final user = auth.value;
  if (user == null) {
    return location == Routes.login || location == Routes.register
        ? null
        : Routes.login;
  }
  if (user.selectedTrackId == null) {
    return location == Routes.onboarding ? null : Routes.onboarding;
  }
  const guestOnly = {Routes.login, Routes.register, Routes.splash};
  return guestOnly.contains(location) ? Routes.home : null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) =>
        authRedirect(ref.read(authControllerProvider), state.matchedLocation),
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: Routes.register, builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: Routes.onboarding,
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: '/tracks/:trackId',
        builder: (_, s) => TrackScreen(trackId: s.pathParameters['trackId']!),
      ),
      GoRoute(
        path: '/lessons/:lessonId',
        builder: (_, s) => LessonScreen(lessonId: s.pathParameters['lessonId']!),
      ),
      GoRoute(path: Routes.review, builder: (_, _) => const ReviewScreen()),
      GoRoute(
        path: Routes.profile,
        builder: (_, _) => const ProfileScreen(),
      ),
    ],
  );
});
