import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../models/od_models.dart';
import '../services/od_repository.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../utils/image_compressor.dart';

class CertificateUploadDialog extends StatefulWidget {
  final OdRequest request;
  final OdRepository repository;

  const CertificateUploadDialog({
    super.key,
    required this.request,
    required this.repository,
  });

  static Future<bool?> show(
    BuildContext context, {
    required OdRequest request,
    required OdRepository repository,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => CertificateUploadDialog(
        request: request,
        repository: repository,
      ),
    );
  }

  @override
  State<CertificateUploadDialog> createState() => _CertificateUploadDialogState();
}

class _CertificateUploadDialogState extends State<CertificateUploadDialog> {
  late String _selectedProofType;
  final TextEditingController _achievementController = TextEditingController();

  String? _pickedFileName;
  Uint8List? _pickedFileBytes;
  int _pickedFileSize = 0;
  bool _isImage = false;

  bool _isUploading = false;
  String _statusMessage = 'Submitting certificate...';
  String? _errorMessage;

  List<String> get _proofTypesForCategory {
    switch (widget.request.category) {
      case OdCategory.hackathon:
        return const [
          'Participation Certificate',
          'Winner / Prize Certificate',
          'Merit / Finalist Certificate',
        ];
      case OdCategory.sports:
        return const [
          'Participation Certificate',
          'Winner / 1st Place (Gold Medal)',
          'Runner-up / 2nd Place (Silver Medal)',
          '3rd Place / Bronze Medal',
          'Merit / Selection Certificate',
        ];
      case OdCategory.symposium:
        return const [
          'Participation Certificate',
          'Winner / 1st Prize Certificate',
          'Runner-up / 2nd Prize Certificate',
          'Merit / Special Mention',
        ];
      case OdCategory.paperPresentation:
        return const [
          'Paper Presentation Certificate',
          'Best Paper Award Certificate',
          'Conference Participation Certificate',
          'Published Author Certificate',
        ];
      case OdCategory.workshop:
        return const [
          'Workshop Participation Certificate',
          'Course Completion Certificate',
          'Bootcamp Merit Certificate',
        ];
      case OdCategory.internship:
        return const [
          'Internship Completion Certificate',
          'Offer / Experience Letter',
          'Industrial Visit Attendance Certificate',
        ];
      case OdCategory.cultural:
        return const [
          'Participation Certificate',
          'Winner / 1st Prize Certificate',
          'Runner-up Prize Certificate',
          'Special Performance Recognition',
        ];
      case OdCategory.specialAssignment:
        return const [
          'Duty Completion Letter / Certificate',
          'Faculty Coordinator Sign-off',
          'Official College Duty Certificate',
        ];
      case OdCategory.generalLeave:
        return const [
          'Leave Completion / Parent Letter',
          'Medical Certificate / Fitness Note',
          'Travel / Personal Acknowledgment',
          'Other',
        ];
      case OdCategory.other:
        return const [
          'Participation Certificate',
          'Winner / Prize Certificate',
          'Completion / Recognition Certificate',
          'Official Event Letter',
        ];
    }
  }

  String get _achievementHint {
    switch (widget.request.category) {
      case OdCategory.hackathon:
        return 'e.g., 1st Prize Winner, Top 10 Finalist, Participant';
      case OdCategory.sports:
        return 'e.g., Gold Medalist in 100m, Runner-up, Team Captain';
      case OdCategory.paperPresentation:
        return 'e.g., Best Paper Award, IEEE Conference Presenter';
      case OdCategory.workshop:
        return 'e.g., Completed Full-Stack Track, Participant';
      case OdCategory.symposium:
        return 'e.g., 1st Place in Web Dev, 2nd in Tech Quiz';
      case OdCategory.internship:
        return 'e.g., Summer Intern at Amazon, 4-Week Trainee';
      case OdCategory.cultural:
        return 'e.g., Solo Singing Winner, Group Dance 2nd Place';
      case OdCategory.specialAssignment:
        return 'e.g., Lead Volunteer for Milan, Convocation Coordinator';
      case OdCategory.generalLeave:
        return 'e.g., Leave completed as requested, Medical fitness attached';
      case OdCategory.other:
        return 'e.g., Winner, Participant, Special Mention';
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedProofType = _proofTypesForCategory.first;
  }

  @override
  void dispose() {
    _achievementController.dispose();
    super.dispose();
  }

  Future<void> _pickFromGallery() async {
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );

      if (image != null) {
        final bytes = await image.readAsBytes();
        final size = await image.length();
        final rawName = image.name;
        final fileName = rawName.isNotEmpty && rawName.contains('.')
            ? rawName
            : 'cert_${DateTime.now().millisecondsSinceEpoch}.jpg';

        setState(() {
          _pickedFileName = fileName;
          _pickedFileBytes = bytes;
          _pickedFileSize = size;
          _isImage = true;
          _errorMessage = null;
        });
      }
    } catch (e) {
      setState(() => _errorMessage = 'Could not access gallery: $e');
    }
  }

  Future<void> _pickFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
      );

      if (files.isNotEmpty) {
        final file = files.first;
        final rawName = file.name;
        final rawBytes = await file.xFile.readAsBytes();
        final isImg = ImageCompressor.isImageFile(rawName);

        Uint8List finalBytes = rawBytes;
        String finalName = rawName;

        if (isImg) {
          finalBytes = await ImageCompressor.compressImageBytes(
            rawBytes,
            maxWidth: 1080,
            quality: 75,
          );
          finalName = ImageCompressor.ensureJpegExtension(rawName);
        }

        setState(() {
          _pickedFileName = finalName;
          _pickedFileBytes = finalBytes;
          _pickedFileSize = finalBytes.lengthInBytes;
          _isImage = isImg;
          _errorMessage = null;
        });
      }
    } catch (e) {
      setState(() => _errorMessage = 'Could not pick file: $e');
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return 'Document selected';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _submitCertificate() async {
    if (_pickedFileBytes == null || _pickedFileName == null) {
      setState(() {
        _errorMessage = 'Please select a participant or winner certificate document (PDF or image).';
      });
      return;
    }

    setState(() {
      _isUploading = true;
      _statusMessage = 'Uploading certificate to secure storage...';
      _errorMessage = null;
    });

    try {
      String finalProofUrl = _pickedFileName!;

      // 1. Upload to Supabase Storage bucket 'od-proofs'
      if (SupabaseService.client != null) {
        try {
          final uploaded = await SupabaseService.uploadProofDocument(
            fileName: _pickedFileName!,
            bytes: _pickedFileBytes!,
            rollNumber: widget.request.rollNumber.isNotEmpty
                ? widget.request.rollNumber
                : 'STUDENT',
          );
          if (uploaded != null && uploaded.isNotEmpty) {
            finalProofUrl = uploaded;
          }
        } catch (e) {
          debugPrint('Storage upload note: $e');
        }
      }

      setState(() => _statusMessage = 'Recording certificate submission...');

      // 2. Submit to repository
      await widget.repository.submitCompletionProof(
        odId: widget.request.id,
        proofUrl: finalProofUrl,
        proofType: _selectedProofType,
        achievement: _achievementController.text.trim().isNotEmpty
            ? _achievementController.text.trim()
            : null,
      );

      if (!mounted) return;

      setState(() => _isUploading = false);
      Navigator.of(context).pop(true);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: const [
              Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Certificate submitted successfully! Forwarded to your mentor for verification.',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _errorMessage = 'Failed to submit certificate: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isOverdue = widget.request.isCertificateOverdue;
    final remainingTime = widget.request.certificateRemainingTimeDisplay;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header Row
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.workspace_premium_rounded,
                    color: Color(0xFF6366F1),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Post-Event Proof / Certificate',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Mandatory verification by Faculty Mentor',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 24-Hour Rule Banner
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isOverdue ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isOverdue ? const Color(0xFFFCA5A5) : const Color(0xFFFDE68A),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    isOverdue ? Icons.lock_clock_rounded : Icons.timer_outlined,
                    color: isOverdue ? const Color(0xFFDC2626) : const Color(0xFFD97706),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isOverdue
                              ? 'OD APPLICATION BLOCKED ($remainingTime)'
                              : '24-HOUR SUBMISSION WINDOW ($remainingTime)',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: isOverdue ? const Color(0xFFDC2626) : const Color(0xFFB45309),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isOverdue
                              ? 'You have exceeded the 24-hour post-event deadline. Submit your participant or winner certificate immediately to unblock future OD applications.'
                              : 'University policy requires submission of your participant or winner certificate within 24 hours of OD completion. Submit now to keep your OD privileges active.',
                          style: TextStyle(
                            fontSize: 11,
                            color: isOverdue ? const Color(0xFF991B1B) : const Color(0xFF92400E),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Event Summary Card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          widget.request.category.shortLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryLight,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Pass ID: ${widget.request.id}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.request.eventName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 13, color: AppColors.textMuted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          widget.request.collegeOrVenue,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.calendar_today_rounded, size: 12, color: AppColors.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        DateFormat('dd MMM yyyy').format(widget.request.endDate),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Certificate Type Selector
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Select Certificate Type',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${widget.request.effectiveCategoryDisplay} Proof',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _proofTypesForCategory.map((type) {
                final isSelected = _selectedProofType == type;
                return ChoiceChip(
                  label: Text(type),
                  selected: isSelected,
                  onSelected: (val) {
                    if (val) setState(() => _selectedProofType = type);
                  },
                  selectedColor: AppColors.primaryLight,
                  backgroundColor: AppColors.scaffoldBg,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? Colors.white : AppColors.textPrimary,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: isSelected ? AppColors.primaryLight : AppColors.cardBorder,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // Achievement / Prize Note (Optional)
            const Text(
              'Achievement / Recognition / Position (Optional)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _achievementController,
              decoration: InputDecoration(
                hintText: _achievementHint,
                hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                filled: true,
                fillColor: AppColors.scaffoldBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.primaryLight, width: 1.5),
                ),
              ),
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 18),

            // Document Upload Section
            const Text(
              'Attach Certificate Document / Image',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),

            if (_pickedFileName != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.successBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        _isImage ? Icons.image_rounded : Icons.picture_as_pdf_rounded,
                        color: AppColors.success,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _pickedFileName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatFileSize(_pickedFileSize),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.cancel_rounded, color: AppColors.error, size: 20),
                      onPressed: () {
                        setState(() {
                          _pickedFileName = null;
                          _pickedFileBytes = null;
                          _pickedFileSize = 0;
                        });
                      },
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickFromGallery,
                      icon: const Icon(Icons.photo_library_rounded, size: 18),
                      label: const Text('Gallery Photo'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryLight,
                        side: const BorderSide(color: AppColors.primaryLight),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickFile,
                      icon: const Icon(Icons.upload_file_rounded, size: 18),
                      label: const Text('Pick PDF / File'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF6366F1),
                        side: const BorderSide(color: Color(0xFF6366F1)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),

            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFCA5A5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 22),

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isUploading ? null : _submitCertificate,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryLight,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _isUploading
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            _statusMessage,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.send_rounded, size: 18),
                          SizedBox(width: 8),
                          Text(
                            'Submit to Mentor for Verification',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
