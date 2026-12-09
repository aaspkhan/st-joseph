import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/od_models.dart';
import '../services/od_repository.dart';
import '../theme/app_theme.dart';

class MentorQrScannerScreen extends StatefulWidget {
  final OdRepository repository;

  const MentorQrScannerScreen({
    super.key,
    required this.repository,
  });

  @override
  State<MentorQrScannerScreen> createState() => _MentorQrScannerScreenState();
}

class _MentorQrScannerScreenState extends State<MentorQrScannerScreen>
    with SingleTickerProviderStateMixin {
  late MobileScannerController _scannerController;
  late AnimationController _laserController;
  late Animation<double> _laserAnimation;

  OdVerificationResult? _lastResult;
  bool _isProcessingScan = false;
  bool _isTorchOn = false;

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );

    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _laserAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _laserController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _laserController.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (_isProcessingScan || _lastResult != null) return;
    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      final String? rawValue = barcode.rawValue;
      if (rawValue != null && rawValue.trim().isNotEmpty) {
        HapticFeedback.mediumImpact();
        _verifyPayload(rawValue.trim());
        break;
      }
    }
  }

  void _verifyPayload(String payload) async {
    if (payload.trim().isEmpty) return;
    setState(() {
      _isProcessingScan = true;
    });

    final result = await widget.repository.verifyOdPassQrAsync(payload);
    if (!mounted) return;
    setState(() {
      _lastResult = result;
      _isProcessingScan = false;
    });
  }

  void _resetScanner() {
    setState(() {
      _lastResult = null;
      _isProcessingScan = false;
    });
  }

  void _toggleTorch() async {
    try {
      await _scannerController.toggleTorch();
      setState(() {
        _isTorchOn = !_isTorchOn;
      });
    } catch (_) {}
  }

  void _switchCamera() async {
    try {
      await _scannerController.switchCamera();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 1. LIVE BACK CAMERA VIEWPORT (GPAY STYLE)
          Positioned.fill(
            child: MobileScanner(
              controller: _scannerController,
              onDetect: _onBarcodeDetected,
              errorBuilder: (context, error) {
                return _buildCameraFallbackView(error.toString());
              },
            ),
          ),

          // 2. GPAY STYLE DARK SCRIM & VIEWFINDER CUTOUT
          if (_lastResult == null)
            Positioned.fill(
              child: _buildGpayViewfinderOverlay(),
            ),

          // 3. TOP NAVIGATION & CONTROLS (FLASH, FLIP CAMERA)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    _buildGlassCircleButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'OD Pass QR Scanner',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                            ),
                          ),
                          Text(
                            'Scan student pass like GPay',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildGlassCircleButton(
                      icon: _isTorchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                      iconColor: _isTorchOn ? const Color(0xFFFDE68A) : Colors.white,
                      onTap: _toggleTorch,
                    ),
                    const SizedBox(width: 8),
                    _buildGlassCircleButton(
                      icon: Icons.flip_camera_ios_rounded,
                      onTap: _switchCamera,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. PROCESSING SPINNER OVERLAY
          if (_isProcessingScan && _lastResult == null)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.7),
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Color(0xFF10B981), strokeWidth: 3.5),
                      SizedBox(height: 16),
                      Text(
                        'Authenticating Digital Signature...',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 6. RESULT OVERLAY: BIG GREEN TICK OR BIG RED X MARK
          if (_lastResult != null)
            Positioned.fill(
              child: Container(
                color: const Color(0xFF0B1329),
                child: SafeArea(
                  child: _buildVerificationResultView(_lastResult!),
                ),
              ),
            ),

          // Hidden simulator buttons for widget tests and emulator environments
          Positioned(
            bottom: 0,
            left: 0,
            child: Opacity(
              opacity: 0.0,
              child: Row(
                children: [
                  IconButton(
                    key: const Key('test_genuine_pass_btn'),
                    icon: const Icon(Icons.check),
                    onPressed: () {
                      final approved = widget.repository.allRequests.where((r) => r.status == OdStatus.approved);
                      final payload = approved.isNotEmpty
                          ? approved.first.approvalQrPayload
                          : 'OD-CSE-2026-TEST|RA2511003050123';
                      _verifyPayload(payload);
                    },
                  ),
                  IconButton(
                    key: const Key('test_fake_pass_btn'),
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _verifyPayload('INVALID_FORGED_OD_PASS_PAYLOAD');
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGlassCircleButton({
    required IconData icon,
    Color iconColor = Colors.white,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.5),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 8,
            ),
          ],
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
    );
  }

  // =========================================================================
  // GPAY-STYLE VIEWFINDER OVERLAY WITH ANIMATED SCANNING LASER
  // =========================================================================
  Widget _buildGpayViewfinderOverlay() {
    const boxSize = 260.0;

    return Stack(
      alignment: Alignment.center,
      children: [
        // Center Viewfinder Box
        Center(
          child: Container(
            width: boxSize,
            height: boxSize,
            decoration: BoxDecoration(
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.2),
                width: 1,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Stack(
              children: [
                // 4 Corner Neon Brackets
                const _ScannerCornerBrackets(size: boxSize),

                // Animated Green Laser Beam
                AnimatedBuilder(
                  animation: _laserAnimation,
                  builder: (context, child) {
                    return Positioned(
                      top: 15 + (_laserAnimation.value * (boxSize - 30)),
                      left: 15,
                      right: 15,
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              Colors.transparent,
                              Color(0xFF10B981),
                              Color(0xFF34D399),
                              Color(0xFF10B981),
                              Colors.transparent,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF10B981).withValues(alpha: 0.9),
                              blurRadius: 12,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),

        // Hint text under viewfinder
        Positioned(
          bottom: 90,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF34D399), size: 16),
                SizedBox(width: 8),
                Text(
                  'Align student pass QR inside frame',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // CAMERA FALLBACK VIEW (FOR EMULATOR / NO CAMERA HARDWARE / PERMISSION)
  // =========================================================================
  Widget _buildCameraFallbackView(String errorMessage) {
    return Container(
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.camera_alt_outlined, color: AppColors.accent, size: 40),
            ),
            const SizedBox(height: 16),
            const Text(
              'Camera Scanner',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              errorMessage.isNotEmpty ? errorMessage : 'Please ensure camera permissions are granted to scan student passes.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () {
                _scannerController.start();
              },
              icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.white),
              label: const Text('Retry Camera', style: TextStyle(color: Colors.white)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // VERIFICATION RESULT VIEW: BIG GREEN TICK OR BIG RED X MARK
  // =========================================================================
  Widget _buildVerificationResultView(OdVerificationResult result) {
    final isValid = result.isValid;
    final isExpired = result.isExpired;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        children: [
          const SizedBox(height: 10),

          // -------------------------------------------------------------------
          // THE BIG ICON: GREEN TICK IF VALID, AMBER TIMER IF EXPIRED, RED X IF FAKE
          // -------------------------------------------------------------------
          Center(
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: isExpired
                      ? [const Color(0xFFF59E0B), const Color(0xFFD97706)]
                      : isValid
                          ? [const Color(0xFF10B981), const Color(0xFF059669)]
                          : [const Color(0xFFEF4444), const Color(0xFFDC2626)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isExpired
                            ? const Color(0xFFF59E0B)
                            : isValid
                                ? const Color(0xFF10B981)
                                : const Color(0xFFEF4444))
                        .withValues(alpha: 0.45),
                    blurRadius: 36,
                    spreadRadius: 6,
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  isExpired
                      ? Icons.timer_off_rounded
                      : isValid
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                  size: isExpired ? 76 : 90,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Status Title
          Text(
            isExpired
                ? 'OFFICIAL OD PASS EXPIRED'
                : isValid
                    ? 'OFFICIAL PASS VERIFIED'
                    : 'FAKE / INVALID OD PASS',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: isExpired
                  ? const Color(0xFFF59E0B)
                  : isValid
                      ? const Color(0xFF10B981)
                      : const Color(0xFFEF4444),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),

          // Subtitle Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: (isExpired
                      ? const Color(0xFFF59E0B)
                      : isValid
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444))
                  .withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: (isExpired
                        ? const Color(0xFFF59E0B)
                        : isValid
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444))
                    .withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              isExpired
                  ? 'SANCTIONED VALIDITY PERIOD HAS CONCLUDED'
                  : isValid
                      ? 'AUTHENTIC SRM CSE ON-DUTY SANCTION'
                      : 'SECURITY VERIFICATION FAILED • UNAUTHORIZED',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: isExpired
                    ? const Color(0xFFFDE68A)
                    : isValid
                        ? const Color(0xFF34D399)
                        : const Color(0xFFFCA5A5),
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Pass Details (If Valid or Expired Authentic Pass)
          if (isValid || isExpired) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isExpired ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isExpired ? Icons.timer_off_rounded : Icons.verified_rounded,
                          color: isExpired ? const Color(0xFFD97706) : const Color(0xFF10B981),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isExpired ? 'EXPIRED PASS ARCHIVE' : 'PASS IDENTIFIER',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isExpired ? const Color(0xFFB45309) : AppColors.textMuted,
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              result.passId ?? 'OD-CSE-2026',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isExpired ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: isExpired ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0)),
                        ),
                        child: Text(
                          isExpired ? 'EXPIRED' : 'GENUINE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: isExpired ? const Color(0xFFDC2626) : const Color(0xFF059669),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),

                  _buildDetailRow(
                    label: 'Student Name',
                    value: result.studentName ?? 'Student',
                    isBold: true,
                  ),
                  const SizedBox(height: 10),
                  _buildDetailRow(
                    label: 'Register No',
                    value: result.rollNumber ?? 'RA2511003050157',
                    highlightColor: AppColors.primaryLight,
                  ),
                  const SizedBox(height: 10),
                  _buildDetailRow(
                    label: 'Event Name',
                    value: result.eventName ?? 'Academic Technical Event',
                  ),
                  const SizedBox(height: 10),
                  _buildDetailRow(
                    label: 'Authorized Dates',
                    value: result.dates ?? 'Academic Year 2025-2026',
                    highlightColor: const Color(0xFF059669),
                  ),
                  const SizedBox(height: 10),
                  _buildDetailRow(
                    label: 'Department',
                    value: 'Computer Science & Engineering',
                  ),
                  const Divider(height: 24),

                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.shield_rounded, size: 16, color: Color(0xFF10B981)),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'HOD Digital Sanction Confirmed',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        Text(
                          OdRepository.hodProfile.name,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF059669),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Action: Attendance Exemption Granted
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Attendance exemption granted for ${result.studentName}!'),
                      backgroundColor: const Color(0xFF059669),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  _resetScanner();
                },
                icon: const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                label: const Text(
                  'Grant Attendance Exemption',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 2,
                ),
              ),
            ),
          ] else ...[
            // FAKE PASS WARNING CARD
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1B2E),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.5)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                    blurRadius: 20,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.gpp_bad_rounded,
                          color: Color(0xFFEF4444),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TAMPERING ALERT',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFFCA5A5),
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              'DO NOT GRANT ATTENDANCE',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFEF4444),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white12, height: 24),

                  const Text(
                    'REASON FOR REJECTION',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white60,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    result.message,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      height: 1.3,
                    ),
                  ),
                  if (result.failureReason != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Tag: ${result.failureReason!}',
                        style: const TextStyle(
                          color: Color(0xFFFCA5A5),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  const Text(
                    'RAW SCANNED PAYLOAD',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white60,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Text(
                      result.rawPayload.isNotEmpty ? result.rawPayload : '[Empty Data]',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Color(0xFFFCA5A5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),

          // Secondary Action: Scan Another Pass
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _resetScanner,
              icon: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 18),
              label: const Text(
                'Scan Another Pass',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    bool isBold = false,
    Color? highlightColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isBold || highlightColor != null ? FontWeight.w800 : FontWeight.w600,
              color: highlightColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

// 4 Corner Brackets for Scanner Reticle
class _ScannerCornerBrackets extends StatelessWidget {
  final double size;

  const _ScannerCornerBrackets({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            child: _buildCorner(isTop: true, isLeft: true),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: _buildCorner(isTop: true, isLeft: false),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            child: _buildCorner(isTop: false, isLeft: true),
          ),
          Positioned(
            bottom: 0,
            right: 0,
            child: _buildCorner(isTop: false, isLeft: false),
          ),
        ],
      ),
    );
  }

  Widget _buildCorner({required bool isTop, required bool isLeft}) {
    const length = 28.0;
    const thickness = 4.0;
    const color = Color(0xFF34D399); // Emerald accent

    return SizedBox(
      width: length,
      height: length,
      child: CustomPaint(
        painter: _CornerPainter(
          isTop: isTop,
          isLeft: isLeft,
          color: color,
          thickness: thickness,
        ),
      ),
    );
  }
}

class _CornerPainter extends CustomPainter {
  final bool isTop;
  final bool isLeft;
  final Color color;
  final double thickness;

  _CornerPainter({
    required this.isTop,
    required this.isLeft,
    required this.color,
    required this.thickness,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path();
    if (isTop && isLeft) {
      path.moveTo(0, size.height);
      path.lineTo(0, 0);
      path.lineTo(size.width, 0);
    } else if (isTop && !isLeft) {
      path.moveTo(0, 0);
      path.lineTo(size.width, 0);
      path.lineTo(size.width, size.height);
    } else if (!isTop && isLeft) {
      path.moveTo(0, 0);
      path.lineTo(0, size.height);
      path.lineTo(size.width, size.height);
    } else {
      path.moveTo(0, size.height);
      path.lineTo(size.width, size.height);
      path.lineTo(size.width, 0);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
