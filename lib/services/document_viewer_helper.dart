import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/od_models.dart';
import '../theme/app_theme.dart';

/// Helper to reliably open, preview, and verify attached OD proof documents
class DocumentViewerHelper {
  /// Opens the document proof for an OD request with smart format detection
  /// Opens the document proof for an OD request with smart format detection
  static Future<void> openDocument(
    BuildContext context,
    OdRequest request, {
    bool showActions = false,
  }) async {
    final items = request.proofItems;

    if (items.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.info_outline_rounded, color: Colors.white, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No supporting proof document is attached.',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.textPrimary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
      return;
    }

    // If multiple proofs (2 to 3 proofs) are attached, open multi-proof viewer
    if (items.length > 1) {
      showMultiProofViewer(context, request, showActions: showActions);
      return;
    }

    final url = request.resolvedProofUrl;

    if (url == null || url.trim().isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No online document link is available for "${request.proofDisplayTitle}".',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.textPrimary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
      return;
    }

    if (request.isProofImage) {
      // If it's an image, show in-app zoomable viewer dialog
      showImagePreview(
        context,
        url: url,
        title: request.proofDisplayTitle,
        showActions: showActions,
      );
    } else {
      // If it's a PDF or another file type, launch in external/in-app browser
      await launchDocumentUrl(
        context,
        url: url,
        title: request.proofDisplayTitle,
      );
    }
  }

  /// Opens the submitted post-event completion certificate with smart format detection
  static Future<void> openCertificateDocument(
    BuildContext context,
    OdRequest request, {
    bool showActions = false,
  }) async {
    final url = request.resolvedCompletionProofUrl ?? request.completionProofUrl;

    if (url == null || url.trim().isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No online link found for "${request.completionProofDisplayTitle}".',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.textPrimary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
      return;
    }

    final title = '${request.studentName} • ${request.completionProofDisplayTitle}';

    if (request.isCompletionProofImage) {
      showImagePreview(
        context,
        url: url,
        title: title,
        showActions: showActions,
      );
    } else {
      await launchDocumentUrl(
        context,
        url: url,
        title: title,
      );
    }
  }

  /// Displays an in-app viewer for multiple supporting proofs (2 to 3 documents)
  static void showMultiProofViewer(
    BuildContext context,
    OdRequest request, {
    bool showActions = false,
  }) {
    final items = request.proofItems;
    int currentIndex = 0;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final currentRaw = items[currentIndex];
          final currentUrl = OdRequest.resolveSingleProofUrl(currentRaw);
          final isImage = OdRequest.isItemImage(currentRaw);
          final title = OdRequest.formatProofTitle(currentRaw);

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Dialog Header
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: const BoxDecoration(
                      color: AppColors.scaffoldBg,
                      border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            isImage ? Icons.image_rounded : Icons.picture_as_pdf_rounded,
                            color: AppColors.primaryLight,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Supporting Proof (${currentIndex + 1} of ${items.length})',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.textPrimary),
                              ),
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          splashRadius: 18,
                        ),
                      ],
                    ),
                  ),

                  // Proof Switcher Tabs
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    color: const Color(0xFFF8FAFC),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(items.length, (idx) {
                        final isSel = idx == currentIndex;
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Text(
                              'Proof ${idx + 1}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: isSel ? FontWeight.w700 : FontWeight.w600,
                                color: isSel ? Colors.white : AppColors.textPrimary,
                              ),
                            ),
                            selected: isSel,
                            selectedColor: AppColors.primaryLight,
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: isSel ? AppColors.primaryLight : const Color(0xFFCBD5E1),
                            ),
                            visualDensity: VisualDensity.compact,
                            showCheckmark: false,
                            onSelected: (_) => setDialogState(() => currentIndex = idx),
                          ),
                        );
                      }),
                    ),
                  ),

                  // Image Viewer or Document View
                  Flexible(
                    child: Container(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.58,
                        minHeight: 220,
                      ),
                      color: const Color(0xFF0F172A),
                      width: double.infinity,
                      child: currentUrl == null
                          ? const Center(
                              child: Text(
                                'No document preview available',
                                style: TextStyle(color: Colors.white70),
                              ),
                            )
                          : isImage
                              ? InteractiveViewer(
                                  minScale: 0.8,
                                  maxScale: 4.5,
                                  child: Image.network(
                                    currentUrl,
                                    fit: BoxFit.contain,
                                    loadingBuilder: (context, child, progress) {
                                      if (progress == null) return child;
                                      return const Center(
                                        child: CircularProgressIndicator(color: Colors.white),
                                      );
                                    },
                                    errorBuilder: (context, error, stackTrace) {
                                      return Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(20),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.broken_image_rounded, color: Colors.white60, size: 48),
                                              const SizedBox(height: 10),
                                              const Text(
                                                'Unable to render image directly.',
                                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                                              ),
                                              const SizedBox(height: 12),
                                              ElevatedButton.icon(
                                                onPressed: () => launchDocumentUrl(context, url: currentUrl, title: title),
                                                icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                                                label: const Text('Open in Browser'),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: AppColors.primaryLight,
                                                  foregroundColor: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                )
                              : Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(16),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(alpha: 0.1),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 44),
                                        ),
                                        const SizedBox(height: 14),
                                        Text(
                                          title,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'PDF / Document Proof',
                                          style: TextStyle(color: Colors.white70, fontSize: 12),
                                        ),
                                        const SizedBox(height: 18),
                                        ElevatedButton.icon(
                                          onPressed: () => launchDocumentUrl(context, url: currentUrl, title: title),
                                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                                          label: const Text('View Document'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.primaryLight,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                    ),
                  ),

                  // Bottom Navigation Controls
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: AppColors.cardBorder)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: currentIndex > 0
                              ? () => setDialogState(() => currentIndex--)
                              : null,
                          icon: const Icon(Icons.arrow_back_ios_rounded, size: 14),
                          label: const Text('Previous Proof'),
                        ),
                        Text(
                          '${currentIndex + 1} of ${items.length}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        TextButton(
                          onPressed: currentIndex < items.length - 1
                              ? () => setDialogState(() => currentIndex++)
                              : null,
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Next Proof'),
                              SizedBox(width: 4),
                              Icon(Icons.arrow_forward_ios_rounded, size: 14),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Reliably launches a document URL using multi-tier fallback modes
  static Future<void> launchDocumentUrl(
    BuildContext context, {
    required String url,
    String? title,
  }) async {
    final cleanUrl = url.trim();
    final uri = Uri.tryParse(cleanUrl) ?? Uri.parse(Uri.encodeFull(cleanUrl));

    // Provide immediate user feedback that action is happening
    if (context.mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Opening ${title ?? "document"}...',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
          duration: const Duration(milliseconds: 1500),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.primaryLight,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }

    bool launched = false;

    // 1. Try launching in external application (e.g. Chrome / Drive PDF Viewer)
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      debugPrint('Launch externalApplication result: $launched');
    } catch (e) {
      debugPrint('Launch externalApplication error: $e');
    }

    // 2. Try launching in in-app browser view if external app failed
    if (!launched) {
      try {
        launched = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
        debugPrint('Launch inAppBrowserView result: $launched');
      } catch (e) {
        debugPrint('Launch inAppBrowserView error: $e');
      }
    }

    // 3. Try platform default as a final launch attempt
    if (!launched) {
      try {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
        debugPrint('Launch platformDefault result: $launched');
      } catch (e) {
        debugPrint('Launch platformDefault error: $e');
      }
    }

    // If all launch attempts failed, provide user with copy link option
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not open document viewer automatically.'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'Copy Link',
            textColor: Colors.white,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: cleanUrl));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Document link copied to clipboard!'),
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),
        ),
      );
    }
  }

  /// Displays an in-app interactive zoomable dialog for image proofs
  static void showImagePreview(
    BuildContext context, {
    required String url,
    required String title,
    bool showActions = false,
  }) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Dialog Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  color: AppColors.scaffoldBg,
                  border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.image_rounded, color: AppColors.primaryLight, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      splashRadius: 18,
                    ),
                  ],
                ),
              ),

              // Interactive Image View
              Flexible(
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.65,
                    minHeight: 220,
                  ),
                  color: const Color(0xFF0F172A),
                  width: double.infinity,
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.5,
                    child: Image.network(
                      url,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        final percent = progress.expectedTotalBytes != null
                            ? (progress.cumulativeBytesLoaded / progress.expectedTotalBytes!)
                            : null;
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(
                                value: percent,
                                color: Colors.white,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Loading verified document...',
                                style: TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.broken_image_rounded, color: Colors.white60, size: 48),
                                const SizedBox(height: 10),
                                const Text(
                                  'Unable to render image directly.',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                                ),
                                if (showActions) ...[
                                  const SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      Navigator.of(dialogCtx).pop();
                                      launchDocumentUrl(context, url: url, title: title);
                                    },
                                    icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                                    label: const Text('Open in Browser'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primaryLight,
                                      foregroundColor: Colors.white,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),

              // Action Bar (hidden when showActions is false)
              if (showActions)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.cardBorder)),
                  ),
                  child: Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: url));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Document link copied to clipboard!'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('Copy Link'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: const BorderSide(color: AppColors.cardBorder),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const Spacer(),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(dialogCtx).pop();
                          launchDocumentUrl(context, url: url, title: title);
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('Open in Browser'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryLight,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          elevation: 0,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
