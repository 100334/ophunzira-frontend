import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// --- Theme Palette ---
const Color kNavy = Color(0xFF1A237E);      // Deep Navy
const Color kAzure = Color(0xFF00B0FF);      // Bright Azure
const Color kWhite = Colors.white;
const Color kIceWhite = Color(0xFFF4F7FA);   // Light background
const Color kSuccess = Color(0xFF00C853);    // Green for success messages

class TeacherFillReportScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  final Map<String, dynamic>? learner;
  final int? term;
  final int? year;

  const TeacherFillReportScreen({
    super.key,
    required this.user,
    this.learner,
    this.term,
    this.year,
  });

  @override
  State<TeacherFillReportScreen> createState() => _TeacherFillReportScreenState();
}

class _TeacherFillReportScreenState extends State<TeacherFillReportScreen> {
  final _storage = const FlutterSecureStorage();
  // For emulator: 'http://10.0.2.2:5000'
  // For physical device: Use your computer's local IP
  final String baseUrl = 'http://192.168.1.196:5000';

  bool _isLoading = false;
  bool _isFetchingAttendance = false;
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _learners = [];
  List<Map<String, dynamic>> _subjects = [];

  int? _selectedClassId;
  int? _selectedLearnerId;
  late int _term;
  late int _year;

  String _selectedTestType = 'Test1'; // Test1, Test2, Exam

  // Overall status selection - dropdown value
  String? _selectedOverallStatus;
  final List<String> _overallStatusOptions = ['PASS', 'FAIL'];

  // Report header controllers
  final _attendanceController = TextEditingController();
  final _positionController = TextEditingController();
  final _overallRemarksController = TextEditingController();

  // Subject data maps
  final Map<int, TextEditingController> _test1ScoreCtrls = {};
  final Map<int, TextEditingController> _test2ScoreCtrls = {};
  final Map<int, TextEditingController> _examScoreCtrls = {};

  @override
  void initState() {
    super.initState();
    _term = widget.term ?? 1;
    _year = widget.year ?? DateTime.now().year;
    _selectedClassId = widget.learner?['class_id'];
    _selectedLearnerId = widget.learner?['id'];

    print('=' * 50);
    print('TeacherFillReportScreen initialized');
    print('Term: $_term, Year: $_year');
    print('Selected Class ID: $_selectedClassId');
    print('Selected Learner ID: $_selectedLearnerId');
    print('User role: ${widget.user['role']}');
    print('User ID: ${widget.user['id']}');
    print('=' * 50);

    _diagnoseConnection();
    _initializeData();
  }

  @override
  void dispose() {
    _attendanceController.dispose();
    _positionController.dispose();
    _overallRemarksController.dispose();
    _disposeMappedControllers(_test1ScoreCtrls);
    _disposeMappedControllers(_test2ScoreCtrls);
    _disposeMappedControllers(_examScoreCtrls);
    super.dispose();
  }

  void _disposeMappedControllers(Map<int, TextEditingController> map) {
    for (var controller in map.values) {
      controller.dispose();
    }
  }

  // ==================== DIAGNOSTIC METHODS ====================
  Future<void> _diagnoseConnection() async {
    print('=== CONNECTION DIAGNOSIS ===');
    try {
      // Test basic connection
      final testResp = await http.get(
        Uri.parse('$baseUrl/api/test'),
      ).timeout(const Duration(seconds: 5));
      print('Test endpoint: ${testResp.statusCode}');

      if (testResp.statusCode == 200) {
        print('✓ Backend is reachable');
        final data = json.decode(testResp.body);
        print('Response: $data');
      }

      // Test classes endpoint without auth
      final testClassesResp = await http.get(
        Uri.parse('$baseUrl/api/test-classes'),
      ).timeout(const Duration(seconds: 5));

      if (testClassesResp.statusCode == 200) {
        final data = json.decode(testClassesResp.body);
        print('✓ Database connected');
        print('Classes in DB: ${data['count']}');
        print('Classes: ${data['classes']}');
      } else {
        print('✗ Database connection failed: ${testClassesResp.statusCode}');
      }
    } catch (e) {
      print('✗ Connection failed: $e');
      print('Please check:');
      print('1. Backend server is running on port 5000');
      print('2. IP address $baseUrl is correct');
      print('3. No firewall blocking the connection');
    }
    print('=============================');
  }

  // ==================== API METHODS ====================
  Future<void> _initializeData() async {
    await _fetchClasses();
    if (_selectedClassId != null) {
      await _fetchSubjects();
      await _fetchLearners();
      if (_selectedLearnerId != null) {
        await _fetchReportCard();
        await _fetchAttendance();
      }
    }
  }

  Future<void> _fetchClasses() async {
    print('=== FETCHING CLASSES ===');
    try {
      final token = await _storage.read(key: 'jwt');
      print('Token retrieved: ${token != null ? 'Yes (length: ${token.length})' : 'No'}');

      if (token == null) {
        print('ERROR: No token found');
        _showSnackBar("Authentication required");
        return;
      }

      final url = '$baseUrl/api/classes';
      print('Making request to: $url');

      final resp = await http.get(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      print('Response status code: ${resp.statusCode}');
      print('Response body: ${resp.body}');

      if (resp.statusCode == 200) {
        final List<dynamic> data = json.decode(resp.body);
        print('Found ${data.length} classes');

        setState(() {
          _classes = List<Map<String, dynamic>>.from(data);
        });

        if (data.isEmpty) {
          print('No classes found for this user');
          _showSnackBar("No classes assigned to you", isError: false);
        }
      } else {
        print('ERROR: Failed to load classes. Status: ${resp.statusCode}');
        _showSnackBar("Failed to load classes: ${resp.statusCode}");
      }
    } catch (e) {
      print('EXCEPTION in _fetchClasses: $e');
      _showSnackBar("Error fetching classes: $e");
    }
    print('========================');
  }

  Future<void> _fetchSubjects() async {
    if (_selectedClassId == null) {
      print('Cannot fetch subjects: No class selected');
      return;
    }

    print('=== FETCHING SUBJECTS for class $_selectedClassId ===');
    print('User role: ${widget.user['role']}');

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        print('No token found for subjects fetch');
        _showSnackBar("Authentication required");
        return;
      }

      // Clear existing subject data before fetching new ones
      setState(() {
        _subjects = [];
        _test1ScoreCtrls.clear();
        _test2ScoreCtrls.clear();
        _examScoreCtrls.clear();
      });

      // Use the correct endpoint with /api prefix
      final endpoint = '$baseUrl/api/teacher/subjects/$_selectedClassId';
      print('Trying endpoint: $endpoint');

      try {
        final resp = await http.get(
          Uri.parse(endpoint),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        ).timeout(const Duration(seconds: 5));

        print('  Status: ${resp.statusCode}');

        if (resp.statusCode == 200) {
          final List data = json.decode(resp.body);
          print('Found ${data.length} subjects');

          if (data.isEmpty) {
            print('WARNING: No subjects returned from API');
            _showSnackBar("No subjects found for this class. Please add subjects first.", isError: false);
          }

          setState(() {
            _subjects = data.map((e) {
              print('Subject data: $e');
              return {
                'id': e['id'],
                'name': e['name'] ?? 'Unknown',
                'total_marks': e['total_marks'] ?? 100,
              };
            }).toList();
            _prepareControllers();
          });
        } else {
          print('ERROR: Failed with status ${resp.statusCode}');
          _showSnackBar("Could not load subjects. Status: ${resp.statusCode}");
        }
      } catch (e) {
        print('  ✗ Error: $e');
        _showSnackBar("Error fetching subjects: $e");
      }
    } catch (e) {
      print('Error in _fetchSubjects: $e');
      _showSnackBar("Error fetching subjects: $e");
    }
    print('===========================');
  }

  void _prepareControllers() {
    print('Preparing controllers for ${_subjects.length} subjects');
    for (var s in _subjects) {
      int id = s['id'];
      _test1ScoreCtrls.putIfAbsent(id, () => TextEditingController(text: '0'));
      _test2ScoreCtrls.putIfAbsent(id, () => TextEditingController(text: '0'));
      _examScoreCtrls.putIfAbsent(id, () => TextEditingController(text: '0'));
    }
  }

  Future<void> _fetchLearners() async {
    if (_selectedClassId == null) {
      print('Cannot fetch learners: No class selected');
      return;
    }

    print('=== FETCHING LEARNERS for class $_selectedClassId ===');
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        print('No token found for learners fetch');
        return;
      }

      final url = '$baseUrl/api/teacher/learners/$_selectedClassId';
      print('Making request to: $url');

      final resp = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      print('Learners response status: ${resp.statusCode}');

      if (resp.statusCode == 200) {
        final List<dynamic> data = json.decode(resp.body);
        print('Found ${data.length} learners');

        // Get the list of learner IDs from the response
        final List<int> learnerIds = data.map((e) => e['id'] as int).toList();

        setState(() {
          _learners = List<Map<String, dynamic>>.from(data);

          // Check if the currently selected learner ID exists in the new list
          if (_selectedLearnerId != null && !learnerIds.contains(_selectedLearnerId)) {
            print('Selected learner $_selectedLearnerId not found in class, resetting');
            _selectedLearnerId = null;
            _subjects = []; // Clear subjects since no learner selected
            _test1ScoreCtrls.clear();
            _test2ScoreCtrls.clear();
            _examScoreCtrls.clear();
          }
        });

        if (data.isEmpty) {
          print('No learners found in this class');
          _showSnackBar("No learners in this class", isError: false);
        }
      } else {
        print('Failed to load learners: ${resp.statusCode}');
        _showSnackBar("Failed to load learners");
      }
    } catch (e) {
      print('Error fetching learners: $e');
      _showSnackBar("Error fetching learners");
    }
    print('============================');
  }

  // Fetch report card with correct endpoint
  Future<void> _fetchReportCard() async {
    if (_selectedLearnerId == null) {
      print('Cannot fetch report card: No learner selected');
      return;
    }

    print('=== FETCHING REPORT CARD for learner $_selectedLearnerId ===');
    setState(() => _isLoading = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        print('No token found for report card fetch');
        setState(() => _isLoading = false);
        return;
      }

      // Added /api prefix
      final url = '$baseUrl/api/teacher/report-card/$_selectedLearnerId?term=$_term&year=$_year';
      print('Making request to: $url');

      final resp = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      print('Report card response status: ${resp.statusCode}');

      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);

        // Your server returns data with 'header' and 'subjects' structure
        final header = data['header'] ?? {};
        final subjects = data['subjects'] as List? ?? [];

        print('Report header: $header');
        print('Found ${subjects.length} subjects with results');

        setState(() {
          _overallRemarksController.text = header['teacher_comment'] ?? header['conduct'] ?? '';
          _positionController.text = header['position']?.toString() ?? '';

          // Handle PENDING status from API
          String? apiStatus = header['pass_fail_status'];
          if (apiStatus == 'PENDING' || apiStatus == null) {
            _selectedOverallStatus = null; // Set to null for new reports
          } else {
            _selectedOverallStatus = apiStatus;
          }

          for (var s in subjects) {
            int sid = s['template_id'];
            if (_test1ScoreCtrls.containsKey(sid)) {
              _test1ScoreCtrls[sid]?.text = s['test1_score']?.toString() ?? '0';
              _test2ScoreCtrls[sid]?.text = s['test2_score']?.toString() ?? '0';
              _examScoreCtrls[sid]?.text = s['exam_score']?.toString() ?? '0';
            }
          }
        });
      } else if (resp.statusCode == 404) {
        print('No existing report card found - will create new one');
        setState(() {
          _selectedOverallStatus = null; // Reset status for new report
        });
      } else {
        print('Failed to load report card: ${resp.statusCode}');
        _showSnackBar("Failed to load report card data");
      }
    } catch (e) {
      print('Error loading report: $e');
      _showSnackBar("Error loading report");
    } finally {
      setState(() => _isLoading = false);
    }
    print('===============================');
  }

  // Fetch attendance with correct endpoint
  Future<void> _fetchAttendance() async {
    if (_selectedLearnerId == null) {
      print('Cannot fetch attendance: No learner selected');
      return;
    }

    print('=== FETCHING ATTENDANCE for learner $_selectedLearnerId ===');
    setState(() => _isFetchingAttendance = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        print('No token found for attendance fetch');
        setState(() => _isFetchingAttendance = false);
        return;
      }

      // Added /api prefix
      final url = '$baseUrl/api/attendance/count/$_selectedLearnerId?term=$_term&year=$_year';
      print('Making request to: $url');

      final resp = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      print('Attendance response status: ${resp.statusCode}');

      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        // Your server returns both 'attendance_days' and 'count' fields
        final attendance = data['attendance_days'] ?? data['count'] ?? 0;
        print('Attendance days: $attendance');

        setState(() {
          _attendanceController.text = attendance.toString();
        });
      } else {
        print('Failed to fetch attendance, defaulting to 0');
        setState(() => _attendanceController.text = '0');
      }
    } catch (e) {
      print('Error fetching attendance: $e');
      setState(() => _attendanceController.text = '0');
    } finally {
      setState(() => _isFetchingAttendance = false);
    }
    print('===============================');
  }

  // FIXED: Calculate average for final grade
  double _calculateAverage(int test1, int test2, int exam) {
    return (test1 + test2 + exam) / 3.0;
  }

  // FIXED: Grade based on average percentage
  String _getGradeFromAverage(double average, int totalMarks) {
    if (totalMarks <= 0) return 'N/A';
    double percentage = (average / totalMarks) * 100;
    if (percentage >= 85) return 'A';
    if (percentage >= 75) return 'B';
    if (percentage >= 65) return 'C';
    if (percentage >= 40) return 'D';
    return 'F';
  }

  // FIXED: Save report with correct calculations
  Future<void> _saveReport() async {
    print('=== SAVING REPORT ===');

    // Validate selections
    if (_selectedLearnerId == null) {
      print('ERROR: No learner selected');
      _showSnackBar("Please select a learner");
      return;
    }

    if (_subjects.isEmpty) {
      print('ERROR: No subjects available');
      _showSnackBar("No subjects available for this class");
      return;
    }

    // Validate overall status is selected and not PENDING
    if (_selectedOverallStatus == null) {
      print('ERROR: No overall status selected');
      _showSnackBar("Please select overall status (PASS/FAIL)");
      return;
    }

    setState(() => _isLoading = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        print('ERROR: No token found');
        _showSnackBar("Session expired. Please login again.");
        setState(() => _isLoading = false);
        return;
      }

      // Build subject data safely - using correct field names from your server
      final subjectData = _subjects.map((s) {
        int id = s['id'];
        int totalMarks = s['total_marks'] ?? 100;

        int test1Score = _test1ScoreCtrls.containsKey(id)
            ? int.tryParse(_test1ScoreCtrls[id]!.text) ?? 0
            : 0;
        int test2Score = _test2ScoreCtrls.containsKey(id)
            ? int.tryParse(_test2ScoreCtrls[id]!.text) ?? 0
            : 0;
        int examScore = _examScoreCtrls.containsKey(id)
            ? int.tryParse(_examScoreCtrls[id]!.text) ?? 0
            : 0;

        // Calculate average for final grade
        double average = _calculateAverage(test1Score, test2Score, examScore);
        String grade = _getGradeFromAverage(average, totalMarks);

        // Calculate marks_scored as sum for backward compatibility
        int marksScored = test1Score + test2Score + examScore;

        print('Subject ${s['name']}: Test1=$test1Score, Test2=$test2Score, Exam=$examScore');
        print('  Average: ${average.toStringAsFixed(1)}, Grade: $grade');

        return {
          'template_id': id,
          'test1_score': test1Score,
          'test2_score': test2Score,
          'exam_score': examScore,
          'marks_scored': marksScored, // Keep for backward compatibility
          'grade': grade, // Send the calculated grade
          'remarks': _getRemarksFromAverage(average, totalMarks),
        };
      }).toList();

      // Parse attendance and position
      int attendanceDays = int.tryParse(_attendanceController.text) ?? 0;
      int position = int.tryParse(_positionController.text) ?? 0;

      // Using the correct structure expected by your server
      final requestBody = {
        'header': {  // Your server expects a 'header' object
          'attendance_days': attendanceDays,
          'teacher_comment': _overallRemarksController.text,
          'conduct': _overallRemarksController.text,
          'position': position,
          'pass_fail_status': _selectedOverallStatus,
        },
        'subjects': subjectData,
      };

      // Added /api prefix to the endpoint
      final url = '$baseUrl/api/teacher/report-card/$_selectedLearnerId?term=$_term&year=$_year';
      print('Saving report to: $url');
      print('Request body: ${json.encode(requestBody)}');

      // Make API call
      final response = await http.put(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(requestBody),
      ).timeout(const Duration(seconds: 15));

      print('Save response status: ${response.statusCode}');
      print('Save response body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        print('Report saved successfully');
        _showSnackBar("Report Saved Successfully", isError: false);
        Navigator.pop(context, true);
      } else {
        String errorMessage = "Save failed";
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? response.body;
        } catch (_) {
          errorMessage = "Server error: ${response.statusCode}";
        }
        print('Save failed: $errorMessage');
        _showSnackBar(errorMessage);
      }
    } catch (e) {
      print('Exception during save: $e');
      if (e.toString().contains('Timeout')) {
        _showSnackBar("Request timed out. Check your connection.");
      } else if (e.toString().contains('SocketException')) {
        _showSnackBar("Network error. Check if server is running.");
      } else {
        _showSnackBar("Error: $e");
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
    print('===================');
  }

  // FIXED: Grade based on average for display in table
  String _getGrade(int test1, int test2, int exam, int totalMarks) {
    double average = (test1 + test2 + exam) / 3.0;
    return _getGradeFromAverage(average, totalMarks);
  }

  // FIXED: Remarks based on average
  String _getRemarksFromAverage(double average, int totalMarks) {
    if (totalMarks <= 0) return 'N/A';
    double percentage = (average / totalMarks) * 100;
    if (percentage >= 85) return 'Excellent';
    if (percentage >= 75) return 'Very Good';
    if (percentage >= 65) return 'Good';
    if (percentage >= 40) return 'Average';
    return 'Fail';
  }

  // FIXED: Get remarks for display
  String _getRemarks(int test1, int test2, int exam, int totalMarks) {
    double average = (test1 + test2 + exam) / 3.0;
    return _getRemarksFromAverage(average, totalMarks);
  }

  void _showSnackBar(String msg, {bool isError = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red : kSuccess,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ==================== UI HELPERS ====================
  InputDecoration _inputStyle(String label, IconData icon, {bool isDense = false}) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: kNavy.withOpacity(0.7), fontWeight: FontWeight.w500),
      prefixIcon: Icon(icon, color: kAzure, size: isDense ? 18 : 20),
      filled: true,
      fillColor: kWhite,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.withOpacity(0.2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kAzure, width: 2),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: isDense ? 12 : 14),
      isDense: isDense,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIceWhite,
      appBar: AppBar(
        backgroundColor: kNavy,
        elevation: 0,
        title: const Text(
          "Grade Academic Report",
          style: TextStyle(color: kWhite, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        iconTheme: const IconThemeData(color: kWhite),
      ),
      body: Column(
        children: [
          _buildSelectionHeader(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: kAzure))
                : _selectedLearnerId == null
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.school, size: 64, color: kNavy.withOpacity(0.3)),
                  const SizedBox(height: 16),
                  Text(
                    "Please select a student",
                    style: TextStyle(color: kNavy, fontSize: 16),
                  ),
                ],
              ),
            )
                : _buildMainForm(),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      decoration: BoxDecoration(
        color: kNavy,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Term $_term, $_year',
            style: TextStyle(color: kWhite.withOpacity(0.9), fontSize: 14),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _buildClassDropdown()),
              const SizedBox(width: 12),
              Expanded(child: _buildLearnerDropdown()),
            ],
          ),
        ],
      ),
    );
  }

  // Fixed class dropdown with value validation
  Widget _buildClassDropdown() {
    // Check if the current selected class ID exists in the classes list
    bool valueExists = _classes.any((c) => c['id'] == _selectedClassId);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: kWhite.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kWhite.withOpacity(0.1)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isExpanded: true,
          dropdownColor: kNavy,
          value: valueExists ? _selectedClassId : null,
          hint: Text(
            _selectedClassId != null && !valueExists
                ? 'Class not found'
                : 'Select Class',
            style: TextStyle(color: kWhite.withOpacity(0.7)),
          ),
          style: const TextStyle(color: kWhite, fontWeight: FontWeight.w500),
          icon: Icon(Icons.arrow_drop_down, color: kWhite.withOpacity(0.7)),
          items: _classes.isEmpty
              ? [
            DropdownMenuItem<int>(
              value: null,
              child: Text(
                'No classes available',
                style: TextStyle(color: kWhite.withOpacity(0.5)),
              ),
            )
          ]
              : _classes.map((c) {
            return DropdownMenuItem<int>(
              value: c['id'],
              child: Text(
                c['name'] ?? 'Unknown',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: kWhite),
              ),
            );
          }).toList(),
          onChanged: (val) {
            setState(() {
              _selectedClassId = val;
              _selectedLearnerId = null;
              _subjects = [];
              _learners = [];
              _test1ScoreCtrls.clear();
              _test2ScoreCtrls.clear();
              _examScoreCtrls.clear();
            });
            if (val != null) {
              _fetchSubjects();
              _fetchLearners();
            }
          },
        ),
      ),
    );
  }

  // Fixed learner dropdown with value validation
  Widget _buildLearnerDropdown() {
    // Check if the current selected learner ID exists in the learners list
    bool valueExists = _learners.any((l) => l['id'] == _selectedLearnerId);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: kWhite.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kWhite.withOpacity(0.1)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isExpanded: true,
          dropdownColor: kNavy,
          value: valueExists ? _selectedLearnerId : null,
          hint: Text(
            _selectedLearnerId != null && !valueExists
                ? 'Learner not found'
                : 'Select Learner',
            style: TextStyle(color: kWhite.withOpacity(0.7)),
          ),
          style: const TextStyle(color: kWhite, fontWeight: FontWeight.w500),
          icon: Icon(Icons.arrow_drop_down, color: kWhite.withOpacity(0.7)),
          items: _learners.isEmpty
              ? [
            DropdownMenuItem<int>(
              value: null,
              child: Text(
                'No learners available',
                style: TextStyle(color: kWhite.withOpacity(0.5)),
              ),
            )
          ]
              : _learners.map((l) {
            return DropdownMenuItem<int>(
              value: l['id'],
              child: Text(
                l['username'] ?? 'Unknown',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: kWhite),
              ),
            );
          }).toList(),
          onChanged: (val) {
            setState(() {
              _selectedLearnerId = val;
            });
            if (val != null) {
              _fetchReportCard();
              _fetchAttendance();
            }
          },
        ),
      ),
    );
  }

  Widget _buildMainForm() {
    return RefreshIndicator(
      onRefresh: () async {
        await _fetchReportCard();
        await _fetchAttendance();
      },
      color: kAzure,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeaderCard(),
          const SizedBox(height: 24),
          _buildTestSelector(),
          const SizedBox(height: 16),
          _buildTable(),
          const SizedBox(height: 24),
          _buildOverallStatusDropdown(),
          const SizedBox(height: 16),
          _buildOverallRemarksField(),
          const SizedBox(height: 16),
          _buildSubmitButton(),
        ],
      ),
    );
  }

  Widget _buildHeaderCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: _isFetchingAttendance
                  ? const Center(child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: kAzure)))
                  : TextField(
                controller: _attendanceController,
                readOnly: true,
                decoration: _inputStyle("Attendance (Days)", Icons.event_available).copyWith(
                  hintText: 'Auto-fetched',
                  fillColor: Colors.grey.shade100,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _positionController,
                keyboardType: TextInputType.number,
                decoration: _inputStyle("Rank/Position", Icons.leaderboard),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'Test1', label: Text('Test 1'), icon: Icon(Icons.looks_one)),
          ButtonSegment(value: 'Test2', label: Text('Test 2'), icon: Icon(Icons.looks_two)),
          ButtonSegment(value: 'Exam', label: Text('Exam'), icon: Icon(Icons.assignment)),
        ],
        selected: {_selectedTestType},
        onSelectionChanged: (Set<String> newSelection) {
          setState(() => _selectedTestType = newSelection.first);
        },
        style: ButtonStyle(
          backgroundColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return kAzure;
            }
            return Colors.grey.shade200;
          }),
          foregroundColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return kWhite;
            }
            return kNavy;
          }),
        ),
      ),
    );
  }

  // FIXED dropdown with proper PENDING handling
  Widget _buildOverallStatusDropdown() {
    // Determine if we have a valid selection (PASS or FAIL)
    bool hasValidSelection = _selectedOverallStatus == 'PASS' || _selectedOverallStatus == 'FAIL';

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Overall Status *',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: kNavy,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border.all(
                  color: !hasValidSelection
                      ? Colors.red.withOpacity(0.5)
                      : kAzure.withOpacity(0.5),
                  width: 1,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  // Only set value if it's a valid option (PASS or FAIL)
                  value: hasValidSelection ? _selectedOverallStatus : null,
                  hint: Text(
                    _selectedOverallStatus == 'PENDING'
                        ? '⚠️ Current: PENDING - Please select'
                        : 'Select PASS or FAIL',
                    style: TextStyle(
                      color: !hasValidSelection
                          ? (_selectedOverallStatus == 'PENDING'
                          ? Colors.orange.shade700
                          : Colors.red.withOpacity(0.7))
                          : Colors.grey.shade600,
                      fontSize: 14,
                      fontWeight: _selectedOverallStatus == 'PENDING'
                          ? FontWeight.w500
                          : FontWeight.normal,
                    ),
                  ),
                  icon: Icon(
                    Icons.arrow_drop_down,
                    color: !hasValidSelection
                        ? (_selectedOverallStatus == 'PENDING'
                        ? Colors.orange
                        : Colors.red)
                        : kAzure,
                  ),
                  items: _overallStatusOptions.map((String status) {
                    return DropdownMenuItem<String>(
                      value: status,
                      child: Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: status == 'PASS' ? kSuccess : Colors.red,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            status,
                            style: TextStyle(
                              color: status == 'PASS' ? kSuccess : Colors.red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (String? newValue) {
                    setState(() {
                      _selectedOverallStatus = newValue;
                    });
                  },
                ),
              ),
            ),
            if (!hasValidSelection) ...[
              const SizedBox(height: 4),
              Text(
                _selectedOverallStatus == 'PENDING'
                    ? '⚠️ Previous status was PENDING - please select PASS or FAIL'
                    : 'Required: Please select overall status',
                style: TextStyle(
                  fontSize: 12,
                  color: _selectedOverallStatus == 'PENDING'
                      ? Colors.orange.shade700
                      : Colors.red.shade700,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // FIXED: Table with correct average-based grade for Final view
  Widget _buildTable() {
    if (_subjects.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          border: Border.all(color: kAzure, width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.info_outline, size: 48, color: kNavy.withOpacity(0.3)),
              const SizedBox(height: 16),
              Text(
                'No subjects available for this class',
                style: TextStyle(color: kNavy, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(
                'Please add subjects in admin panel',
                style: TextStyle(color: kNavy.withOpacity(0.7), fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: kAzure, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Column(
          children: [
            // Header with columns
            Container(
              color: kAzure,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: Row(
                children: [
                  _buildHeaderCell('Subject', flex: 3),
                  _buildHeaderCell('Marks', flex: 2),
                  _buildHeaderCell('Grade', flex: 1),
                  _buildHeaderCell('Remarks', flex: 3),
                  _buildHeaderCell('', flex: 1), // Edit button column
                ],
              ),
            ),
            // Rows
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _subjects.length,
              separatorBuilder: (_, __) => Divider(color: kAzure.withOpacity(0.3), height: 1),
              itemBuilder: (context, index) {
                final subject = _subjects[index];
                return _buildSubjectRow(subject);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCell(String label, {int flex = 1}) {
    return Expanded(
      flex: flex,
      child: Text(
        label,
        style: const TextStyle(color: kWhite, fontWeight: FontWeight.bold, fontSize: 13),
        textAlign: TextAlign.center,
      ),
    );
  }

  // FIXED: Subject row with correct average-based grade for Final
  Widget _buildSubjectRow(Map<String, dynamic> subject) {
    final id = subject['id'];
    final totalMarks = subject['total_marks'];

    // Get scores from controllers
    int test1Score = int.tryParse(_test1ScoreCtrls[id]?.text ?? '0') ?? 0;
    int test2Score = int.tryParse(_test2ScoreCtrls[id]?.text ?? '0') ?? 0;
    int examScore = int.tryParse(_examScoreCtrls[id]?.text ?? '0') ?? 0;

    // Calculate average for final grade
    double average = (test1Score + test2Score + examScore) / 3.0;

    // Determine what to display based on selected test type
    String marksDisplay;
    String grade;
    String remarks;

    if (_selectedTestType == 'Test1') {
      marksDisplay = '$test1Score / $totalMarks';
      grade = _getGradeFromAverage(test1Score.toDouble(), totalMarks);
      remarks = _getRemarksFromAverage(test1Score.toDouble(), totalMarks);
    } else if (_selectedTestType == 'Test2') {
      marksDisplay = '$test2Score / $totalMarks';
      grade = _getGradeFromAverage(test2Score.toDouble(), totalMarks);
      remarks = _getRemarksFromAverage(test2Score.toDouble(), totalMarks);
    } else if (_selectedTestType == 'Exam') {
      marksDisplay = '$examScore / $totalMarks';
      grade = _getGradeFromAverage(examScore.toDouble(), totalMarks);
      remarks = _getRemarksFromAverage(examScore.toDouble(), totalMarks);
    } else {
      // Final - show average and grade based on average
      marksDisplay = '${average.toStringAsFixed(1)} / $totalMarks';
      grade = _getGradeFromAverage(average, totalMarks);
      remarks = _getRemarksFromAverage(average, totalMarks);
    }

    // Color coding for remarks
    Color remarksColor;
    if (remarks == 'Excellent') {
      remarksColor = Colors.purple;
    } else if (remarks == 'Very Good') {
      remarksColor = Colors.blue;
    } else if (remarks == 'Good') {
      remarksColor = Colors.green;
    } else if (remarks == 'Average') {
      remarksColor = Colors.orange;
    } else {
      remarksColor = Colors.red;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Row(
        children: [
          // Subject name
          Expanded(
            flex: 3,
            child: Text(
              subject['name'],
              style: const TextStyle(fontWeight: FontWeight.w500, color: kNavy),
            ),
          ),

          // Marks
          Expanded(
            flex: 2,
            child: Text(
              marksDisplay,
              style: const TextStyle(fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ),

          // Grade
          Expanded(
            flex: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: grade == 'F' ? Colors.red.withOpacity(0.1) : kAzure.withOpacity(0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                grade,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: grade == 'F' ? Colors.red : kAzure,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),

          // Remarks
          Expanded(
            flex: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: remarksColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                remarks,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: remarksColor,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),

          // Edit button
          Expanded(
            flex: 1,
            child: IconButton(
              icon: const Icon(Icons.edit, color: kAzure, size: 22),
              onPressed: () => _openEditDialog(subject),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ),
        ],
      ),
    );
  }

  // FIXED: Edit dialog with average-based preview
  void _openEditDialog(Map<String, dynamic> subject) {
    final id = subject['id'];
    final totalMarks = subject['total_marks'];

    // Get current scores
    int currentTest1 = int.tryParse(_test1ScoreCtrls[id]?.text ?? '0') ?? 0;
    int currentTest2 = int.tryParse(_test2ScoreCtrls[id]?.text ?? '0') ?? 0;
    int currentExam = int.tryParse(_examScoreCtrls[id]?.text ?? '0') ?? 0;

    // Determine which score to edit
    TextEditingController scoreCtrl;
    String testLabel;
    int currentScore;

    if (_selectedTestType == 'Test1') {
      scoreCtrl = _test1ScoreCtrls[id]!;
      testLabel = 'Test 1';
      currentScore = currentTest1;
    } else if (_selectedTestType == 'Test2') {
      scoreCtrl = _test2ScoreCtrls[id]!;
      testLabel = 'Test 2';
      currentScore = currentTest2;
    } else {
      scoreCtrl = _examScoreCtrls[id]!;
      testLabel = 'Exam';
      currentScore = currentExam;
    }

    String tempScore = scoreCtrl.text;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            int editedScore = int.tryParse(tempScore) ?? currentScore;

            // Calculate potential final grade based on all scores
            int potentialTest1 = _selectedTestType == 'Test1' ? editedScore : currentTest1;
            int potentialTest2 = _selectedTestType == 'Test2' ? editedScore : currentTest2;
            int potentialExam = _selectedTestType == 'Exam' ? editedScore : currentExam;

            double potentialAverage = (potentialTest1 + potentialTest2 + potentialExam) / 3.0;
            String potentialGrade = _getGradeFromAverage(potentialAverage, totalMarks);
            String potentialRemarks = _getRemarksFromAverage(potentialAverage, totalMarks);

            Color remarksColor;
            if (potentialRemarks == 'Excellent') {
              remarksColor = Colors.purple;
            } else if (potentialRemarks == 'Very Good') {
              remarksColor = Colors.blue;
            } else if (potentialRemarks == 'Good') {
              remarksColor = Colors.green;
            } else if (potentialRemarks == 'Average') {
              remarksColor = Colors.orange;
            } else {
              remarksColor = Colors.red;
            }

            return Dialog(
              backgroundColor: Colors.transparent,
              child: Container(
                width: MediaQuery.of(context).size.width * 0.85,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kIceWhite,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kAzure.withOpacity(0.3), width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: kNavy.withOpacity(0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                      decoration: BoxDecoration(
                        color: kNavy,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.edit_note, color: kAzure, size: 18),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              subject['name'],
                              style: const TextStyle(
                                color: kWhite,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: kAzure,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              testLabel,
                              style: const TextStyle(
                                color: kNavy,
                                fontWeight: FontWeight.bold,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Score Input
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: kWhite,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: kAzure.withOpacity(0.2)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: TextEditingController(text: tempScore)
                                ..selection = TextSelection.fromPosition(TextPosition(offset: tempScore.length)),
                              keyboardType: TextInputType.number,
                              style: const TextStyle(color: kNavy, fontWeight: FontWeight.bold, fontSize: 14),
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                hintText: 'Enter score',
                                hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  borderSide: BorderSide(color: kAzure),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  borderSide: const BorderSide(color: kAzure, width: 2),
                                ),
                              ),
                              onChanged: (val) {
                                tempScore = val;
                                setDialogState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            decoration: BoxDecoration(
                              color: kNavy,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '/$totalMarks',
                              style: const TextStyle(
                                color: kWhite,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Show current scores
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: kNavy.withOpacity(0.03),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildScoreChip('Test 1', potentialTest1, _selectedTestType == 'Test1'),
                          _buildScoreChip('Test 2', potentialTest2, _selectedTestType == 'Test2'),
                          _buildScoreChip('Exam', potentialExam, _selectedTestType == 'Exam'),
                        ],
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Grade and Remarks Preview based on average
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: kNavy.withOpacity(0.03),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: potentialGrade == 'F' ? Colors.red : kAzure,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          // Grade Circle
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: potentialGrade == 'F' ? Colors.red : kAzure,
                            ),
                            child: Center(
                              child: Text(
                                potentialGrade,
                                style: const TextStyle(
                                  color: kWhite,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Remarks
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  potentialRemarks,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: remarksColor,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Average: ${potentialAverage.toStringAsFixed(1)}/${totalMarks} (${((potentialAverage / totalMarks) * 100).toStringAsFixed(1)}%)',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Legend for remarks ranges
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: kIceWhite,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'Final Grade Guide (based on average):',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: kNavy,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              _buildLegendItem('85%+', 'A - Excellent', Colors.purple),
                              _buildLegendItem('75-84%', 'B - Very Good', Colors.blue),
                              _buildLegendItem('65-74%', 'C - Good', Colors.green),
                              _buildLegendItem('40-64%', 'D - Average', Colors.orange),
                              _buildLegendItem('<40%', 'F - Fail', Colors.red),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.grey.shade700,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              minimumSize: const Size(0, 32),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                                side: BorderSide(color: Colors.grey.shade300),
                              ),
                            ),
                            child: const Text(
                              "CANCEL",
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kAzure,
                              foregroundColor: kNavy,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              minimumSize: const Size(0, 32),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                              elevation: 1,
                            ),
                            onPressed: () {
                              setState(() {
                                scoreCtrl.text = tempScore;
                              });
                              Navigator.pop(dialogContext);
                            },
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.save, size: 14),
                                SizedBox(width: 4),
                                Text(
                                  "SAVE",
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Helper method to build score chips
  Widget _buildScoreChip(String label, int score, bool isEditing) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isEditing ? kAzure.withOpacity(0.2) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isEditing ? kAzure : Colors.grey.shade300,
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            score.toString(),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isEditing ? kAzure : kNavy,
              fontSize: 12,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 8,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  // Helper method to build legend items
  Widget _buildLegendItem(String range, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '$range: $label',
            style: TextStyle(
              fontSize: 9,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverallRemarksField() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: TextField(
          controller: _overallRemarksController,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Overall Teacher Remarks',
            hintText: 'Enter overall comments...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            prefixIcon: const Icon(Icons.comment, color: kAzure),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    bool hasValidSelection = _selectedOverallStatus == 'PASS' || _selectedOverallStatus == 'FAIL';

    return Column(
      children: [
        if (!hasValidSelection)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _selectedOverallStatus == 'PENDING'
                  ? Colors.orange.shade50
                  : Colors.red.shade50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _selectedOverallStatus == 'PENDING'
                    ? Colors.orange.shade200
                    : Colors.red.shade200,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _selectedOverallStatus == 'PENDING'
                      ? Icons.warning_amber
                      : Icons.warning,
                  size: 16,
                  color: _selectedOverallStatus == 'PENDING'
                      ? Colors.orange.shade700
                      : Colors.red.shade700,
                ),
                const SizedBox(width: 4),
                Text(
                  _selectedOverallStatus == 'PENDING'
                      ? 'Previous status was PENDING - please select PASS or FAIL'
                      : 'Please select PASS/FAIL status',
                  style: TextStyle(
                    color: _selectedOverallStatus == 'PENDING'
                        ? Colors.orange.shade700
                        : Colors.red.shade700,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ElevatedButton(
          onPressed: _isLoading ? null : _saveReport,
          style: ElevatedButton.styleFrom(
            backgroundColor: kAzure,
            foregroundColor: kNavy,
            minimumSize: const Size(double.infinity, 50),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            elevation: 3,
          ),
          child: _isLoading
              ? const CircularProgressIndicator(color: kNavy)
              : const Text(
            "SUBMIT SCHOOL REPORT",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
      ],
    );
  }
}