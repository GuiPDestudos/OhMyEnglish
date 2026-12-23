import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/brand_header.dart';
import 'auth_controller.dart';

/// Mostrada enquanto a sessão é verificada; em falha de rede oferece retry.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(Gaps.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandHeader(),
              const SizedBox(height: Gaps.l),
              if (auth.hasError) ...[
                Text(
                  messageFor(auth.error!),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: Gaps.m),
                FilledButton.icon(
                  onPressed: () =>
                      ref.read(authControllerProvider.notifier).retry(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Tentar de novo'),
                ),
              ] else
                const CircularProgressIndicator(),
            ],
          ),
        ),
      ),
    );
  }
}
