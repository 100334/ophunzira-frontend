import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import '../config.dart';

const Color kNavy = Color(0xFF1A237E);
const Color kAzure = Color(0xFF00B0FF);
const Color kWhite = Colors.white;
const Color kIceWhite = Color(0xFFF4F7FA);

class ReportCardScreen extends StatefulWidget {
  final Map<String, dynamic>? user;
  final int initialTerm;
  final int initialYear;

  const ReportCardScreen({
    super.key,
    required this.user,
    this.initialTerm = 1,
    this.initialYear = 2026,
  });

  @override
  State<ReportCardScreen> createState() => _ReportCardScreenState();
}

class _ReportCardScreenState extends State<ReportCardScreen> {
  final _storage = const FlutterSecureStorage();

  late int _selectedTerm;
  late int _selectedYear;
  late String _selectedExamType; // 'test1', 'test2', 'exam', 'final'

  Map<String, dynamic>? _reportData;
  Map<String, dynamic>? _learnerInfo;
  Map<String, dynamic>? _headerInfo;
  List<dynamic> _subjects = [];

  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedTerm = widget.initialTerm;
    _selectedYear = widget.initialYear;
    _selectedExamType = 'final'; // Default to final view
    _fetchReport();
  }

  Future<void> _fetchReport() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        setState(() {
          _errorMessage = 'Authentication required';
          _isLoading = false;
        });
        return;
      }

      final url = Config.getEndpoint('/learner/my-report?term=$_selectedTerm&year=$_selectedYear');

      final response = await http.get(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);

        if (responseData['success'] == true) {
          final data = responseData['data'] as Map<String, dynamic>;

          setState(() {
            _reportData = data;
            _learnerInfo = data['learner'] as Map<String, dynamic>?;
            _headerInfo = data['header'] as Map<String, dynamic>?;
            _subjects = data['subjects'] as List<dynamic>? ?? [];
            _isLoading = false;
          });
        } else {
          setState(() {
            _errorMessage = responseData['message'] ?? 'Failed to load report';
            _isLoading = false;
          });
        }
      } else if (response.statusCode == 404) {
        setState(() {
          _errorMessage = 'No report card released for this term.';
          _isLoading = false;
        });
      } else {
        String errorMessage;
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? 'Server error (${response.statusCode})';
        } catch (_) {
          errorMessage = 'Server error (${response.statusCode})';
        }
        setState(() {
          _errorMessage = errorMessage;
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Network error. Please check your connection.';
        _isLoading = false;
      });
    }
  }

  // Calculate average and round to whole number
  int _calculateRoundedAverage(int? test1, int? test2, int? exam) {
    final t1 = test1 ?? 0;
    final t2 = test2 ?? 0;
    final e = exam ?? 0;
    final average = (t1 + t2 + e) / 3.0;
    return average.round(); // Round to nearest whole number
  }

  // Calculate grade based on average score
  String _calculateGradeFromAverage(int average, int totalMarks) {
    if (totalMarks <= 0) return 'N/A';
    final percentage = (average / totalMarks) * 100;
    if (percentage >= 85) return 'A';
    if (percentage >= 75) return 'B';
    if (percentage >= 65) return 'C';
    if (percentage >= 40) return 'D';
    return 'F';
  }

  // Calculate grade based on individual score
  String _calculateGradeFromScore(int? score, int totalMarks) {
    if (score == null || totalMarks <= 0) return '-';
    final percentage = (score / totalMarks) * 100;
    if (percentage >= 85) return 'A';
    if (percentage >= 75) return 'B';
    if (percentage >= 65) return 'C';
    if (percentage >= 40) return 'D';
    return 'F';
  }

  // Calculate remarks based on grade
  String _getRemarksFromGrade(String grade) {
    switch (grade) {
      case 'A':
        return 'Excellent';
      case 'B':
        return 'Very Good';
      case 'C':
        return 'Good';
      case 'D':
        return 'Pass';
      case 'F':
        return 'Fail';
      default:
        return 'N/A';
    }
  }

  int? _getSelectedScore(Map<String, dynamic> subject) {
    switch (_selectedExamType) {
      case 'test1':
        return subject['test1_score'] as int?;
      case 'test2':
        return subject['test2_score'] as int?;
      case 'exam':
        return subject['exam_score'] as int?;
      case 'final':
        return null;
      default:
        return null;
    }
  }

  // Color for grade/remarks
  Color _getGradeColor(String grade) {
    switch (grade) {
      case 'A':
        return Colors.purple;
      case 'B':
        return Colors.blue;
      case 'C':
        return Colors.green;
      case 'D':
        return Colors.orange;
      case 'F':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  Color _getRemarksColor(String remarks) {
    switch (remarks) {
      case 'Excellent':
        return Colors.purple;
      case 'Very Good':
        return Colors.blue;
      case 'Good':
        return Colors.green;
      case 'Pass':
        return Colors.orange;
      case 'Fail':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PDF Generation
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _generatePdf() async {
    if (!mounted) return;

    if (_subjects.isEmpty) {
      _showErrorSnackbar('No report data available');
      return;
    }

    try {
      final pdf = pw.Document();

      pw.ImageProvider? logoImage;
      try {
        final logoBytes = await rootBundle.load('assets/res/logo.png');
        logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
      } catch (e) {
        debugPrint('Logo not found, continuing without logo');
      }

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Header with logo and school name
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (logoImage != null)
                      pw.Container(
                        width: 80,
                        height: 80,
                        child: pw.Image(logoImage),
                      ),
                    pw.SizedBox(width: 10),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text(
                            'Progress Private Secondary School',
                            style: pw.TextStyle(
                              fontSize: 20,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900,
                            ),
                            textAlign: pw.TextAlign.right,
                          ),
                          pw.Text(
                            'REPORT CARD',
                            style: pw.TextStyle(
                              fontSize: 28,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 20),

                // Student info card
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.blue900),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'Student: ${_learnerInfo?['name'] ?? widget.user?['username'] ?? 'Unknown'}',
                            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
                          ),
                          pw.Text('Reg No: ${_learnerInfo?['reg_number'] ?? widget.user?['regNumber'] ?? 'N/A'}'),
                        ],
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text('Class: ${_learnerInfo?['class_name'] ?? 'Unknown'}'),
                          pw.Text('Term $_selectedTerm, $_selectedYear'),
                          pw.Text('Report Type: ${_selectedExamType == 'final' ? 'Final (All components)' : _selectedExamType.toUpperCase()}'),
                        ],
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 20),

                // Table title
                pw.Text(
                  'ACADEMIC PERFORMANCE',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue700,
                  ),
                ),
                pw.SizedBox(height: 8),

                // Table with subject scores, grade, and remarks
                if (_selectedExamType == 'final')
                  _buildFullPdfTable()
                else
                  _buildSimplePdfTable(),

                pw.SizedBox(height: 20),

                // Teacher's Comment Section
                pw.Container(
                  padding: const pw.EdgeInsets.all(16),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.blue50,
                    border: pw.Border.all(color: PdfColors.blue900, width: 2),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        children: [
                          pw.Text('📝 ', style: pw.TextStyle(fontSize: 16)),
                          pw.Text(
                            'TEACHER\'S COMMENT',
                            style: pw.TextStyle(
                              fontSize: 14,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900,
                            ),
                          ),
                        ],
                      ),
                      pw.Divider(color: PdfColors.blue300),
                      pw.SizedBox(height: 8),
                      pw.Text(
                        _headerInfo?['teacher_comment']?.isNotEmpty == true
                            ? _headerInfo!['teacher_comment']
                            : 'No comment provided.',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontStyle: pw.FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),

                pw.SizedBox(height: 16),

                // Attendance and Results Summary
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.blue900),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'SUMMARY',
                            style: pw.TextStyle(
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900,
                            ),
                          ),
                          if (_headerInfo?['pass_fail_status'] != null)
                            pw.Container(
                              padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              decoration: pw.BoxDecoration(
                                color: _headerInfo!['pass_fail_status'] == 'PASS'
                                    ? PdfColors.green100
                                    : PdfColors.red100,
                                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                              ),
                              child: pw.Text(
                                _headerInfo!['pass_fail_status'],
                                style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                  color: _headerInfo!['pass_fail_status'] == 'PASS'
                                      ? PdfColors.green900
                                      : PdfColors.red900,
                                ),
                              ),
                            ),
                        ],
                      ),
                      pw.SizedBox(height: 8),
                      pw.Divider(color: PdfColors.blue300),
                      pw.SizedBox(height: 8),

                      // Attendance info
                      if (_headerInfo?['attendance_days'] != null && _headerInfo?['total_days'] != null)
                        pw.Row(
                          children: [
                            pw.Text('📅 ', style: pw.TextStyle(fontSize: 12)),
                            pw.Text(
                              'Attendance: ${_headerInfo!['attendance_days']}/${_headerInfo!['total_days']} days '
                                  '(${_headerInfo!['attendance_percentage'] ?? 0}%)',
                              style: const pw.TextStyle(fontSize: 11),
                            ),
                          ],
                        ),

                      if (_headerInfo?['position'] != null)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 4),
                          child: pw.Row(
                            children: [
                              pw.Text('🏆 ', style: pw.TextStyle(fontSize: 12)),
                              pw.Text(
                                'Position: ${_headerInfo!['position']}',
                                style: const pw.TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ),

                      if (_headerInfo?['conduct']?.isNotEmpty == true)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 4),
                          child: pw.Row(
                            children: [
                              pw.Text('👤 ', style: pw.TextStyle(fontSize: 12)),
                              pw.Text(
                                'Conduct: ${_headerInfo!['conduct']}',
                                style: const pw.TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // Footer
                pw.SizedBox(height: 20),
                pw.Center(
                  child: pw.Text(
                    'This is a computer-generated document. Valid without signature.',
                    style: pw.TextStyle(
                      fontSize: 8,
                      color: PdfColors.grey600,
                      fontStyle: pw.FontStyle.italic,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );

      final pdfBytes = await pdf.save();
      final fileName = 'report_term${_selectedTerm}_${_selectedYear}_${_selectedExamType}.pdf';

      if (!mounted) return;

      if (kIsWeb) {
        await Printing.sharePdf(bytes: pdfBytes, filename: fileName);
        _showSuccessSnackbar('PDF generated – check your downloads folder');
      } else {
        final output = await getTemporaryDirectory();
        final file = File('${output.path}/$fileName');
        await file.writeAsBytes(pdfBytes);
        await Printing.sharePdf(bytes: pdfBytes, filename: fileName);
        _showSuccessSnackbar('PDF saved to ${file.path}');
      }
    } catch (e) {
      _showErrorSnackbar('Failed to generate PDF: $e');
    }
  }

  // Full table for Final exam with Average, Grade, and Remarks
  pw.Table _buildFullPdfTable() {
    return pw.TableHelper.fromTextArray(
      headers: ['Subject', 'Test 1', 'Test 2', 'Exam', 'Average', 'Grade', 'Remarks'],
      data: _subjects.map<List<String>>((s) {
        final t1 = s['test1_score']?.toString() ?? '-';
        final t2 = s['test2_score']?.toString() ?? '-';
        final exam = s['exam_score']?.toString() ?? '-';
        final totalMarks = s['total_marks'] ?? 100;
        final avg = _calculateRoundedAverage(
            s['test1_score'], s['test2_score'], s['exam_score']);

        // Calculate grade based on average
        final grade = _calculateGradeFromAverage(avg, totalMarks);
        // Calculate remarks based on grade
        final remarks = _getRemarksFromGrade(grade);

        return [
          s['subject_name'] ?? 'Unknown',
          t1,
          t2,
          exam,
          avg.toString(),
          grade,
          remarks
        ];
      }).toList(),
      border: pw.TableBorder.all(color: PdfColors.blue700),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
      cellStyle: const pw.TextStyle(fontSize: 10),
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.center,
        2: pw.Alignment.center,
        3: pw.Alignment.center,
        4: pw.Alignment.center,
        5: pw.Alignment.center,
        6: pw.Alignment.centerLeft,
      },
    );
  }

  // Simple table for Test 1/Test 2/Exam
  pw.Table _buildSimplePdfTable() {
    String scoreTitle;
    switch (_selectedExamType) {
      case 'test1':
        scoreTitle = 'Test 1';
        break;
      case 'test2':
        scoreTitle = 'Test 2';
        break;
      case 'exam':
        scoreTitle = 'Exam';
        break;
      default:
        scoreTitle = 'Score';
    }

    return pw.TableHelper.fromTextArray(
      headers: ['Subject', scoreTitle, 'Grade', 'Remarks'],
      data: _subjects.map<List<String>>((s) {
        final score = _getSelectedScore(s)?.toString() ?? '-';
        final totalMarks = s['total_marks'] ?? 100;
        final scoreValue = _getSelectedScore(s) ?? 0;
        final grade = _calculateGradeFromScore(scoreValue, totalMarks);
        final remarks = _getRemarksFromGrade(grade);
        return [
          s['subject_name'] ?? 'Unknown',
          score,
          grade,
          remarks
        ];
      }).toList(),
      border: pw.TableBorder.all(color: PdfColors.blue700),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
      cellStyle: const pw.TextStyle(fontSize: 11),
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.center,
        2: pw.Alignment.center,
        3: pw.Alignment.centerLeft,
      },
    );
  }

  void _showErrorSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showSuccessSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: kNavy,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIceWhite,
      appBar: AppBar(
        backgroundColor: kNavy,
        title: const Text('Report Card', style: TextStyle(color: kWhite)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: kWhite),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: kWhite),
            onPressed: _fetchReport,
          ),
          if (_subjects.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.download, color: kWhite),
              onPressed: _generatePdf,
              tooltip: 'Download PDF',
            ),
        ],
      ),
      body: Column(
        children: [
          _buildSelectorRow(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: kAzure))
                : _errorMessage != null
                ? _buildError()
                : _subjects.isEmpty
                ? const Center(child: Text('No data available'))
                : _buildReportContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectorRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: kNavy,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Term:', style: TextStyle(color: kWhite)),
              const SizedBox(width: 4),
              DropdownButton<int>(
                value: _selectedTerm,
                dropdownColor: kNavy,
                style: const TextStyle(color: kWhite),
                items: [1, 2, 3].map((t) {
                  return DropdownMenuItem(value: t, child: Text('Term $t'));
                }).toList(),
                onChanged: (val) {
                  if (val != null && val != _selectedTerm) {
                    setState(() => _selectedTerm = val);
                    _fetchReport();
                  }
                },
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Year:', style: TextStyle(color: kWhite)),
              const SizedBox(width: 4),
              DropdownButton<int>(
                value: _selectedYear,
                dropdownColor: kNavy,
                style: const TextStyle(color: kWhite),
                items: [2024, 2025, 2026, 2027].map((y) {
                  return DropdownMenuItem(value: y, child: Text(y.toString()));
                }).toList(),
                onChanged: (val) {
                  if (val != null && val != _selectedYear) {
                    setState(() => _selectedYear = val);
                    _fetchReport();
                  }
                },
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('View:', style: TextStyle(color: kWhite)),
              const SizedBox(width: 4),
              DropdownButton<String>(
                value: _selectedExamType,
                dropdownColor: kNavy,
                style: const TextStyle(color: kWhite),
                items: const [
                  DropdownMenuItem(value: 'test1', child: Text('Test 1')),
                  DropdownMenuItem(value: 'test2', child: Text('Test 2')),
                  DropdownMenuItem(value: 'exam', child: Text('Exam')),
                  DropdownMenuItem(value: 'final', child: Text('Final')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedExamType = val);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: Colors.red[300]),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: kNavy, fontSize: 16),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _fetchReport,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: kNavy,
                foregroundColor: kWhite,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeaderInfo(),
          const SizedBox(height: 24),
          const Text(
            'SUBJECT SCORES',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: kAzure,
            ),
          ),
          const SizedBox(height: 8),
          if (_selectedExamType == 'final')
            _buildFullTable()
          else
            _buildSimpleTable(),
          const SizedBox(height: 24),
          _buildFooterInfo(),
        ],
      ),
    );
  }

  Widget _buildHeaderInfo() {
    final username = _learnerInfo?['name'] ?? widget.user?['username'] ?? 'Unknown';
    final regNumber = _learnerInfo?['reg_number'] ?? widget.user?['regNumber'] ?? 'N/A';
    final className = _learnerInfo?['class_name'] ?? 'Unknown Class';
    final position = _headerInfo?['position'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: kAzure, width: 4)),
        boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.1), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$className - Term $_selectedTerm, $_selectedYear',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 8),
          Text('Student: $username ($regNumber)'),
          if (position != null) Text('Position: $position'),
        ],
      ),
    );
  }

  // Full table for Final view with Average, Grade, and Remarks
  Widget _buildFullTable() {
    return Container(
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.1), blurRadius: 10)],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          columnWidths: const {
            0: FixedColumnWidth(120),
            1: FixedColumnWidth(60),
            2: FixedColumnWidth(60),
            3: FixedColumnWidth(60),
            4: FixedColumnWidth(70),
            5: FixedColumnWidth(60),
            6: FixedColumnWidth(100),
          },
          border: TableBorder.all(color: kAzure),
          children: [
            const TableRow(
              decoration: BoxDecoration(color: kNavy),
              children: [
                _TableHeaderCell('Subject'),
                _TableHeaderCell('Test 1'),
                _TableHeaderCell('Test 2'),
                _TableHeaderCell('Exam'),
                _TableHeaderCell('Average'),
                _TableHeaderCell('Grade'),
                _TableHeaderCell('Remarks'),
              ],
            ),
            ..._subjects.map((s) {
              final test1 = s['test1_score'] as int?;
              final test2 = s['test2_score'] as int?;
              final exam = s['exam_score'] as int?;
              final totalMarks = s['total_marks'] ?? 100;
              final avg = _calculateRoundedAverage(test1, test2, exam);

              // Calculate grade based on average
              final grade = _calculateGradeFromAverage(avg, totalMarks);
              // Calculate remarks based on grade
              final remarks = _getRemarksFromGrade(grade);

              return TableRow(
                children: [
                  _TableDataCell(s['subject_name'] ?? 'Unknown'),
                  _TableDataCell(test1?.toString() ?? '-'),
                  _TableDataCell(test2?.toString() ?? '-'),
                  _TableDataCell(exam?.toString() ?? '-'),
                  _TableDataCell(avg.toString()),
                  _TableDataCell(grade, isGrade: true),
                  _TableDataCell(remarks, isRemarks: true),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  // Simple table for Test 1/Test 2/Exam
  Widget _buildSimpleTable() {
    String scoreTitle;
    switch (_selectedExamType) {
      case 'test1':
        scoreTitle = 'Test 1';
        break;
      case 'test2':
        scoreTitle = 'Test 2';
        break;
      case 'exam':
        scoreTitle = 'Exam';
        break;
      default:
        scoreTitle = 'Score';
    }

    return Container(
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.1), blurRadius: 10)],
      ),
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(3),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
          3: FlexColumnWidth(2),
        },
        border: TableBorder.all(color: kAzure),
        children: [
          TableRow(
            decoration: const BoxDecoration(color: kNavy),
            children: [
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Subject', style: TextStyle(color: kWhite, fontWeight: FontWeight.bold)),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(scoreTitle, style: const TextStyle(color: kWhite, fontWeight: FontWeight.bold)),
              ),
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Grade', style: TextStyle(color: kWhite, fontWeight: FontWeight.bold)),
              ),
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Remarks', style: TextStyle(color: kWhite, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          ..._subjects.map((s) {
            final score = _getSelectedScore(s);
            final totalMarks = s['total_marks'] ?? 100;
            final grade = _calculateGradeFromScore(score, totalMarks);
            final remarks = _getRemarksFromGrade(grade);
            return TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(s['subject_name'] ?? 'Unknown'),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(score?.toString() ?? '-', textAlign: TextAlign.center),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(grade,
                    style: TextStyle(
                      color: _getGradeColor(grade),
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(remarks,
                    style: TextStyle(
                      color: _getRemarksColor(remarks),
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildFooterInfo() {
    final attendanceDays = _headerInfo?['attendance_days'];
    final totalDays = _headerInfo?['total_days'];
    final attendancePercentage = _headerInfo?['attendance_percentage'];
    final conduct = _headerInfo?['conduct'] ?? '';
    final comment = _headerInfo?['teacher_comment'] ?? '';
    final passFail = _headerInfo?['pass_fail_status'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: kAzure, width: 4)),
        boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.1), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (attendanceDays != null && totalDays != null)
            Text('Attendance: $attendanceDays/$totalDays days (${attendancePercentage ?? 0}%)'),
          if (conduct.isNotEmpty) Text('Conduct: $conduct'),
          if (comment.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Comment: $comment'),
            ),
          if (passFail != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Result: $passFail',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: passFail == 'PASS' ? Colors.green : Colors.red,
                  )),
            ),
        ],
      ),
    );
  }
}

class _TableHeaderCell extends StatelessWidget {
  final String text;
  const _TableHeaderCell(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Text(
        text,
        style: const TextStyle(
          color: kWhite,
          fontWeight: FontWeight.bold,
          fontSize: 13,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

// Table data cell with proper color coding
class _TableDataCell extends StatelessWidget {
  final String text;
  final bool isGrade;
  final bool isRemarks;

  const _TableDataCell(this.text, {this.isGrade = false, this.isRemarks = false});

  Color _getColor() {
    if (isRemarks) {
      if (text == 'Excellent') return Colors.purple;
      if (text == 'Very Good') return Colors.blue;
      if (text == 'Good') return Colors.green;
      if (text == 'Pass') return Colors.orange;
      if (text == 'Fail') return Colors.red;
    }
    if (isGrade) {
      if (text == 'A') return Colors.purple;
      if (text == 'B') return Colors.blue;
      if (text == 'C') return Colors.green;
      if (text == 'D') return Colors.orange;
      if (text == 'F') return Colors.red;
    }
    return Colors.black87;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: (isGrade || isRemarks) ? FontWeight.w600 : FontWeight.normal,
          color: _getColor(),
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}