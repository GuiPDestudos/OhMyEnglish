import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_exception.dart';
import '../theme/app_theme.dart';

/// Renderiza um [AsyncValue] com loading, erro (com "Tentar de novo") e vazio.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.data,
    this.onRetry,
    this.isEmpty,
    this.emptyText = 'Nada por aqui ainda.',
  });

  final AsyncValue<T> value;
  final Widget Function(T) data;
  final VoidCallback? onRetry;
  final bool Function(T)? isEmpty;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return value.when(
      skipLoadingOnReload: true,
      loading: () => Center(
        child: Semantics(
          label: 'Carregando',
          child: const CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => _Message(
        icon: Icons.cloud_off_rounded,
        text: messageFor(error),
        actionLabel: onRetry == null ? null : 'Tentar de novo',
        onAction: onRetry,
      ),
      data: (v) {
        if (isEmpty != null && isEmpty!(v)) {
          return _Message(icon: Icons.inbox_rounded, text: emptyText);
        }
        return data(v);
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Gaps.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: scheme.outline),
            const SizedBox(height: Gaps.m),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: Gaps.m),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
