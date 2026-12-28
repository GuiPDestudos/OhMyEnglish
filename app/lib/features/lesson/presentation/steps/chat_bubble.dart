import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Balão da conversa: do personagem (com avatar) ou do aluno.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.text,
    required this.isUser,
    required this.emoji,
    required this.name,
    this.trailing,
    this.faded = false,
  });

  final String text;
  final bool isUser;
  final String emoji;
  final String name;
  final Widget? trailing;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = isUser
        ? theme.colorScheme.primary
        : theme.colorScheme.surfaceContainerHighest;
    final fg = isUser ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface;
    final bubble = Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Gaps.m, vertical: Gaps.s + 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppTheme.radius),
        ),
        child: Text(
          text,
          style: theme.textTheme.titleMedium?.copyWith(color: fg),
        ),
      ),
    );
    return Opacity(
      opacity: faded ? 0.65 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment:
              isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (!isUser) ...[
              Semantics(
                label: name,
                child: CircleAvatar(
                  backgroundColor: theme.colorScheme.secondaryContainer,
                  child: Text(emoji, style: const TextStyle(fontSize: 22)),
                ),
              ),
              const SizedBox(width: Gaps.s),
            ],
            bubble,
            ?trailing,
          ],
        ),
      ),
    );
  }
}
