import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// Custom colors to match the app's theme
const PdfColor kNavy = PdfColor.fromInt(0xFF1A237E);    // Deep Navy Blue
const PdfColor kAzure = PdfColor.fromInt(0xFF00B0FF);   // Bright Azure
const PdfColor kIceWhite = PdfColor.fromInt(0xFFF4F7FA); // Soft background white

class PdfService {
  static Future<Uint8List> generatePdfBytes({
    required String learnerName,
    required String className,
    required String regNumber,
    required List<Map<String, dynamic>> subjects,
    required String term,
    required String year,
    String? enrollmentNumber,
    String? position,
    int? attendanceDays,
    String? conduct,
    String? teacherComment,
    String? passFailStatus,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (context) => pw.Container(
          alignment: pw.Alignment.center,
          child: pw.Text(
            'PROGRESS PRIVATE SECONDARY SCHOOL',
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: kNavy),
          ),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Generated on ${DateTime.now().toLocal().toString().split(' ')[0]}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
          ),
        ),
        build: (context) => [
          pw.SizedBox(height: 20),
          pw.Divider(thickness: 1, color: kNavy),
          pw.SizedBox(height: 20),

          // Learner Information
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: kIceWhite,
              border: pw.Border.all(color: kAzure),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Column(
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Name: ${learnerName.toUpperCase()}', style: pw.TextStyle(fontSize: 14, color: kNavy)),
                    pw.Text('Class: $className', style: pw.TextStyle(fontSize: 14, color: kNavy)),
                  ],
                ),
                pw.SizedBox(height: 5),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Reg No: $regNumber', style: pw.TextStyle(fontSize: 14, color: kNavy)),
                    pw.Text('Term $term, $year', style: pw.TextStyle(fontSize: 14, color: kNavy)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 20),

          // Administrative Details
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: kAzure),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (enrollmentNumber != null && enrollmentNumber.isNotEmpty)
                  pw.Text('Enrollment: $enrollmentNumber', style: pw.TextStyle(color: kNavy)),
                if (position != null && position.isNotEmpty)
                  pw.Text('Position: $position', style: pw.TextStyle(color: kNavy)),
                if (attendanceDays != null)
                  pw.Text('Attendance: $attendanceDays days', style: pw.TextStyle(color: kNavy)),
                if (conduct != null && conduct.isNotEmpty)
                  pw.Text('Conduct: $conduct', style: pw.TextStyle(color: kNavy)),
              ],
            ),
          ),
          pw.SizedBox(height: 30),

          // Subjects Table (manual construction with alternating row colors)
          pw.Text('ACADEMIC PERFORMANCE', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: kNavy)),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(color: kAzure, width: 0.5),
            children: [
              // Header row
              pw.TableRow(
                decoration: pw.BoxDecoration(color: kNavy),
                children: [
                  _tableHeaderCell('Subject'),
                  _tableHeaderCell('Test 1'),
                  _tableHeaderCell('Test 2'),
                  _tableHeaderCell('Exam'),
                  _tableHeaderCell('Total'),
                  _tableHeaderCell('Grade'),
                  _tableHeaderCell('Remarks'),
                ],
              ),
              // Data rows with alternating colors
              ...subjects.asMap().entries.map((entry) {
                final index = entry.key;
                final s = entry.value;
                final test1 = s['test1_score']?.toString() ?? '-';
                final test2 = s['test2_score']?.toString() ?? '-';
                final exam = s['exam_score']?.toString() ?? '-';
                final total = s['marks_scored']?.toString() ?? '-';
                final grade = s['grade'] ?? '-';
                final remarks = s['remarks'] ?? '';

                return pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: index.isOdd ? kIceWhite : PdfColors.white,
                  ),
                  children: [
                    _tableDataCell(s['subject_name'] ?? 'Unknown'),
                    _tableDataCell(test1),
                    _tableDataCell(test2),
                    _tableDataCell(exam),
                    _tableDataCell(total),
                    _tableDataCell(grade),
                    _tableDataCell(remarks, alignLeft: true),
                  ],
                );
              }).toList(),
            ],
          ),

          pw.SizedBox(height: 30),

          // Teacher's Comment
          if (teacherComment != null && teacherComment.isNotEmpty) ...[
            pw.Text('TEACHER\'S COMMENT', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: kNavy)),
            pw.SizedBox(height: 5),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: kAzure),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
              ),
              child: pw.Text(teacherComment, style: pw.TextStyle(fontSize: 12, color: kNavy)),
            ),
            pw.SizedBox(height: 20),
          ],

          // Promotion Result
          if (passFailStatus != null && passFailStatus.isNotEmpty)
            pw.Row(
              children: [
                pw.Text('Result: ', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: kNavy)),
                pw.Text(
                  passFailStatus,
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: passFailStatus == 'PASS' ? PdfColors.green700 : PdfColors.red700,
                  ),
                ),
              ],
            ),
        ],
      ),
    );

    return pdf.save();
  }

  // Helper for table header cells
  static pw.Widget _tableHeaderCell(String text) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      child: pw.Text(
        text,
        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        textAlign: pw.TextAlign.center,
      ),
    );
  }

  // Helper for table data cells
  static pw.Widget _tableDataCell(String text, {bool alignLeft = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      child: pw.Text(
        text,
        textAlign: alignLeft ? pw.TextAlign.left : pw.TextAlign.center,
      ),
    );
  }
} 