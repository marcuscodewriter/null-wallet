import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'animated_scale_button.dart';
import 'custom_loader.dart';

class GradientButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final double? width;
  final double? height;
  final Gradient? gradient;
  final bool isGlass;
  final double? fontSize;

  const GradientButton({
    super.key,
    required this.text,
    this.onPressed,
    this.icon,
    this.isLoading = false,
    this.width,
    this.height,
    this.gradient,
    this.isGlass = false,
    this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleButton(
      onPressed: isLoading ? null : onPressed,
      child: Container(
        width: width,
        height: height ?? 56,
        decoration: BoxDecoration(
          gradient: onPressed != null
              ? (gradient ??
                  (isGlass
                      ? LinearGradient(
                          colors: [
                            AppTheme.neonPurple.withValues(alpha: 0.2),
                            AppTheme.neonPurple.withValues(alpha: 0.05),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : AppTheme.primaryGradient))
              : const LinearGradient(colors: [
                  Color.fromARGB(222, 0, 0, 0),
                  Color.fromARGB(222, 0, 0, 0)
                ]),
          borderRadius: BorderRadius.circular(16),
          border: isGlass
              ? Border.all(color: AppTheme.neonPurple.withValues(alpha: 0.5))
              : null,
          boxShadow: onPressed != null
              ? [
                  BoxShadow(
                    color: (gradient?.colors.first ?? AppTheme.neonPurple)
                        .withValues(alpha: isGlass ? 0.1 : 0.4),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ]
              : [],
        ),
        child: Material(
          color: Colors.transparent,
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 32,
                    height: 32,
                    child: CustomLoader(
                      width: 32,
                      height: 32,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) ...[
                        Icon(icon,
                            color: Colors.white,
                            size: fontSize != null ? 18 : 22),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        text,
                        style: AppTheme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                          fontSize: fontSize,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
