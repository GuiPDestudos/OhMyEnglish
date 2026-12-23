import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class Routes {
  static const login = '/login';
  static const register = '/register';
  static const onboarding = '/onboarding';
  static const home = '/home';
  static const profile = '/profile';
  static String track(String id) => '/tracks/$id';
  static String lesson(String id) => '/lessons/$id';
}

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.name);
  final String name;

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(name)));
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: Routes.login,
    routes: [
      GoRoute(path: Routes.login, builder: (_, _) => const _Placeholder('login')),
      GoRoute(
        path: Routes.register,
        builder: (_, _) => const _Placeholder('register'),
      ),
      GoRoute(
        path: Routes.onboarding,
        builder: (_, _) => const _Placeholder('onboarding'),
      ),
      GoRoute(path: Routes.home, builder: (_, _) => const _Placeholder('home')),
      GoRoute(
        path: '/tracks/:trackId',
        builder: (_, s) => _Placeholder('track ${s.pathParameters['trackId']}'),
      ),
      GoRoute(
        path: '/lessons/:lessonId',
        builder: (_, s) =>
            _Placeholder('lesson ${s.pathParameters['lessonId']}'),
      ),
      GoRoute(
        path: Routes.profile,
        builder: (_, _) => const _Placeholder('profile'),
      ),
    ],
  );
});
