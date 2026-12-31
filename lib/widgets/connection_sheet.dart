import 'package:flutter/material.dart';
import 'package:null_wallet/config/theme.dart';
import 'package:null_wallet/widgets/gradient_button.dart';

enum ConnectionValidationStatus { valid, invalid, scam, unknown }

class ConnectionSheet extends StatelessWidget {
  final String title;
  final String url;
  final String? iconUrl;
  final String? description;
  final ConnectionValidationStatus validationStatus;

  const ConnectionSheet({
    super.key,
    required this.title,
    required this.url,
    this.iconUrl,
    this.description,
    this.validationStatus = ConnectionValidationStatus.unknown,
  });

  @override
  Widget build(BuildContext context) {
    Color statusColor = AppTheme.neonPurple;
    IconData statusIcon = Icons.link_rounded;
    String? statusMessage;

    switch (validationStatus) {
      case ConnectionValidationStatus.scam:
        statusColor = Colors.red;
        statusIcon = Icons.warning_rounded;
        statusMessage = 'Warning: This domain is flagged as a scam.';
        break;
      case ConnectionValidationStatus.invalid:
        statusColor = Colors.orange;
        statusIcon = Icons.broken_image_rounded;
        statusMessage = 'Warning: Domain verification failed.';
        break;
      case ConnectionValidationStatus.valid:
        statusColor = Colors.green;
        statusIcon = Icons.verified_user_rounded;
        break;
      case ConnectionValidationStatus.unknown:
        statusColor = Colors.grey;
        statusIcon = Icons.help_outline_rounded;
        statusMessage = 'Unverified domain. Proceed with caution.';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: AppTheme.spaceCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppTheme.glassBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.textGrey.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: iconUrl != null
                ? Image.network(
                    iconUrl!,
                    width: 32,
                    height: 32,
                    errorBuilder: (context, error, stackTrace) =>
                        Icon(statusIcon, color: statusColor, size: 32),
                  )
                : Icon(statusIcon, color: statusColor, size: 32),
          ),
          const SizedBox(height: 16),
          Text(
            'Connect to $title?',
            style: AppTheme.textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            url,
            style: AppTheme.textTheme.bodyMedium
                ?.copyWith(color: AppTheme.textGrey),
            textAlign: TextAlign.center,
          ),
          if (description != null && description!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              description!,
              style: AppTheme.textTheme.bodySmall?.copyWith(
                color: Colors.white70,
              ),
              textAlign: TextAlign.center,
              // maxLines: 2,
              // overflow: TextOverflow.ellipsis,
            ),
          ],
          if (statusMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: statusColor.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon, color: statusColor, size: 16),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      statusMessage,
                      style: TextStyle(color: statusColor, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 32),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel',
                      style: TextStyle(color: Colors.grey)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: GradientButton(
                  text: 'Connect',
                  onPressed: () => Navigator.pop(context, true),
                  // color: validationStatus == ConnectionValidationStatus.scam
                  //     ? Colors.red
                  //     : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
