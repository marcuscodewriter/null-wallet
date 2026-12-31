import 'package:flutter/material.dart';
import '../main.dart'; // Access global keys
import '../widgets/glass_notification.dart';
import '../utils/logger.dart';
import 'dart:async';

class NotificationService {
  static OverlayEntry? _overlayEntry;
  static Timer? _timer;
  static GlobalKey<_AnimatedNotificationState>? _notificationKey;

  static void show(
    String message, {
    NotificationType type = NotificationType.success,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    // Remove existing with animation if possible, or instantly if needed
    _removeCurrent(instantly: true);

    final targetContext = navigatorKey.currentContext;
    if (targetContext == null) {
      logDebug("[NotificationService] No context available to show: $message");
      return;
    }

    final overlayState = navigatorKey.currentState?.overlay;
    if (overlayState == null) {
      logDebug("[NotificationService] No overlay state available");
      return;
    }

    _notificationKey = GlobalKey<_AnimatedNotificationState>();

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) => Positioned(
        top: MediaQuery.of(overlayContext).viewPadding.top + 10,
        left: 0,
        right: 0,
        child: Material(
          color: Colors.transparent,
          child: _AnimatedNotification(
            key: _notificationKey,
            child: GlassNotification(
              message: message,
              type: type,
              onDismiss: () => _removeCurrent(),
              actionLabel: actionLabel,
              onAction: onAction,
            ),
          ),
        ),
      ),
    );

    overlayState.insert(_overlayEntry!);

    // Auto dismiss
    _timer = Timer(duration, () {
      _removeCurrent();
    });
  }

  static void _removeCurrent({bool instantly = false}) {
    _timer?.cancel();
    _timer = null;

    if (instantly || _notificationKey?.currentState == null) {
      _overlayEntry?.remove();
      _overlayEntry = null;
      _notificationKey = null;
    } else {
      // Trigger exit animation
      _notificationKey!.currentState!.animateOut().then((_) {
        _overlayEntry?.remove();
        _overlayEntry = null;
        _notificationKey = null;
      });
    }
  }
}

class _AnimatedNotification extends StatefulWidget {
  final Widget child;

  const _AnimatedNotification({Key? key, required this.child})
      : super(key: key);

  @override
  State<_AnimatedNotification> createState() => _AnimatedNotificationState();
}

class _AnimatedNotificationState extends State<_AnimatedNotification>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _offsetAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    _offsetAnimation = Tween<Offset>(
      begin: const Offset(0, -1.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInBack,
    ));

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeIn,
    );

    _controller.forward();
  }

  Future<void> animateOut() async {
    await _controller.reverse();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _offsetAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: widget.child,
      ),
    );
  }
}
