import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/od_models.dart';
import '../utils/file_download_helper.dart';

class OdReportPdfService {
  /// Builds the complete multi-page PDF document
  static Future<Uint8List> generateMonthlyAuditPdf({
    required List<OdRequest> requests,
    required UserProfile hod,
    String? periodLabel,
  }) async {
    final pdf = pw.Document();

    final approved = requests.where((r) => r.status == OdStatus.approved).toList();
    final pendingHod = requests.where((r) => r.status == OdStatus.pendingHod).toList();
    final declined = requests.where((r) => r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor).toList();

    final y1Total = requests.where((r) => r.year == 1).length;
    final y1App = approved.where((r) => r.year == 1).length;
    final y1Pend = requests.where((r) => r.year == 1 && r.status == OdStatus.pendingHod).length;
    final y1Dec = requests.where((r) => r.year == 1 && (r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor)).length;

    final y2Total = requests.where((r) => r.year == 2).length;
    final y2App = approved.where((r) => r.year == 2).length;
    final y2Pend = requests.where((r) => r.year == 2 && r.status == OdStatus.pendingHod).length;
    final y2Dec = requests.where((r) => r.year == 2 && (r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor)).length;

    final y3Total = requests.where((r) => r.year == 3).length;
    final y3App = approved.where((r) => r.year == 3).length;
    final y3Pend = requests.where((r) => r.year == 3 && r.status == OdStatus.pendingHod).length;
    final y3Dec = requests.where((r) => r.year == 3 && (r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor)).length;

    final y4Total = requests.where((r) => r.year == 4).length;
    final y4App = approved.where((r) => r.year == 4).length;
    final y4Pend = requests.where((r) => r.year == 4 && r.status == OdStatus.pendingHod).length;
    final y4Dec = requests.where((r) => r.year == 4 && (r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor)).length;

    final nowStr = DateFormat('dd MMMM yyyy, hh:mm a').format(DateTime.now());
    final displayPeriod = (periodLabel != null && periodLabel.isNotEmpty) ? periodLabel : DateFormat('MMMM yyyy').format(DateTime.now());

    final tableRows = <List<String>>[];
    for (int i = 0; i < requests.length; i++) {
      final r = requests[i];
      final statusLabel = r.status == OdStatus.approved
          ? 'Sanctioned'
          : (r.status == OdStatus.pendingHod ? 'Pending HOD' : 'Declined');
      final startStr = DateFormat('dd MMM').format(r.startDate);
      final endStr = DateFormat('dd MMM yyyy').format(r.endDate);
      final dates = startStr == endStr ? startStr : '$startStr - $endStr';
      final categoryLabel = (r.customCategory != null && r.customCategory!.trim().isNotEmpty)
          ? r.customCategory!.trim()
          : (r.eventScopeLabel.isNotEmpty ? '${r.category.shortLabel} (${r.eventScopeLabel})' : r.category.shortLabel);

      tableRows.add([
        '${i + 1}',
        r.rollNumber,
        r.studentName,
        r.formattedYearSection,
        categoryLabel,
        r.eventName,
        r.collegeOrVenue.isNotEmpty ? r.collegeOrVenue : 'Campus',
        dates,
        '${r.totalDays}d',
        statusLabel,
      ]);
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildPdfHeader(displayPeriod),
        footer: (context) => _buildPdfFooter(context),
        build: (context) => [
          pw.SizedBox(height: 6),

          // Meta Information Box
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
              border: pw.Border.all(color: PdfColors.grey300),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Signatory Authority: ${hod.name} (HOD CSE)',
                  style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900),
                ),
                pw.Text(
                  'Generated: $nowStr',
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.blueGrey700),
                ),
                pw.Text(
                  'Academic Year: 2025-2026',
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.blueGrey700),
                ),
                pw.Text(
                  'Total Records: ${requests.length} (Approved: ${approved.length}, Pending: ${pendingHod.length}, Declined: ${declined.length})',
                  style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),

          // Year-wise Distribution Table
          pw.Text(
            '1. CLASS / YEAR-WISE PARTICIPATION SUMMARY',
            style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: ['Class / Academic Year', 'Total Applications', 'Approved (Sanctioned)', 'Pending HOD Review', 'Declined'],
            data: [
              ['1st Year CSE', '$y1Total', '$y1App', '$y1Pend', '$y1Dec'],
              ['2nd Year CSE', '$y2Total', '$y2App', '$y2Pend', '$y2Dec'],
              ['3rd Year CSE', '$y3Total', '$y3App', '$y3Pend', '$y3Dec'],
              ['4th Year CSE', '$y4Total', '$y4App', '$y4Pend', '$y4Dec'],
            ],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8, color: PdfColors.blueGrey900),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
            headerAlignment: pw.Alignment.centerLeft,
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.center,
              2: pw.Alignment.center,
              3: pw.Alignment.center,
              4: pw.Alignment.center,
            },
          ),
          pw.SizedBox(height: 12),

          // Detailed Records Table
          pw.Text(
            '2. STUDENT OD ATTENDANCE EXEMPTION ROSTER',
            style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
          ),
          pw.SizedBox(height: 4),
          tableRows.isEmpty
              ? pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                  ),
                  child: pw.Text('No student OD records match the selected month / filters.', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                )
              : pw.TableHelper.fromTextArray(
                  headers: ['#', 'Reg No', 'Student Name', 'Year/Sec', 'Category', 'Event Name', 'Venue / College', 'Dates', 'Days', 'Status'],
                  data: tableRows,
                  headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.5, color: PdfColors.blueGrey900),
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey50),
                  cellStyle: const pw.TextStyle(fontSize: 7),
                  cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  columnWidths: {
                    0: const pw.FixedColumnWidth(18),
                    1: const pw.FixedColumnWidth(68),
                    2: const pw.FlexColumnWidth(2.0),
                    3: const pw.FixedColumnWidth(55),
                    4: const pw.FlexColumnWidth(1.8),
                    5: const pw.FlexColumnWidth(2.2),
                    6: const pw.FlexColumnWidth(1.8),
                    7: const pw.FixedColumnWidth(68),
                    8: const pw.FixedColumnWidth(24),
                    9: const pw.FixedColumnWidth(48),
                  },
                  headerAlignment: pw.Alignment.centerLeft,
                  cellAlignment: pw.Alignment.centerLeft,
                  cellAlignments: {
                    0: pw.Alignment.center,
                    8: pw.Alignment.center,
                    9: pw.Alignment.center,
                  },
                ),
          pw.SizedBox(height: 24),

          // Institutional Signatures Section
          pw.Container(
            padding: const pw.EdgeInsets.only(top: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Container(
                  width: 190,
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(color: PdfColors.blueGrey800, width: 1.2)),
                  ),
                  padding: const pw.EdgeInsets.only(top: 4),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text('FACULTY INCHARGE / MENTOR', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900)),
                      pw.Text('Department of CSE', style: const pw.TextStyle(fontSize: 7, color: PdfColors.blueGrey600)),
                    ],
                  ),
                ),
                pw.Container(
                  width: 190,
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(color: PdfColors.blueGrey800, width: 1.2)),
                  ),
                  padding: const pw.EdgeInsets.only(top: 4),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text(hod.name.toUpperCase(), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900)),
                      pw.Text('HEAD OF THE DEPARTMENT, CSE', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
                    ],
                  ),
                ),
                pw.Container(
                  width: 190,
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(color: PdfColors.blueGrey800, width: 1.2)),
                  ),
                  padding: const pw.EdgeInsets.only(top: 4),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text('DEAN (ENGINEERING & TECHNOLOGY)', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900)),
                      pw.Text('SRM Institute of Science and Technology', style: const pw.TextStyle(fontSize: 7, color: PdfColors.blueGrey600)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildPdfHeader(String periodLabel) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: PdfColors.blue900, width: 2)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'SRM INSTITUTE OF SCIENCE AND TECHNOLOGY',
                style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
              ),
              pw.Text(
                'Department of Computer Science & Engineering • Kattankulathur Campus',
                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey800),
              ),
              pw.SizedBox(height: 1),
              pw.Text(
                'OFFICIAL OD CLEARANCE & ATTENDANCE EXEMPTION SENATE AUDIT REPORT — $periodLabel',
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.green800),
              ),
            ],
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: pw.BoxDecoration(
              color: PdfColors.blue50,
              border: pw.Border.all(color: PdfColors.blue300),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Text(
              'INSTITUTIONAL SENATE COPY',
              style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blue800),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildPdfFooter(pw.Context context) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300, width: 0.8)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'CONFIDENTIAL • CSE OD Portal Senate Audit Document',
            style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey800),
          ),
        ],
      ),
    );
  }

  /// Direct file download of the PDF report
  static Future<void> downloadAuditPdf({
    required List<OdRequest> requests,
    required UserProfile hod,
    String? periodLabel,
  }) async {
    final pdfBytes = await generateMonthlyAuditPdf(
      requests: requests,
      hod: hod,
      periodLabel: periodLabel,
    );

    final sanitizedPeriod = (periodLabel ?? 'Report')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final filename = 'SRM_CSE_Monthly_OD_Report_$sanitizedPeriod.pdf';

    if (kIsWeb) {
      try {
        await downloadBytesAsFile(
          bytes: pdfBytes,
          filename: filename,
          mimeType: 'application/pdf',
        );
      } catch (e) {
        // Fallback to browser print/preview dialog if browser direct download fails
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

  /// Opens browser print preview dialog directly
  static Future<void> printAuditPdf({
    required List<OdRequest> requests,
    required UserProfile hod,
    String? periodLabel,
  }) async {
    final sanitizedPeriod = (periodLabel ?? 'Report')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final filename = 'SRM_CSE_Monthly_OD_Report_$sanitizedPeriod';

    await Printing.layoutPdf(
      name: filename,
      onLayout: (PdfPageFormat format) async {
        return generateMonthlyAuditPdf(
          requests: requests,
          hod: hod,
          periodLabel: periodLabel,
        );
      },
    );
  }
}
