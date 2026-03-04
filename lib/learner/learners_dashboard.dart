import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:printing/printing.dart';
import '../../services/pdf_service.dart';
import 'report_card_screen.dart';
import '../../config.dart';

// Strict Professional Palette
const Color kNavy = Color(0xFF1A237E);
const Color kAzure = Color(0xFF00B0FF);
const Color kWhite = Colors.white;
const Color kIceWhite = Color(0xFFF4F7FA);
const Color kSuccess = Color(0xFF00C853);
const Color kError = Color(0xFFD50000);
const Color kWarning = Color(0xFFFFA000);

class LearnerDashboard extends StatefulWidget {
  final Map<String, dynamic> user;
  const LearnerDashboard({super.key, required this.user});

  @override
  State<LearnerDashboard> createState() => _LearnerDashboardState();
}

class _LearnerDashboardState extends State<LearnerDashboard> {
  String _todayStatus = "Loading...";
  String _markedBy = "";
  int _attendancePercentage = 0;
  int _absences = 0;
  int _presentDays = 0;
  int _totalDays = 0; // Added total days
  bool _isLoadingStats = true;
  bool _isLoadingToday = true;

  List<Map<String, dynamic>> _latestSubjects = [];
  Map<String, dynamic>? _reportData;
  Map<String, dynamic> _reportHeader = {};
  Map<String, dynamic> _learnerInfo = {};
  bool _isLoadingReport = false;
  String _selectedTest = 'Test1';

  // Announcements
  List<dynamic> _announcements = [];
  bool _isLoadingAnnouncements = false;

  final String baseUrl = Config.apiBaseUrl;
  final _storage = const FlutterSecureStorage();

  // Current term/year
  int _currentTerm = 1;
  int _currentYear = DateTime.now().year;

  @override
  void initState() {
    super.initState();
    _testConnection();
    _refreshAllData();
  }

  Future<void> _testConnection() async {
    try {
      final token = await _storage.read(key: 'jwt');
      print('Token exists: ${token != null}');

      final response = await http.get(
        Uri.parse('$baseUrl/api/test'),
      );
      print('API test: ${response.statusCode}');
      if (response.statusCode == 200) {
        print('✅ Backend connection successful');
      } else {
        print('❌ Backend connection failed');
      }
    } catch (e) {
      print('Connection test failed: $e');
    }
  }

  Future<void> _refreshAllData() async {
    await Future.wait([
      _fetchAttendanceStats(),
      _fetchTodayAttendance(),
      _fetchLatestReport(),
      _fetchAnnouncements(),
    ]);
  }

  String _getFormattedDate() {
    final now = DateTime.now();
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${now.day} ${months[now.month - 1]} ${now.year}';
  }

  // FIXED: Added term and year parameters to attendance stats
  Future<void> _fetchAttendanceStats() async {
    setState(() => _isLoadingStats = true);
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('$baseUrl/api/learner/attendance-stats?term=$_currentTerm&year=$_currentYear'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _attendancePercentage = data['percentage'] ?? 0;
          _absences = data['absences'] ?? 0;
          _presentDays = data['present'] ?? 0;
          _totalDays = data['total'] ?? 0;
        });
        print('Attendance stats: $_presentDays present, $_absences absent out of $_totalDays total');
      } else {
        print('Failed to fetch attendance stats: ${response.statusCode}');
      }
    } catch (e) {
      print('Error fetching stats: $e');
    } finally {
      if (mounted) setState(() => _isLoadingStats = false);
    }
  }

  Future<void> _fetchTodayAttendance() async {
    setState(() => _isLoadingToday = true);
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('$baseUrl/api/learner/attendance/today'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _todayStatus = data['status'] ?? 'Not Marked';
          _markedBy = data['teacher_name'] ?? '';
        });
        print('Today attendance: $_todayStatus by $_markedBy');
      } else {
        setState(() {
          _todayStatus = 'Not Marked';
          _markedBy = '';
        });
      }
    } catch (e) {
      print('Error fetching today attendance: $e');
      setState(() {
        _todayStatus = 'Offline';
        _markedBy = '';
      });
    } finally {
      if (mounted) setState(() => _isLoadingToday = false);
    }
  }

  Future<void> _fetchLatestReport() async {
    setState(() => _isLoadingReport = true);
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('$baseUrl/api/learner/my-report?term=$_currentTerm&year=$_currentYear'),
        headers: {'Authorization': 'Bearer $token'},
      );

      print('Report response status: ${response.statusCode}');
      print('Report response body: ${response.body}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> result = json.decode(response.body);

        if (result['success'] == true) {
          final Map<String, dynamic> data = result['data'];

          final Map<String, dynamic> learner = data['learner'] ?? {};
          final Map<String, dynamic> header = data['header'] ?? {};
          final List<dynamic> subjects = data['subjects'] ?? [];

          setState(() {
            _reportData = data;
            _learnerInfo = {
              'name': learner['name'] ?? widget.user['username'] ?? 'Unknown',
              'username': learner['name'] ?? widget.user['username'] ?? 'Unknown',
              'class_name': learner['class_name'] ?? widget.user['class_name'] ?? 'Unknown',
              'reg_number': learner['reg_number'] ?? widget.user['regNumber'] ?? 'N/A',
              'class_id': learner['class_id'] ?? widget.user['class_id'],
            };
            _reportHeader = header;
            _latestSubjects = List<Map<String, dynamic>>.from(subjects);
          });

          print('Report loaded: ${_latestSubjects.length} subjects');
        } else {
          print('Report fetch unsuccessful: ${result['message']}');
          setState(() {
            _latestSubjects = [];
            _reportData = null;
            _learnerInfo = {};
            _reportHeader = {};
          });
        }
      } else if (response.statusCode == 404) {
        print('No report found for term $_currentTerm, $_currentYear');
        setState(() {
          _latestSubjects = [];
          _reportData = null;
          _learnerInfo = {};
          _reportHeader = {};
        });
      } else {
        print('Failed to fetch report: ${response.statusCode}');
        setState(() {
          _latestSubjects = [];
          _reportData = null;
        });
      }
    } catch (e) {
      print('Error fetching report: $e');
      setState(() {
        _latestSubjects = [];
        _reportData = null;
      });
    } finally {
      if (mounted) setState(() => _isLoadingReport = false);
    }
  }

  Future<void> _fetchAnnouncements() async {
    setState(() => _isLoadingAnnouncements = true);
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('$baseUrl/api/learner/announcements'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        setState(() {
          _announcements = data['announcements'] ?? [];
        });
        print('Loaded ${_announcements.length} announcements');
      } else {
        print('Failed to fetch announcements: ${response.statusCode}');
      }
    } catch (e) {
      print('Error fetching announcements: $e');
    } finally {
      setState(() => _isLoadingAnnouncements = false);
    }
  }

  // ============== GRADE CALCULATION METHODS ==============
  String _calculateGradeFromScore(int score, int totalMarks) {
    if (totalMarks <= 0) return 'N/A';
    double percentage = (score / totalMarks) * 100;
    if (percentage >= 85) return 'A';
    if (percentage >= 75) return 'B';
    if (percentage >= 65) return 'C';
    if (percentage >= 40) return 'D';
    return 'F';
  }

  String _getRemarksFromScore(int score, int totalMarks) {
    if (totalMarks <= 0) return 'N/A';
    double percentage = (score / totalMarks) * 100;
    if (percentage >= 85) return 'Excellent';
    if (percentage >= 75) return 'Very Good';
    if (percentage >= 65) return 'Good';
    if (percentage >= 40) return 'Pass';
    return 'Fail';
  }

  String _calculateGradeFromAverage(double average, int totalMarks) {
    if (totalMarks <= 0) return 'N/A';
    double percentage = (average / totalMarks) * 100;
    if (percentage >= 85) return 'A';
    if (percentage >= 75) return 'B';
    if (percentage >= 65) return 'C';
    if (percentage >= 40) return 'D';
    return 'F';
  }

  String _getRemarksFromAverage(double average, int totalMarks) {
    if (totalMarks <= 0) return 'N/A';
    double percentage = (average / totalMarks) * 100;
    if (percentage >= 85) return 'Excellent';
    if (percentage >= 75) return 'Very Good';
    if (percentage >= 65) return 'Good';
    if (percentage >= 40) return 'Pass';
    return 'Fail';
  }

  // ============== COLOR METHODS ==============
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

  // ============== PDF GENERATION ==============
  void _downloadCurrentView() async {
    if (_latestSubjects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No data to download'), backgroundColor: Colors.orange),
      );
      return;
    }

    try {
      final pdfBytes = await PdfService.generatePdfBytes(
        learnerName: _learnerInfo['name'] ?? widget.user['username'] ?? 'Learner',
        className: _learnerInfo['class_name'] ?? widget.user['class_name'] ?? 'Class',
        regNumber: _learnerInfo['reg_number'] ?? widget.user['regNumber'] ?? 'N/A',
        subjects: _latestSubjects,
        term: _currentTerm.toString(),
        year: _currentYear.toString(),
        enrollmentNumber: _reportData?['enrollment_number'],
        position: _reportHeader['position']?.toString(),
        attendanceDays: _reportHeader['attendance_days'],
        conduct: _reportHeader['conduct'],
        teacherComment: _reportHeader['teacher_comment'],
        passFailStatus: _reportHeader['pass_fail_status'],
      );

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (context) => Dialog(
          child: SizedBox(
            width: MediaQuery.of(context).size.width * 0.9,
            height: MediaQuery.of(context).size.height * 0.9,
            child: PdfPreview(
              build: (format) => pdfBytes,
              allowPrinting: true,
              allowSharing: true,
            ),
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF generation failed: $e'), backgroundColor: Colors.red),
      );
    }
  }

  double get attendanceProgress => _attendancePercentage / 100;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIceWhite,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildSliverHeader(),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeader(title: "Today's Status", trailing: _refreshButton()),
                  const SizedBox(height: 12),
                  _buildTodayCard(),
                  const SizedBox(height: 32),

                  _SectionHeader(title: "Attendance Overview", trailing: _termSelector()),
                  const SizedBox(height: 12),
                  _buildStatsRow(),
                  const SizedBox(height: 32),

                  _SectionHeader(
                    title: "Quick Results",
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildTestSelector(),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.download_rounded, color: kAzure, size: 22),
                          onPressed: _downloadCurrentView,
                          tooltip: 'Download current view',
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.arrow_forward_ios_rounded, color: kAzure, size: 20),
                          onPressed: () => _navigateToReport(context),
                          tooltip: 'View Full Report',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildAcademicPreview(),
                  const SizedBox(height: 32),

                  _SectionHeader(title: "Notices", trailing: _buildAnnouncementRefreshButton()),
                  const SizedBox(height: 12),
                  _buildAnnouncements(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTestSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: kAzure.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kAzure.withValues(alpha: 0.3)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedTest,
          isDense: true,
          icon: const Icon(Icons.arrow_drop_down, color: kAzure, size: 20),
          items: const [
            DropdownMenuItem(value: 'Test1', child: Text('Test 1', style: TextStyle(fontSize: 12))),
            DropdownMenuItem(value: 'Test2', child: Text('Test 2', style: TextStyle(fontSize: 12))),
            DropdownMenuItem(value: 'Exam', child: Text('Exam', style: TextStyle(fontSize: 12))),
            DropdownMenuItem(value: 'Final', child: Text('Final', style: TextStyle(fontSize: 12))),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _selectedTest = val);
          },
        ),
      ),
    );
  }

  Widget _termSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: kAzure.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kAzure.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left, color: kAzure, size: 18),
            onPressed: () {
              if (_currentTerm > 1) {
                setState(() => _currentTerm--);
                _fetchLatestReport();
                _fetchAttendanceStats(); // Also refresh attendance when term changes
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          Text(
            'Term $_currentTerm',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kNavy),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right, color: kAzure, size: 18),
            onPressed: () {
              if (_currentTerm < 3) {
                setState(() => _currentTerm++);
                _fetchLatestReport();
                _fetchAttendanceStats(); // Also refresh attendance when term changes
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildSliverHeader() {
    String displayName = _learnerInfo['name'] ??
        _learnerInfo['username'] ??
        widget.user['username'] ??
        'Learner';

    return SliverAppBar(
      leading: Container(),
      expandedHeight: 200,
      pinned: true,
      backgroundColor: kNavy,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            color: kNavy,
            gradient: LinearGradient(
              colors: [kNavy, Color(0xFF0D1240)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 80, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("STUDENT PORTAL", style: TextStyle(color: kAzure, letterSpacing: 2, fontSize: 11, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Text(displayName,
                    style: const TextStyle(color: kWhite, fontSize: 26, fontWeight: FontWeight.bold)),
                const Spacer(),
                _buildHeaderChip(),
              ],
            ),
          ),
        ),
      ),
      actions: [
        IconButton(
          onPressed: () => _logout(context),
          icon: const Icon(Icons.power_settings_new_rounded, color: kWhite),
        )
      ],
    );
  }

  Widget _buildHeaderChip() {
    String className = _learnerInfo['class_name'] ??
        widget.user['class_name'] ??
        "Class ${widget.user['class_id']}";

    String regNumber = _learnerInfo['reg_number'] ??
        widget.user['regNumber'] ??
        'N/A';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: kWhite.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kWhite.withValues(alpha: 0.15)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.badge_rounded, color: kAzure, size: 16),
          const SizedBox(width: 8),
          Text(className,
              style: const TextStyle(color: kWhite, fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(width: 12),
          Text("|", style: TextStyle(color: kWhite.withValues(alpha: 0.3))),
          const SizedBox(width: 12),
          Text(regNumber,
              style: TextStyle(color: kWhite.withValues(alpha: 0.7), fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildTodayCard() {
    bool isPresent = _todayStatus.toLowerCase() == 'present';
    bool isAbsent = _todayStatus.toLowerCase() == 'absent';
    Color statusColor = isPresent ? kSuccess : (isAbsent ? kError : Colors.amber);
    String displayStatus = _todayStatus.toUpperCase();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kNavy.withValues(alpha: 0.05)),
        boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.03), blurRadius: 15, offset: const Offset(0, 5))],
      ),
      child: Row(
        children: [
          _statusIndicator(isPresent: isPresent, isAbsent: isAbsent),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(displayStatus,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: statusColor)),
                const SizedBox(height: 4),
                Text(_markedBy.isNotEmpty ? "Verified by $_markedBy" : "Awaiting registration",
                    style: TextStyle(color: Colors.blueGrey.shade400, fontSize: 12, fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                Text(
                  "Date: ${_getFormattedDate()}",
                  style: TextStyle(color: Colors.blueGrey.shade300, fontSize: 11, fontWeight: FontWeight.w400),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusIndicator({required bool isPresent, required bool isAbsent}) {
    Color color = isPresent ? kSuccess : (isAbsent ? kError : Colors.amber);
    IconData icon = isPresent ? Icons.check_circle_rounded : (isAbsent ? Icons.cancel_rounded : Icons.hourglass_empty_rounded);
    return Container(
      height: 50, width: 50,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
      child: Icon(icon, color: color, size: 28),
    );
  }

  // FIXED: Updated stats row to show total days
  Widget _buildStatsRow() {
    if (_isLoadingStats) return const Center(child: CircularProgressIndicator(color: kAzure));

    return Column(
      children: [
        _statCard(
          title: "ATTENDANCE RATE",
          value: "$_attendancePercentage%",
          subtitle: "Term $_currentTerm Progress",
          isProgress: true,
          fullWidth: true,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _statCard(
                title: "DAYS PRESENT",
                value: "$_presentDays",
                subtitle: _totalDays > 0 ? "Out of $_totalDays days" : "Total Marked",
                cardColor: kSuccess.withValues(alpha: 0.05),
                valueColor: kSuccess,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _statCard(
                title: "DAYS ABSENT",
                value: "$_absences",
                subtitle: "Missed Classes",
                cardColor: kError.withValues(alpha: 0.05),
                valueColor: kError,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _statCard({
    required String title,
    required String value,
    required String subtitle,
    bool isProgress = false,
    bool fullWidth = false,
    Color? cardColor,
    Color valueColor = kNavy,
  }) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor ?? kWhite,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.03), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: kNavy.withValues(alpha: 0.5), fontWeight: FontWeight.w800, fontSize: 10, letterSpacing: 1)),
          const SizedBox(height: 16),
          Row(
            children: [
              if (isProgress) ...[
                SizedBox(
                  height: 35, width: 35,
                  child: CircularProgressIndicator(
                      value: attendanceProgress,
                      strokeWidth: 6,
                      backgroundColor: kAzure.withValues(alpha: 0.1),
                      color: kAzure
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: valueColor)),
            ],
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: TextStyle(color: Colors.blueGrey.shade300, fontSize: 11)),
        ],
      ),
    );
  }

  // Academic preview with beautiful azure borders and proper formatting
  Widget _buildAcademicPreview() {
    if (_isLoadingReport) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(20),
        child: CircularProgressIndicator(color: kAzure),
      ));
    }
    if (_latestSubjects.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(30),
        decoration: BoxDecoration(
          color: kWhite,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.03), blurRadius: 10)],
        ),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.assignment_late, size: 40, color: kNavy.withValues(alpha: 0.3)),
              const SizedBox(height: 16),
              Text(
                "No results available for Term $_currentTerm, $_currentYear",
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.blueGrey, fontSize: 14),
              ),
              if (_reportHeader.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  "Status: ${_reportHeader['pass_fail_status'] ?? 'PENDING'}",
                  style: TextStyle(
                    color: _reportHeader['pass_fail_status'] == 'PASS' ? kSuccess : Colors.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final displaySubjects = _latestSubjects.take(5).toList();

    return Container(
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kAzure, width: 2),
        boxShadow: [
          BoxShadow(
            color: kAzure.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            // Table Header with Azure background
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
              decoration: BoxDecoration(
                color: kAzure,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  topRight: Radius.circular(14),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      'SUBJECT',
                      style: const TextStyle(
                        color: kWhite,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      _getScoreHeader(),
                      style: const TextStyle(
                        color: kWhite,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'GRADE',
                      style: const TextStyle(
                        color: kWhite,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'REMARKS',
                      style: const TextStyle(
                        color: kWhite,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),

            // Table Rows
            ...displaySubjects.asMap().entries.map((entry) {
              final int index = entry.key;
              final subject = entry.value;

              int test1 = subject['test1_score'] ?? 0;
              int test2 = subject['test2_score'] ?? 0;
              int exam = subject['exam_score'] ?? 0;
              int totalMarks = subject['total_marks'] ?? 100;

              double average = (test1 + test2 + exam) / 3.0;

              String gradeDisplay;
              String remarksDisplay;
              String scoreDisplay;

              if (_selectedTest == 'Test1') {
                scoreDisplay = test1.toString();
                gradeDisplay = _calculateGradeFromScore(test1, totalMarks);
                remarksDisplay = _getRemarksFromScore(test1, totalMarks);
              } else if (_selectedTest == 'Test2') {
                scoreDisplay = test2.toString();
                gradeDisplay = _calculateGradeFromScore(test2, totalMarks);
                remarksDisplay = _getRemarksFromScore(test2, totalMarks);
              } else if (_selectedTest == 'Exam') {
                scoreDisplay = exam.toString();
                gradeDisplay = _calculateGradeFromScore(exam, totalMarks);
                remarksDisplay = _getRemarksFromScore(exam, totalMarks);
              } else {
                scoreDisplay = average.toStringAsFixed(1);
                gradeDisplay = _calculateGradeFromAverage(average, totalMarks);
                remarksDisplay = _getRemarksFromAverage(average, totalMarks);
              }

              return Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: index < displaySubjects.length - 1
                        ? BorderSide(color: kAzure.withValues(alpha: 0.3), width: 1)
                        : BorderSide.none,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                  child: Row(
                    children: [
                      // Subject name
                      Expanded(
                        flex: 3,
                        child: Text(
                          subject['subject_name'] ?? 'Unknown',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: kNavy,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),

                      // Score
                      Expanded(
                        flex: 2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          decoration: BoxDecoration(
                            color: kAzure.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: kAzure.withValues(alpha: 0.2), width: 1),
                          ),
                          child: Text(
                            scoreDisplay,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: kNavy,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),

                      // Grade with color
                      Expanded(
                        flex: 2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _getGradeColor(gradeDisplay).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _getGradeColor(gradeDisplay).withValues(alpha: 0.3),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            gradeDisplay,
                            style: TextStyle(
                              color: _getGradeColor(gradeDisplay),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),

                      // Remarks with color
                      Expanded(
                        flex: 3,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _getRemarksColor(remarksDisplay).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _getRemarksColor(remarksDisplay).withValues(alpha: 0.3),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            remarksDisplay,
                            style: TextStyle(
                              fontSize: 13,
                              color: _getRemarksColor(remarksDisplay),
                              fontWeight: FontWeight.w600,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  // Helper method to get score header text
  String _getScoreHeader() {
    switch (_selectedTest) {
      case 'Test1':
        return 'TEST 1';
      case 'Test2':
        return 'TEST 2';
      case 'Exam':
        return 'EXAM';
      case 'Final':
        return 'AVG';
      default:
        return 'SCORE';
    }
  }

  Widget _buildAnnouncements() {
    if (_isLoadingAnnouncements) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(8.0),
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: kAzure),
          ),
        ),
      );
    }

    if (_announcements.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: kAzure.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kAzure.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded, color: kAzure, size: 24),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'No Announcements',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Check back later for updates',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: _announcements.take(3).map((ann) {
        Color priorityColor;
        IconData priorityIcon;
        String priorityText;

        switch (ann['priority']) {
          case 'high':
            priorityColor = kError;
            priorityIcon = Icons.priority_high;
            priorityText = 'HIGH';
            break;
          case 'low':
            priorityColor = kSuccess;
            priorityIcon = Icons.low_priority;
            priorityText = 'LOW';
            break;
          default:
            priorityColor = kAzure;
            priorityIcon = Icons.campaign;
            priorityText = 'NORMAL';
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kWhite,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: priorityColor.withValues(alpha: 0.3)),
            boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.03), blurRadius: 10)],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: priorityColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(priorityIcon, color: priorityColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ann['title'] ?? 'Announcement',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: priorityColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            priorityText,
                            style: TextStyle(
                              color: priorityColor,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ann['content'] ?? '',
                      style: const TextStyle(fontSize: 13),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.person_outline, size: 12, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(
                          ann['teacher_name'] ?? 'Teacher',
                          style: const TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.access_time, size: 12, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(
                          _formatDate(ann['created_at']),
                          style: const TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  // Helper method to format date
  String _formatDate(String? dateStr) {
    if (dateStr == null) return '';
    try {
      final date = DateTime.parse(dateStr).toLocal();
      final now = DateTime.now();
      final difference = now.difference(date);

      if (difference.inDays > 0) {
        return '${difference.inDays}d ago';
      } else if (difference.inHours > 0) {
        return '${difference.inHours}h ago';
      } else if (difference.inMinutes > 0) {
        return '${difference.inMinutes}m ago';
      } else {
        return 'Just now';
      }
    } catch (e) {
      return dateStr;
    }
  }

  // Refresh button for announcements
  Widget _buildAnnouncementRefreshButton() {
    return IconButton(
      icon: const Icon(Icons.refresh, color: kAzure, size: 18),
      onPressed: _fetchAnnouncements,
      tooltip: 'Refresh announcements',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
    );
  }

  Widget _refreshButton() => IconButton(
      onPressed: _refreshAllData,
      icon: const Icon(Icons.sync_rounded, color: kAzure, size: 22)
  );

  Widget _textButton(String label, VoidCallback onTap) => TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: Size.zero,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label, style: const TextStyle(color: kAzure, fontWeight: FontWeight.w900, fontSize: 13))
  );

  void _navigateToReport(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ReportCardScreen(
          user: widget.user,
          initialTerm: _currentTerm,
          initialYear: _currentYear,
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    await const FlutterSecureStorage().delete(key: 'jwt');
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/learner-login');
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const _SectionHeader({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title.toUpperCase(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: kNavy, letterSpacing: 1.5)),
        if (trailing != null) trailing!,
      ],
    );
  }
}