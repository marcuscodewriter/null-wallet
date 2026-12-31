import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../config/theme.dart';
import '../services/nullcard_service.dart';

class NullCardVirtualCard extends StatefulWidget {
  final NullCardCard card;
  final Future<String?> Function(String cardId) getEmbedUrl;

  const NullCardVirtualCard({
    super.key,
    required this.card,
    required this.getEmbedUrl,
  });

  @override
  State<NullCardVirtualCard> createState() => _NullCardVirtualCardState();
}

class _NullCardVirtualCardState extends State<NullCardVirtualCard> {
  bool _expanded = false;
  String? _embedUrl;
  bool _loadingEmbed = false;
  String? _toastMessage;

  Color get _statusColor {
    switch (widget.card.status) {
      case 'OPEN':
        return const Color(0xFF34D399);
      case 'PAUSED':
        return AppTheme.neonPurple;
      default:
        return const Color(0xFFEF4444);
    }
  }

  Future<void> _toggleDetails() async {
    if (_expanded) {
      setState(() => _expanded = false);
      return;
    }

    if (_embedUrl == null) {
      setState(() => _loadingEmbed = true);
      final url = await widget.getEmbedUrl(widget.card.id);
      if (mounted) {
        setState(() {
          _embedUrl = url;
          _loadingEmbed = false;
          _expanded = url != null;
        });
      }
    } else {
      setState(() => _expanded = true);
    }
  }

  void _showToast(String msg) {
    setState(() => _toastMessage = msg);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _toastMessage = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF1A1030), Color(0xFF0D0D1A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AppTheme.glassBorder),
        boxShadow: [
          BoxShadow(
            color: AppTheme.neonPurple.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: AppTheme.primaryGradient,
                          ),
                          child: const Icon(Icons.credit_card_rounded,
                              color: Colors.white, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Virtual Card',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        widget.card.status,
                        style: TextStyle(
                          color: _statusColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeInOut,
                  alignment: Alignment.topCenter,
                  child: _expanded && _embedUrl != null
                      ? SizedBox(
                          height: 100,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: InAppWebView(
                              initialUrlRequest:
                                  URLRequest(url: WebUri(_embedUrl!)),
                              initialSettings: InAppWebViewSettings(
                                javaScriptEnabled: true,
                                transparentBackground: true,
                                domStorageEnabled: true,
                                supportZoom: false,
                                disableHorizontalScroll: true,
                                disableVerticalScroll: true,
                              ),
                              onConsoleMessage: (controller, msg) {
                                if (msg.message.contains('copied') ||
                                    msg.message.contains('Copied')) {
                                  _showToast('Copied to clipboard');
                                }
                              },
                            ),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '\u2022\u2022\u2022\u2022  \u2022\u2022\u2022\u2022  \u2022\u2022\u2022\u2022  ${widget.card.last4}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 2,
                                fontFamily: 'monospace',
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Row(
                              children: [
                                _InfoLabel(
                                    label: 'EXPIRES',
                                    value: '\u2022\u2022/\u2022\u2022'),
                                SizedBox(width: 32),
                                _InfoLabel(
                                    label: 'CVV', value: '\u2022\u2022\u2022'),
                              ],
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: _loadingEmbed ? null : _toggleDetails,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_loadingEmbed)
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: AppTheme.neonPurple.withValues(alpha: 0.6),
                          ),
                        )
                      else
                        Icon(
                          _expanded
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          color: AppTheme.neonPurple.withValues(alpha: 0.7),
                          size: 14,
                        ),
                      const SizedBox(width: 6),
                      Text(
                        _loadingEmbed
                            ? 'Loading...'
                            : _expanded
                                ? 'Hide Details'
                                : 'Show Details',
                        style: TextStyle(
                          color: AppTheme.neonPurple.withValues(alpha: 0.7),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_toastMessage != null)
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded,
                          color: Colors.white.withValues(alpha: 0.7), size: 12),
                      const SizedBox(width: 6),
                      Text(
                        _toastMessage!,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _InfoLabel extends StatelessWidget {
  final String label;
  final String value;

  const _InfoLabel({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.3),
            fontSize: 9,
            fontWeight: FontWeight.w600,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: 1,
          ),
        ),
      ],
    );
  }
}
