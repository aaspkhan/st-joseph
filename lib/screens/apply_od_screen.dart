import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../models/od_models.dart';
import '../models/srm_directory.dart';
import '../services/od_repository.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../utils/image_compressor.dart';

class AttachedProof {
  final String fileName;
  final Uint8List? bytes;
  final int sizeBytes;

  AttachedProof({
    required this.fileName,
    this.bytes,
    this.sizeBytes = 0,
  });

  bool get isImage {
    final lower = fileName.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  bool get isPdf => fileName.toLowerCase().endsWith('.pdf');
}

class ApplyOdScreen extends StatefulWidget {
  final OdRepository repository;

  const ApplyOdScreen({
    super.key,
    required this.repository,
  });

  @override
  State<ApplyOdScreen> createState() => _ApplyOdScreenState();
}

class _ApplyOdScreenState extends State<ApplyOdScreen> {
  final _formKey = GlobalKey<FormState>();

  OdCategory _selectedCategory = OdCategory.hackathon;
  String? _selectedScope; // 'Internal' or 'External'
  String _residenceType = 'Day Scholar'; // 'Day Scholar' or 'Hosteller'
  final _eventNameController = TextEditingController();
  final _venueController = TextEditingController();
  final _reasonController = TextEditingController();
  final _otherCategoryController = TextEditingController();
  final _parentNameController = TextEditingController();
  final _parentPhoneController = TextEditingController();

  DateTime _startDate = DateTime.now().add(const Duration(days: 3));
  DateTime _endDate = DateTime.now().add(const Duration(days: 3));
  OdSession _selectedSession = OdSession.fullDay;

  final List<AttachedProof> _attachedProofs = [];
  String? _proofValidationError;
  String _uploadStatusMessage = 'Submitting OD application...';
  bool _isSubmitting = false;
  MentorInfo? _selectedMentor;

  @override
  void initState() {
    super.initState();
    _initAssignedMentor();
    widget.repository.addListener(_onRepoChanged);
  }

  void _onRepoChanged() {
    if (mounted) {
      setState(() {
        _initAssignedMentor();
      });
    }
  }

  void _initAssignedMentor() {
    final user = widget.repository.currentUser;
    final int userYear = user.year > 0 ? user.year : 2;
    final String userSec = user.section.isNotEmpty ? user.section.trim().toUpperCase() : 'A';
    final int userBatch = user.batchNumber > 0 ? user.batchNumber : 1;

    MentorInfo? found;

    // 1. Direct match by mentorId if stored in profile setup
    if (user.mentorId.isNotEmpty) {
      try {
        found = SrmDirectory.allMentors.firstWhere((m) => m.id == user.mentorId);
      } catch (_) {}
    }

    // 2. Direct match by mentorEmail
    if (found == null && user.mentorEmail.isNotEmpty) {
      try {
        found = SrmDirectory.allMentors.firstWhere(
          (m) => m.email.trim().toLowerCase() == user.mentorEmail.trim().toLowerCase(),
        );
      } catch (_) {}
    }

    // 3. Direct match by mentorName with year match
    if (found == null && user.mentorName.isNotEmpty) {
      try {
        found = SrmDirectory.allMentors.firstWhere(
          (m) => m.name.trim().toLowerCase() == user.mentorName.trim().toLowerCase() && m.year == userYear,
        );
      } catch (_) {
        try {
          found = SrmDirectory.allMentors.firstWhere(
            (m) => m.name.trim().toLowerCase() == user.mentorName.trim().toLowerCase(),
          );
        } catch (_) {}
      }
    }

    // 4. Default mentor for the student's exact academic year, section, batch, department
    found ??= SrmDirectory.getMentorFor(
      year: userYear,
      section: userSec,
      batchNumber: userBatch,
      department: user.department,
    );

    // 5. If profile had specific assigned mentor name or email from setup, preserve them
    if (user.mentorName.isNotEmpty && (found.name != user.mentorName || (user.mentorEmail.isNotEmpty && found.email != user.mentorEmail))) {
      found = MentorInfo(
        id: user.mentorId.isNotEmpty ? user.mentorId : found.id,
        name: user.mentorName,
        email: user.mentorEmail.isNotEmpty ? user.mentorEmail : found.email,
        year: userYear,
        section: userSec,
        batchNumber: userBatch,
        rollRange: found.rollRange,
        cabin: found.cabin,
        department: user.department.isNotEmpty ? user.department : found.department,
      );
    }

    _selectedMentor = found;
  }

  @override
  void dispose() {
    widget.repository.removeListener(_onRepoChanged);
    _eventNameController.dispose();
    _venueController.dispose();
    _reasonController.dispose();
    _otherCategoryController.dispose();
    _parentNameController.dispose();
    _parentPhoneController.dispose();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 7)),
      lastDate: now.add(const Duration(days: 90)),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primaryLight,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return 'Document attached';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  void _addProof(String fileName, Uint8List? bytes, int size) {
    if (_attachedProofs.length >= 5) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Maximum 5 supporting proofs allowed.'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    setState(() {
      _attachedProofs.add(AttachedProof(
        fileName: fileName,
        bytes: bytes,
        sizeBytes: size,
      ));
      _proofValidationError = null;
    });
  }

  /// Directly opens the device's photo gallery / Google Photos
  Future<void> _pickFromGallery() async {
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 75,
      );

      if (image != null) {
        final rawBytes = await image.readAsBytes();
        final compressedBytes = await ImageCompressor.compressImageBytes(
          rawBytes,
          maxWidth: 1080,
          quality: 75,
        );
        final rawName = image.name;
        final baseName = rawName.isNotEmpty && rawName.contains('.')
            ? rawName
            : 'proof_gallery_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final fileName = ImageCompressor.ensureJpegExtension(baseName);

        _addProof(fileName, compressedBytes, compressedBytes.lengthInBytes);
      }
    } catch (e) {
      debugPrint('Error picking from gallery: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open Gallery: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  /// Directly opens device camera to capture certificate or document
  Future<void> _pickFromCamera() async {
    try {
      final picker = ImagePicker();
      final XFile? photo = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 75,
      );

      if (photo != null) {
        final rawBytes = await photo.readAsBytes();
        final compressedBytes = await ImageCompressor.compressImageBytes(
          rawBytes,
          maxWidth: 1080,
          quality: 75,
        );
        final rawName = photo.name;
        final baseName = rawName.isNotEmpty && rawName.contains('.')
            ? rawName
            : 'proof_camera_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final fileName = ImageCompressor.ensureJpegExtension(baseName);

        _addProof(fileName, compressedBytes, compressedBytes.lengthInBytes);
      }
    } catch (e) {
      debugPrint('Error taking photo: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open Camera: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  /// Opens file manager / Google Drive for PDF or document files
  Future<void> _pickDocumentFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
      );

      if (files.isNotEmpty) {
        final file = files.first;
        final rawBytes = await file.xFile.readAsBytes();
        
        Uint8List finalBytes = rawBytes;
        String finalName = file.name;
        
        // If the selected document is an image, compress it aggressively
        if (ImageCompressor.isImageFile(finalName)) {
          finalBytes = await ImageCompressor.compressImageBytes(
            rawBytes,
            maxWidth: 1080,
            quality: 75,
          );
          finalName = ImageCompressor.ensureJpegExtension(finalName);
        }

        _addProof(finalName, finalBytes, finalBytes.lengthInBytes);
      }
    } catch (e) {
      debugPrint('Error picking document: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not select document: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  /// Main picker entry point: shows bottom sheet with Gallery, Camera & Files options
  void _showProofSourcePicker() {
    if (_attachedProofs.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 5 supporting proofs already attached.'),
          backgroundColor: AppColors.primaryLight,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4.5,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Text(
                'Upload Supporting Proof (${_attachedProofs.length + 1} of 5)',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Attach 1 to 5 supporting proofs (e.g. Invitation letter, Brochure, Acceptance letter):',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              _buildSourceOptionTile(
                icon: Icons.photo_library_rounded,
                iconColor: const Color(0xFF6366F1),
                bgColor: const Color(0xFFEEF2FF),
                title: 'Photo Gallery',
                subtitle: 'Choose photo or screenshot from your device gallery',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickFromGallery();
                },
              ),
              const SizedBox(height: 10),
              _buildSourceOptionTile(
                icon: Icons.camera_alt_rounded,
                iconColor: const Color(0xFF0D9488),
                bgColor: const Color(0xFFCCFBF1),
                title: 'Take Photo (Camera)',
                subtitle: 'Snap a picture of physical certificate, letter, or brochure',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickFromCamera();
                },
              ),
              const SizedBox(height: 10),
              _buildSourceOptionTile(
                icon: Icons.folder_shared_rounded,
                iconColor: const Color(0xFFEA580C),
                bgColor: const Color(0xFFFFEDD5),
                title: 'Documents / Files & Drive',
                subtitle: 'Select PDF or document file from Storage or Google Drive',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickDocumentFile();
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSourceOptionTile({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }


  Future<void> _submitForm() async {
    final formValid = _formKey.currentState!.validate();

    if (_selectedCategory != OdCategory.generalLeave && _selectedScope == null) {
      _promptScopeSelection(_selectedCategory);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select whether this ${_selectedCategory.shortLabel} is an Internal or External event.'),
          backgroundColor: AppColors.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_selectedCategory != OdCategory.generalLeave && _attachedProofs.isEmpty) {
      setState(() {
        _proofValidationError = 'Supporting document / proof is mandatory for OD verification.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.error_outline_rounded, color: Colors.white),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Supporting proof is mandatory. Please attach 1 to 5 proofs (PDF or Image) before submitting.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!formValid) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _uploadStatusMessage = _selectedCategory == OdCategory.generalLeave ? 'Submitting leave application...' : 'Uploading supporting proofs...';
    });

    final rollNo = widget.repository.currentUser.rollNumber.isNotEmpty
        ? widget.repository.currentUser.rollNumber
        : 'REG_${DateTime.now().millisecondsSinceEpoch}';

    final List<String> uploadedProofUrls = [];

    try {
      // 1. Upload each binary directly to Supabase Storage bucket 'od-proofs' if file bytes exist
      for (int i = 0; i < _attachedProofs.length; i++) {
        final proof = _attachedProofs[i];
        if (mounted) {
          setState(() {
            _uploadStatusMessage = 'Uploading proof ${i + 1} of ${_attachedProofs.length}...';
          });
        }
        String itemUrlOrName = proof.fileName;
        if (proof.bytes != null) {
          try {
            final uploadedUrl = await SupabaseService.uploadProofDocument(
              fileName: proof.fileName,
              bytes: proof.bytes!,
              rollNumber: rollNo,
            );

            if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
              itemUrlOrName = uploadedUrl;
              debugPrint('Stored proof ${i + 1} in Supabase Storage: $uploadedUrl');
            }
          } catch (e) {
            debugPrint('Supabase Storage upload warning for ${proof.fileName}: $e');
          }
        }
        uploadedProofUrls.add(itemUrlOrName);
      }

      if (mounted) {
        setState(() {
          _uploadStatusMessage = 'Registering OD application...';
        });
      }

      String? customCatToPass;
      String eventName;
      String collegeOrVenue;
      String finalProofString;

      if (_selectedCategory == OdCategory.generalLeave) {
        customCatToPass = 'General Leave ($_residenceType)';
        eventName = 'General Leave - $_residenceType';
        collegeOrVenue = _residenceType == 'Hosteller' ? 'Hosteller Leave' : 'Day Scholar Leave';
        finalProofString = uploadedProofUrls.isNotEmpty
            ? uploadedProofUrls.join('||')
            : 'Not Applicable (General Leave)';
      } else if (_selectedCategory == OdCategory.hackathon) {
        customCatToPass = '$_selectedScope Hackathon';
        eventName = _eventNameController.text.trim();
        collegeOrVenue = _venueController.text.trim();
        finalProofString = uploadedProofUrls.join('||');
      } else if (_selectedCategory == OdCategory.other) {
        final otherText = _otherCategoryController.text.trim();
        customCatToPass = otherText.isNotEmpty
            ? '$otherText ($_selectedScope)'
            : '$_selectedScope Other';
        eventName = _eventNameController.text.trim();
        collegeOrVenue = _venueController.text.trim();
        finalProofString = uploadedProofUrls.join('||');
      } else {
        customCatToPass = '$_selectedScope ${_selectedCategory.shortLabel}';
        eventName = _eventNameController.text.trim();
        collegeOrVenue = _venueController.text.trim();
        finalProofString = uploadedProofUrls.join('||');
      }

      final created = await widget.repository.applyOd(
        category: _selectedCategory,
        customCategory: customCatToPass,
        eventName: eventName,
        collegeOrVenue: collegeOrVenue,
        startDate: _startDate,
        endDate: _endDate,
        session: _selectedSession,
        reason: _reasonController.text.trim(),
        proofFileName: finalProofString,
        mentorId: _selectedMentor?.id,
        mentorName: _selectedMentor?.name,
        mentorEmail: _selectedMentor?.email,
        parentName: _parentNameController.text.trim(),
        parentPhone: _parentPhoneController.text.trim(),
      );

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          contentPadding: const EdgeInsets.all(24),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: AppColors.successBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 48,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _selectedCategory == OdCategory.generalLeave ? 'Leave Application Submitted!' : 'OD Application Submitted!',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Your ${_selectedCategory == OdCategory.generalLeave ? "leave request" : "request"} ${created.id} has been securely submitted and transferred to selected mentor ${created.mentorName} for review.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).pop();
                  },
                  child: const Text('Back to Dashboard'),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      debugPrint('Error applying for OD: $e');
      if (!mounted) return;
      setState(() => _isSubmitting = false);

      final errorMsg = e.toString().replaceAll('Exception: ', '').trim();
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.error),
              SizedBox(width: 8),
              Text('Cannot Submit OD', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            errorMsg.isNotEmpty ? errorMsg : 'An unexpected error occurred while submitting your OD application.',
            style: const TextStyle(fontSize: 13.5, color: AppColors.textPrimary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    } finally {
      if (mounted && _isSubmitting) {
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd MMM yyyy');
    final dateDisplay = _startDate == _endDate
        ? dateFormat.format(_startDate)
        : '${dateFormat.format(_startDate)} - ${dateFormat.format(_endDate)}';
    final daysCount = _endDate.difference(_startDate).inDays + 1;

    final user = widget.repository.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selectedCategory == OdCategory.generalLeave ? 'Apply for General Leave' : 'Apply for On-Duty (OD)',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Student Profile Header Pill
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      user.avatarInitials.isNotEmpty ? user.avatarInitials : 'ST',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${user.rollNumber} • ${user.yearSection}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Section 1: OD / Leave Category
            _buildSectionTitle(
              '1. Select ${_selectedCategory == OdCategory.generalLeave ? "Leave" : "OD"} Category',
              _selectedCategory == OdCategory.generalLeave
                  ? 'General leave for Day Scholars & Hostellers (leave other than OD)'
                  : 'Choose event classification (post-event proof required for all)',
            ),
            const SizedBox(height: 12),
            _buildCategoryGrid(),
            if (_selectedCategory == OdCategory.generalLeave) ...[
              const SizedBox(height: 14),
              _buildResidenceTypeSelector(),
            ] else ...[
              const SizedBox(height: 10),
              _buildCertificatePolicyNotice(),
              const SizedBox(height: 12),
              _buildScopeSelector(),
              if (_selectedCategory == OdCategory.other) ...[
                const SizedBox(height: 14),
                TextFormField(
                  controller: _otherCategoryController,
                  decoration: InputDecoration(
                    labelText: 'Specify Category Name *',
                    hintText: 'e.g. Model United Nations, Robotics, Debate, Quiz',
                    prefixIcon: const Icon(Icons.edit_note_rounded, color: Color(0xFF0D9488)),
                    filled: true,
                    fillColor: const Color(0xFF0D9488).withValues(alpha: 0.06),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: const Color(0xFF0D9488).withValues(alpha: 0.3)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF0D9488), width: 1.8),
                    ),
                  ),
                  validator: (v) {
                    if (_selectedCategory == OdCategory.other && (v == null || v.trim().isEmpty)) {
                      return 'Please enter the specific category name';
                    }
                    return null;
                  },
                ),
              ],
            ],
            const SizedBox(height: 24),

            // Section 2: Event Details (ONLY for non-General Leave)
            if (_selectedCategory != OdCategory.generalLeave) ...[
              _buildSectionTitle('2. Event Particulars', 'Enter the competition or institution details'),
              const SizedBox(height: 12),
              TextFormField(
                controller: _eventNameController,
                decoration: const InputDecoration(
                  labelText: 'Event / Competition Name *',
                  hintText: 'e.g. Smart India Hackathon / TechX Symposium',
                  prefixIcon: Icon(Icons.event_available_rounded),
                ),
                validator: (v) {
                  if (_selectedCategory == OdCategory.generalLeave) return null;
                  return v == null || v.trim().isEmpty ? 'Please enter the event name' : null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _venueController,
                decoration: const InputDecoration(
                  labelText: 'Organizing Institution / Venue *',
                  hintText: 'e.g. IIT Madras, Anna University, TCS Siruseri',
                  prefixIcon: Icon(Icons.place_rounded),
                ),
                validator: (v) {
                  if (_selectedCategory == OdCategory.generalLeave) return null;
                  return v == null || v.trim().isEmpty ? 'Please enter the venue' : null;
                },
              ),
              const SizedBox(height: 24),
            ],

            // Schedule & Duration
            _buildSectionTitle(
              _selectedCategory == OdCategory.generalLeave ? '2. Schedule & Duration' : '3. Schedule & Duration',
              'Select date range and daily session',
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDateRange,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month_rounded, color: AppColors.primaryLight),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Requested Date(s)',
                            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            dateDisplay,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$daysCount Day${daysCount > 1 ? 's' : ''}',
                        style: const TextStyle(
                          color: AppColors.primaryLight,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Session Selector
            Row(
              children: OdSession.values.map((session) {
                final isSelected = _selectedSession == session;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(session.label),
                      selected: isSelected,
                      selectedColor: AppColors.primaryLight.withValues(alpha: 0.15),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? AppColors.primaryLight : AppColors.textSecondary,
                      ),
                      onSelected: (_) => setState(() => _selectedSession = session),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Purpose & Rationale
            _buildSectionTitle(
              _selectedCategory == OdCategory.generalLeave ? '3. Purpose & Rationale' : '4. Purpose & Rationale',
              _selectedCategory == OdCategory.generalLeave
                  ? 'Explain your reason for taking leave (Day Scholar / Hosteller)'
                  : 'Explain your role and relevance to CSE',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reasonController,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: _selectedCategory == OdCategory.generalLeave ? 'Purpose / Reason for Leave *' : 'Purpose / Reason for OD *',
                hintText: _selectedCategory == OdCategory.generalLeave
                    ? 'State your reason for taking leave (e.g. medical illness, personal/family emergency, travel)...'
                    : 'Describe your participation, paper title, or project track...',
                alignLabelWithHint: true,
              ),
              validator: (v) => v == null || v.trim().length < 8 ? 'Please provide a clear reason' : null,
            ),
            const SizedBox(height: 24),

            // Section: Parent / Guardian Details
            _buildSectionTitle(
              _selectedCategory == OdCategory.generalLeave ? '4. Parent / Guardian Details' : '5. Parent / Guardian Details',
              'Parent name and contact number for institutional records',
              isMandatory: true,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _parentNameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Parent / Guardian Name *',
                hintText: 'e.g. Mr. S. Ramanathan / Mrs. K. Lakshmi',
                prefixIcon: Icon(Icons.family_restroom_rounded),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Please enter parent or guardian name';
                }
                if (v.trim().length < 3) {
                  return 'Please enter a valid full name';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _parentPhoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Parent Contact Number *',
                hintText: 'e.g. 9876543210',
                prefixIcon: Icon(Icons.phone_in_talk_rounded),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Please enter parent contact number';
                }
                final cleaned = v.trim().replaceAll(RegExp(r'[^0-9]'), '');
                if (cleaned.length < 10) {
                  return 'Please enter a valid 10-digit mobile number';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),

            // Section: Document Proof (ONLY for non-General Leave)
            if (_selectedCategory != OdCategory.generalLeave) ...[
              _buildSectionTitle(
                '6. Supporting Document / Proof',
                'Event brochure, invitation letter or registration slip (PDF, JPG, PNG)',
                isMandatory: true,
              ),
              const SizedBox(height: 12),
              _buildAttachmentPicker(),
              const SizedBox(height: 24),
            ],

            // Section: Designated Mentor Info
            _buildSectionTitle(
              _selectedCategory == OdCategory.generalLeave ? '5. Reviewing Faculty Mentor' : '7. Reviewing Faculty Mentor',
              'Assigned counselor from student & mentor setup (locked)',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF1565C0).withValues(alpha: 0.25)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.person_pin_rounded, color: Color(0xFF1565C0), size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _selectedMentor?.name ?? (user.mentorName.isNotEmpty ? user.mentorName : 'Assigned Mentor'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFBBF7D0)),
                              ),
                              child: const Text(
                                'Reviewer',
                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF16A34A)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_selectedMentor != null ? "Section ${_selectedMentor!.section} • ${_selectedMentor!.batchLabel}" : user.yearSection} • Cabin: ${_selectedMentor?.cabin ?? "IST"}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_rounded, size: 12, color: Color(0xFF64748B)),
                        SizedBox(width: 4),
                        Text(
                          'Assigned',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Submit Button
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitForm,
                child: _isSubmitting
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _uploadStatusMessage,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.send_rounded, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _selectedCategory == OdCategory.generalLeave
                                  ? (_selectedMentor != null
                                      ? 'Submit Leave to ${_selectedMentor!.name}'
                                      : 'Submit Leave Request to Mentor')
                                  : (_selectedMentor != null
                                      ? 'Submit OD to ${_selectedMentor!.name}'
                                      : 'Submit OD Request to Mentor'),
                              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, String subtitle, {bool isMandatory = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (isMandatory)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'MANDATORY',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.error,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildResidenceTypeSelector() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF2563EB).withValues(alpha: 0.25),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.person_pin_circle_rounded,
                size: 18,
                color: Color(0xFF2563EB),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Student Status: Day Scholar or Hosteller *',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: const Text(
                  'Non-OD Leave',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1D4ED8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Applicable for students taking leave other than OD (e.g. sick leave, home visit, personal reasons). Supporting documents are not required.',
            style: TextStyle(
              fontSize: 11.5,
              color: Color(0xFF64748B),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _residenceType = 'Day Scholar'),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      color: _residenceType == 'Day Scholar'
                          ? const Color(0xFF2563EB)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _residenceType == 'Day Scholar'
                            ? const Color(0xFF2563EB)
                            : const Color(0xFFCBD5E1),
                        width: _residenceType == 'Day Scholar' ? 1.6 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.directions_bus_rounded,
                          size: 16,
                          color: _residenceType == 'Day Scholar'
                              ? Colors.white
                              : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Day Scholar',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _residenceType == 'Day Scholar'
                                ? Colors.white
                                : const Color(0xFF334155),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _residenceType = 'Hosteller'),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      color: _residenceType == 'Hosteller'
                          ? const Color(0xFF2563EB)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _residenceType == 'Hosteller'
                            ? const Color(0xFF2563EB)
                            : const Color(0xFFCBD5E1),
                        width: _residenceType == 'Hosteller' ? 1.6 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.hotel_rounded,
                          size: 16,
                          color: _residenceType == 'Hosteller'
                              ? Colors.white
                              : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Hosteller',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _residenceType == 'Hosteller'
                                ? Colors.white
                                : const Color(0xFF334155),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryGrid() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: OdCategory.values.map((cat) {
        final isSelected = _selectedCategory == cat;
        String displayLabel = cat.label;
        if (isSelected && _selectedScope != null && cat != OdCategory.generalLeave) {
          displayLabel = '${cat.label} ($_selectedScope)';
        }

        return InkWell(
          onTap: () {
            setState(() {
              _selectedCategory = cat;
              _proofValidationError = null;
              if (cat == OdCategory.generalLeave) {
                _selectedScope = null;
              }
            });
            if (cat != OdCategory.generalLeave) {
              _promptScopeSelection(cat);
            }
          },
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isSelected ? cat.color.withValues(alpha: 0.12) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? cat.color : AppColors.cardBorder,
                width: isSelected ? 1.8 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  cat.icon,
                  size: 16,
                  color: isSelected ? cat.color : AppColors.textSecondary,
                ),
                const SizedBox(width: 7),
                Text(
                  displayLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? cat.color : AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCertificatePolicyNotice() {
    final catShort = _selectedCategory.shortLabel;
    final catColor = _selectedCategory.color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: catColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.workspace_premium_rounded, size: 16, color: catColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'POST-EVENT PROOF MANDATORY',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFC7D2FE)),
                      ),
                      child: const Text(
                        'All Categories',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF4338CA),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Per SRM institutional regulations, students in EVERY category ($catShort, Sports, Workshops, Conferences, etc.) must upload their Participant Certificate or Winner / Prize / Completion proof once the event concludes to keep OD access unlocked.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeSelector() {
    final hasChosen = _selectedScope != null;
    final isInternal = _selectedScope == 'Internal';
    final isExternal = _selectedScope == 'External';
    final catColor = _selectedCategory.color;
    final catShort = _selectedCategory.shortLabel;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasChosen
            ? catColor.withValues(alpha: 0.05)
            : const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasChosen
              ? catColor.withValues(alpha: 0.3)
              : const Color(0xFFF59E0B),
          width: hasChosen ? 1.2 : 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasChosen ? Icons.alt_route_rounded : Icons.help_outline_rounded,
                size: 18,
                color: hasChosen ? catColor : const Color(0xFFD97706),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasChosen
                      ? 'Event Scope: ${_selectedScope!} $catShort'
                      : 'Is this $catShort Internal or External? *',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: hasChosen ? const Color(0xFF1E293B) : const Color(0xFF92400E),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _promptScopeSelection(_selectedCategory),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  hasChosen ? 'Change' : 'Choose',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: catColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _selectedScope = 'Internal';
                      if (_venueController.text.trim().isEmpty || _venueController.text == 'SRMIST Kattankulathur Campus') {
                        _venueController.text = 'SRMIST Tiruchirappalli Campus';
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                    decoration: BoxDecoration(
                      color: isInternal ? catColor : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isInternal ? catColor : AppColors.cardBorder,
                        width: isInternal ? 1.5 : 1,
                      ),
                      boxShadow: isInternal
                          ? [
                              BoxShadow(
                                color: catColor.withValues(alpha: 0.25),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.apartment_rounded,
                          size: 16,
                          color: isInternal ? Colors.white : AppColors.textPrimary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Internal (Inside SRM)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isInternal ? FontWeight.w800 : FontWeight.w600,
                              color: isInternal ? Colors.white : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _selectedScope = 'External';
                      if (_venueController.text == 'SRMIST Tiruchirappalli Campus' || _venueController.text == 'SRMIST Kattankulathur Campus' || _venueController.text == 'SRM Tech Park, Main Campus') {
                        _venueController.clear();
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                    decoration: BoxDecoration(
                      color: isExternal ? const Color(0xFF0EA5E9) : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isExternal ? const Color(0xFF0EA5E9) : AppColors.cardBorder,
                        width: isExternal ? 1.5 : 1,
                      ),
                      boxShadow: isExternal
                          ? [
                              BoxShadow(
                                color: const Color(0xFF0EA5E9).withValues(alpha: 0.25),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.public_rounded,
                          size: 16,
                          color: isExternal ? Colors.white : AppColors.textPrimary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'External (Outside)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isExternal ? FontWeight.w800 : FontWeight.w600,
                              color: isExternal ? Colors.white : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isInternal
                ? '• Conducted inside SRMIST Campus / Tech Park / Department'
                : (isExternal
                    ? '• Outside College / Other Institutions / State / National Level'
                    : '• Please specify whether this $catShort event is inside SRM or outside college.'),
            style: TextStyle(
              fontSize: 11,
              color: hasChosen ? AppColors.textSecondary : const Color(0xFFB45309),
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  void _promptScopeSelection(OdCategory cat) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final catColor = cat.color;
        final catLabel = cat.label;
        final catShort = cat.shortLabel;

        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: catColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      cat.icon,
                      color: catColor,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          catLabel,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Is this $catShort Internal or External?',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Option 1: Internal Event
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _selectedCategory = cat;
                    _selectedScope = 'Internal';
                    if (_venueController.text.trim().isEmpty || _venueController.text == 'SRMIST Kattankulathur Campus') {
                      _venueController.text = 'SRMIST Tiruchirappalli Campus';
                    }
                  });
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _selectedScope == 'Internal'
                        ? catColor.withValues(alpha: 0.08)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _selectedScope == 'Internal'
                          ? catColor
                          : const Color(0xFFE2E8F0),
                      width: _selectedScope == 'Internal' ? 1.8 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.apartment_rounded, color: catColor, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Internal $catShort',
                                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFE0E7FF),
                                    borderRadius: BorderRadius.all(Radius.circular(6)),
                                  ),
                                  child: const Text(
                                    'Inside SRM',
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF4338CA)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              'Conducted inside SRMIST Tiruchirappalli Campus, Department labs, student chapters, or college grounds.',
                              style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Option 2: External Event
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _selectedCategory = cat;
                    _selectedScope = 'External';
                    if (_venueController.text == 'SRMIST Tiruchirappalli Campus' || _venueController.text == 'SRMIST Kattankulathur Campus' || _venueController.text == 'SRM Tech Park, Main Campus') {
                      _venueController.clear();
                    }
                  });
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _selectedScope == 'External'
                        ? const Color(0xFF0EA5E9).withValues(alpha: 0.08)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _selectedScope == 'External'
                          ? const Color(0xFF0EA5E9)
                          : const Color(0xFFE2E8F0),
                      width: _selectedScope == 'External' ? 1.8 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.public_rounded, color: Color(0xFF0EA5E9), size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'External $catShort',
                                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFE0F2FE),
                                    borderRadius: BorderRadius.all(Radius.circular(6)),
                                  ),
                                  child: const Text(
                                    'Outside College',
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF0369A1)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              'Conducted by other Colleges, Universities (IIT/NIT), SIH, Corporates, or State/National competitions.',
                              style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickUploadButton({
    required IconData icon,
    required String label,
    required Color color,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentPicker() {
    final hasError = _proofValidationError != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // If proofs have been attached, display all attached proofs as cards
        if (_attachedProofs.isNotEmpty) ...[
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _attachedProofs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final proof = _attachedProofs[index];
              final sizeStr = proof.sizeBytes > 0
                  ? _formatFileSize(proof.sizeBytes)
                  : 'Ready for upload';

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    if (proof.isImage && proof.bytes != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          proof.bytes!,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: proof.isPdf ? const Color(0xFFEFF6FF) : const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          proof.isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                          color: proof.isPdf ? AppColors.primaryLight : AppColors.success,
                          size: 22,
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Proof ${index + 1}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryLight,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  proof.fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(Icons.check_circle_rounded, size: 12, color: AppColors.success),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '$sizeStr • Ready to upload',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 19, color: AppColors.textMuted),
                      tooltip: 'Remove proof',
                      onPressed: () => setState(() {
                        _attachedProofs.removeAt(index);
                      }),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),

          // If less than 5 proofs, offer "+ Add Another Proof" button
          if (_attachedProofs.length < 5)
            InkWell(
              onTap: _showProofSourcePicker,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primaryLight.withValues(alpha: 0.4),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add_circle_outline_rounded, color: AppColors.primaryLight, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      '+ Add Another Proof (${_attachedProofs.length}/5 attached)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryLight,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ] else ...[
          // Empty State (0 proofs attached)
          InkWell(
            onTap: _showProofSourcePicker,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              decoration: BoxDecoration(
                color: hasError ? AppColors.error.withValues(alpha: 0.04) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: hasError ? AppColors.error : AppColors.cardBorder,
                  width: hasError ? 1.6 : 1,
                  style: BorderStyle.solid,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: hasError
                              ? AppColors.error.withValues(alpha: 0.1)
                              : const Color(0xFFEFF6FF),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.cloud_upload_rounded,
                          color: hasError ? AppColors.error : AppColors.primaryLight,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Upload Proof Documents (1 - 5)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: hasError ? AppColors.error : AppColors.textPrimary,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  '*',
                                  style: TextStyle(
                                    color: AppColors.error,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Attach 1 to 5 proofs (e.g. Invitation letter, Brochure, Acceptance letter)',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 14,
                        color: hasError ? AppColors.error : AppColors.textMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Quick Action Selection Buttons
                  Row(
                    children: [
                      Expanded(
                        child: _buildQuickUploadButton(
                          icon: Icons.photo_library_rounded,
                          label: 'Gallery',
                          color: const Color(0xFF6366F1),
                          bgColor: const Color(0xFFEEF2FF),
                          onTap: _pickFromGallery,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildQuickUploadButton(
                          icon: Icons.camera_alt_rounded,
                          label: 'Camera',
                          color: const Color(0xFF0D9488),
                          bgColor: const Color(0xFFCCFBF1),
                          onTap: _pickFromCamera,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildQuickUploadButton(
                          icon: Icons.folder_shared_rounded,
                          label: 'PDF / Files',
                          color: const Color(0xFFEA580C),
                          bgColor: const Color(0xFFFFEDD5),
                          onTap: _pickDocumentFile,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        if (hasError) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.error_outline_rounded, size: 14, color: AppColors.error),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _proofValidationError!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

