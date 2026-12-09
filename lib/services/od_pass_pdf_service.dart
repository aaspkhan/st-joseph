import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/od_models.dart';
import '../services/od_repository.dart';
import '../services/od_security_service.dart';
import '../utils/file_download_helper.dart';
import '../utils/web_share_helper.dart';

class OdPassPdfService {
  /// Builds the high-resolution, print-ready Official OD Pass PDF
  static Future<Uint8List> generatePassPdf({
    required OdRequest request,
    String? hodName,
  }) async {
    final pdf = pw.Document();

    final dateFormat = DateFormat('dd MMMM yyyy');
    final startStr = dateFormat.format(request.startDate);
    final endStr = dateFormat.format(request.endDate);
    final dateDisplay = request.startDate == request.endDate ? startStr : '$startStr - $endStr';

    final effectiveHodName = (hodName != null && hodName.trim().isNotEmpty)
        ? hodName.trim()
        : OdRepository.hodProfile.name;

    final qrPayload = request.approvalQrPayload.isNotEmpty
        ? request.approvalQrPayload
        : OdSecurityService.generateSignedQrPayload(
            passId: request.id,
            rollNumber: request.rollNumber,
            studentName: request.studentName,
            startDate: request.startDate,
            endDate: request.endDate,
            actionTime: request.hodReviewedAt ?? request.appliedAt,
          );

    final issuedAtStr = DateFormat('dd MMM yyyy, hh:mm a').format(request.hodReviewedAt ?? request.appliedAt);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blue900, width: 2),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            padding: const pw.EdgeInsets.all(20),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Institutional Header
                pw.Center(
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'SRM INSTITUTE OF SCIENCE AND TECHNOLOGY',
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue900,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        'Tiruchirappalli Campus • Faculty of Engineering & Technology',
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'DEPARTMENT OF COMPUTER SCIENCE & ENGINEERING',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue800,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        decoration: const pw.BoxDecoration(
                          color: PdfColors.blue900,
                          borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
                        ),
                        child: pw.Text(
                          'OFFICIAL ON-DUTY (OD) ATTENDANCE EXEMPTION PASS',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 14),
                pw.Divider(color: PdfColors.blue900, thickness: 1),
                pw.SizedBox(height: 10),

                // Pass Status & Identification Strip
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'PASS ID: ${request.id}',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blue900,
                          ),
                        ),
                        pw.Text(
                          'Issued: $issuedAtStr',
                          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                        ),
                      ],
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: const pw.BoxDecoration(
                        color: PdfColors.green800,
                        borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
                      ),
                      child: pw.Text(
                        'SANCTIONED & VERIFIED',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 12),

                // Student & Academic Routing Details
                pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(color: PdfColors.grey300),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'STUDENT PROFILE & ACADEMIC ROUTING',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue900,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: _buildPdfField('Student Name', request.studentName, isBold: true),
                          ),
                          pw.Expanded(
                            child: _buildPdfField('Register Number', request.rollNumber, isBold: true),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 4),
                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: _buildPdfField('Department', request.department.isNotEmpty ? request.department : 'Computer Science & Engineering'),
                          ),
                          pw.Expanded(
                            child: _buildPdfField('Section & Batch', 'Sec ${request.section} • Batch ${request.batchNumber}'),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 4),
                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: _buildPdfField('Academic Year', '${request.yearRoman} Year (Sem ${request.semester})'),
                          ),
                          pw.Expanded(
                            child: _buildPdfField('Faculty Counselor', request.mentorName.isNotEmpty ? request.mentorName : 'Assigned Mentor'),
                          ),
                        ],
                      ),
                      if (request.parentName != null && request.parentName!.trim().isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Row(
                          children: [
                            pw.Expanded(
                              child: _buildPdfField(
                                'Parent / Guardian',
                                '${request.parentName!}${request.parentPhone != null && request.parentPhone!.isNotEmpty ? " (Ph: ${request.parentPhone})" : ""}',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),

                // OD Sanction & Event Information
                pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(color: PdfColors.grey300),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'SANCTIONED ON-DUTY (OD) EVENT DETAILS',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue900,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Row(
                        children: [
                          pw.Expanded(
                            flex: 2,
                            child: _buildPdfField('Event / Activity', request.eventName, isBold: true),
                          ),
                          pw.Expanded(
                            flex: 1,
                            child: _buildPdfField('Category', request.effectiveCategoryDisplay),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 4),
                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: _buildPdfField('Organizing Venue', request.collegeOrVenue.isNotEmpty ? request.collegeOrVenue : 'SRMIST Tiruchirappalli Campus'),
                          ),
                          pw.Expanded(
                            child: _buildPdfField('Session', request.session.label),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 4),
                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: _buildPdfField('Sanctioned Dates', dateDisplay, isBold: true),
                          ),
                          pw.Expanded(
                            child: _buildPdfField('Total Duration', '${request.totalDays} Day${request.totalDays > 1 ? "s" : ""} (Full Attendance Exemption)'),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 4),
                      _buildPdfField('Purpose / Justification', request.reason),
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),

                // QR Code Verification Block + Digital Security
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                      width: 85,
                      height: 85,
                      padding: const pw.EdgeInsets.all(4),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.blue900, width: 1.5),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.BarcodeWidget(
                        barcode: pw.Barcode.qrCode(),
                        data: qrPayload,
                      ),
                    ),
                    pw.SizedBox(width: 14),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'CRYPTOGRAPHIC VERIFICATION SEAL',
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900,
                            ),
                          ),
                          pw.SizedBox(height: 3),
                          pw.Text(
                            'Course instructors and examination coordinators can scan the QR code using the CSE OD App to authenticate this sanction live against the central department database.',
                            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            'Remarks by Reviewer: ${request.mentorRemarks ?? "Recommended for approval based on verified credentials."}',
                            style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic, color: PdfColors.grey800),
                          ),
                          if (request.hodRemarks != null && request.hodRemarks!.isNotEmpty) ...[
                            pw.SizedBox(height: 2),
                            pw.Text(
                              'Remarks by HOD: ${request.hodRemarks}',
                              style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic, color: PdfColors.blue900),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                pw.Spacer(),

                // Endorsement & Authorization Signatures
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(color: PdfColors.green700),
                            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                          ),
                          child: pw.Text(
                            'DIGITALLY ENDORSED',
                            style: pw.TextStyle(
                              fontSize: 7.5,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.green800,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          request.mentorName.isNotEmpty ? request.mentorName : 'Faculty Counselor',
                          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                        ),
                        pw.Text(
                          'Batch Counselor, CSE',
                          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(color: PdfColors.blue900),
                            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                          ),
                          child: pw.Text(
                            'OFFICIALLY SANCTIONED',
                            style: pw.TextStyle(
                              fontSize: 7.5,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          effectiveHodName,
                          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
                        ),
                        pw.Text(
                          'Professor & Head, CSE',
                          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 10),
                pw.Divider(color: PdfColors.grey400, thickness: 0.5),
                pw.SizedBox(height: 4),
                pw.Center(
                  child: pw.Text(
                    'Per SRM Institute of Science and Technology Attendance Exemption Policy • Counterfeit passes are subject to disciplinary action.',
                    style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildPdfField(String label, String value, {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 95,
            child: pw.Text(
              '$label:',
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: PdfColors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Shares the official OD Pass PDF via native share sheet or downloads it on Web
  static Future<void> sharePassPdf({
    required OdRequest request,
    String? hodName,
  }) async {
    final pdfBytes = await generatePassPdf(
      request: request,
      hodName: hodName,
    );

    final cleanRoll = request.rollNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '');
    final cleanId = request.id.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final filename = 'Official_OD_Pass_${cleanRoll}_$cleanId.pdf';

    if (kIsWeb) {
      // Prefer the browser's native share sheet (mobile browsers), else download.
      final shared = await webShareFile(
        bytes: pdfBytes,
        filename: filename,
        mimeType: 'application/pdf',
        title: 'Official OD Pass • ${request.studentName}',
        text: 'Official On-Duty Pass ${request.id} for ${request.studentName} (${request.rollNumber})',
      );
      if (shared) return;
      try {
        await downloadBytesAsFile(
          bytes: pdfBytes,
          filename: filename,
          mimeType: 'application/pdf',
        );
      } catch (_) {
        await Printing.layoutPdf(
          name: filename,
          onLayout: (PdfPageFormat format) async => pdfBytes,
        );
      }
    } else {
      await Printing.sharePdf(
        bytes: pdfBytes,
        filename: filename,
      );
    }
  }

  /// Builds human-readable text summary of the pass for messaging / quick copy
  static String buildPassTextSummary(OdRequest request, {String? hodName}) {
    final dateFormat = DateFormat('dd MMM yyyy');
    final startStr = dateFormat.format(request.startDate);
    final endStr = dateFormat.format(request.endDate);
    final dateDisplay = request.startDate == request.endDate ? startStr : '$startStr to $endStr';
    final effectiveHodName = (hodName != null && hodName.trim().isNotEmpty)
        ? hodName.trim()
        : OdRepository.hodProfile.name;

    return '''
*OFFICIAL DIGITAL ON-DUTY (OD) PASS*
SRM Institute of Science and Technology • Department of CSE

*Status:* Sanctioned & Approved (Pass Issued)
*Pass ID:* ${request.id}
*Student:* ${request.studentName} (${request.rollNumber})
*Class:* ${request.yearRoman} Year - ${request.department} (Sec ${request.section}, Batch ${request.batchNumber})

*Event:* ${request.eventName}
*Category:* ${request.effectiveCategoryDisplay}
*Venue:* ${request.collegeOrVenue.isNotEmpty ? request.collegeOrVenue : "SRMIST Campus"}
*Sanctioned Dates:* $dateDisplay (${request.totalDays} Day${request.totalDays > 1 ? "s" : ""})
*Session:* ${request.session.label}

*Faculty Counselor:* ${request.mentorName.isNotEmpty ? request.mentorName : "Assigned Mentor"}
*Head of Department:* $effectiveHodName (Sanctioned)

_This official pass is cryptographically recorded in the SRM University central database._
'''.trim();
  }
}
