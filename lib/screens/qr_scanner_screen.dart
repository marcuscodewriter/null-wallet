import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../config/theme.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';

class QRScannerScreen extends StatefulWidget {
  const QRScannerScreen({super.key});

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen>
    with WidgetsBindingObserver {
  final MobileScannerController controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    returnImage: false,
  );
  bool _hasScanned = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // MobileScanner handles camera lifecycle automatically mostly,
    // but good practice to handle it if needed.
    super.didChangeAppLifecycleState(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  void _handleScannedBarcode(BarcodeCapture capture) {
    if (_hasScanned) return;

    final barcodes = capture.barcodes;
    if (barcodes.isNotEmpty) {
      final data = barcodes.first.rawValue;
      if (data != null) {
        _hasScanned = true;
        _processData(data);
      }
    }
  }

  void _processData(String data) {
    final trimmedData = data.trim();

    // Check for WalletConnect URI
    if (trimmedData.startsWith('wc:')) {
      Navigator.pop(context, trimmedData);
      return;
    }

    // Validate if it's a Solana address (32-44 characters)
    if (trimmedData.length >= 32 && trimmedData.length <= 44) {
      // Valid Solana address
      Navigator.pop(context, trimmedData);
    } else {
      // Invalid address or URI
      setState(() {
        _hasScanned = false;
      });

      NotificationService.show('Invalid QR Code', type: NotificationType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Custom Overlay Painter
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // QR Scanner
          MobileScanner(
            controller: controller,
            onDetect: _handleScannedBarcode,
            // errorBuilder: (context, error, child) {
            //   return Center(
            //     child: Text(
            //       'Camera error: $error',
            //       style: const TextStyle(color: Colors.white),
            //     ),
            //   );
            // },
          ),

          // Overlay (Darkened background with transparent cutout)
          CustomPaint(
            size: Size.infinite,
            painter: _ScannerOverlayPainter(
              borderColor: AppTheme.neonPurple,
              borderRadius: 20,
              borderLength: 40,
              borderWidth: 8,
              cutOutSize: MediaQuery.of(context).size.width * 0.7,
            ),
          ),

          // Top bar
          SafeArea(
            child: Container(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                  const Spacer(),
                  // Flash Toggle
                  ValueListenableBuilder(
                    valueListenable: controller,
                    builder: (context, state, child) {
                      final isFlashOn = state.torchState == TorchState.on;
                      return IconButton(
                        onPressed: () => controller.toggleTorch(),
                        icon: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            isFlashOn ? Icons.flash_on : Icons.flash_off,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      );
                    },
                  ),
                  // Camera Switch
                  IconButton(
                    onPressed: () => controller.switchCamera(),
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.cameraswitch_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom instruction
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.8),
                    Colors.transparent,
                  ],
                ),
              ),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.spaceCard,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppTheme.neonPurple.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.qr_code_scanner_rounded,
                            color: AppTheme.neonPurple,
                            size: 40,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Scan QR Code',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Position the QR code within the frame',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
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

// Custom Painter to replicate QrScannerOverlayShape
class _ScannerOverlayPainter extends CustomPainter {
  final Color borderColor;
  final double borderRadius;
  final double borderLength;
  final double borderWidth;
  final double cutOutSize;

  _ScannerOverlayPainter({
    required this.borderColor,
    required this.borderRadius,
    required this.borderLength,
    required this.borderWidth,
    required this.cutOutSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final rect = Rect.fromLTWH(
      (width - cutOutSize) / 2,
      (height - cutOutSize) / 2,
      cutOutSize,
      cutOutSize,
    );

    // Draw Dark Background with Cutout
    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, width, height))
      ..addRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(borderRadius)),
      )
      ..fillType = PathFillType.evenOdd;

    canvas.drawPath(
      backgroundPath,
      Paint()..color = Colors.black.withValues(alpha: 0.5),
    );

    // Draw Corners
    final paint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..strokeCap = StrokeCap.round;

    final path = Path();

    // Top Left
    path.moveTo(rect.left, rect.top + borderLength);
    path.lineTo(rect.left, rect.top + borderRadius);
    path.quadraticBezierTo(
        rect.left, rect.top, rect.left + borderRadius, rect.top);
    path.lineTo(rect.left + borderLength, rect.top);

    // Top Right
    path.moveTo(rect.right - borderLength, rect.top);
    path.lineTo(rect.right - borderRadius, rect.top);
    path.quadraticBezierTo(
        rect.right, rect.top, rect.right, rect.top + borderRadius);
    path.lineTo(rect.right, rect.top + borderLength);

    // Bottom Right
    path.moveTo(rect.right, rect.bottom - borderLength);
    path.lineTo(rect.right, rect.bottom - borderRadius);
    path.quadraticBezierTo(
        rect.right, rect.bottom, rect.right - borderRadius, rect.bottom);
    path.lineTo(rect.right - borderLength, rect.bottom);

    // Bottom Left
    path.moveTo(rect.left + borderLength, rect.bottom);
    path.lineTo(rect.left + borderRadius, rect.bottom);
    path.quadraticBezierTo(
        rect.left, rect.bottom, rect.left, rect.bottom - borderRadius);
    path.lineTo(rect.left, rect.bottom - borderLength);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
