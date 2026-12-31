import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'glass_container.dart';

enum NotificationType { success, error, info }

class GlassNotification extends StatelessWidget {
  final String message;
  final NotificationType type;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  const GlassNotification({
    super.key,
    required this.message,
    this.type = NotificationType.success,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    Color iconColor;
    IconData iconData;
    List<Color> gradientColors;

    switch (type) {
      case NotificationType.success:
        iconColor = AppTheme.neonPurple;
        iconData = Icons.check_circle_rounded;
        gradientColors = [
          AppTheme.neonPurple.withValues(alpha: 0.2),
          AppTheme.neonPurple.withValues(alpha: 0.05)
        ];
        break;
      case NotificationType.error:
        iconColor = Colors.redAccent;
        iconData = Icons.error_rounded;
        gradientColors = [
          Colors.redAccent.withValues(alpha: 0.2),
          Colors.redAccent.withValues(alpha: 0.05)
        ];
        break;
      case NotificationType.info:
        iconColor = AppTheme.neonPurple;
        iconData = Icons.info_rounded;
        gradientColors = [
          AppTheme.neonPurple.withValues(alpha: 0.2),
          AppTheme.neonPurple.withValues(alpha: 0.05)
        ];
        break;
    }

    return Dismissible(
        key: key ?? UniqueKey(),
        direction: DismissDirection.up,
        onDismissed: (_) => onDismiss(),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: GlassContainer(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: gradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: iconColor.withValues(alpha: 0.3),
              width: 1,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(iconData, color: iconColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: AppTheme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () {
                      onAction!();
                      onDismiss();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.2)),
                      ),
                      child: Text(
                        actionLabel!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onDismiss,
                  child: const Icon(
                    Icons.close_rounded,
                    color: AppTheme.textGrey,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        )
        // .animate()
        // .slideY(
        //     begin: -1, end: 0, duration: 400.ms, curve: Curves.easeOutBack)
        // .fadeIn(duration: 300.ms),
        );
  }
}
