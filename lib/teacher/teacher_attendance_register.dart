import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config.dart';

// --- Theme Palette ---
const Color darkBlue = Color(0xFF1A237E);
const Color azure = Color(0xFF00B0FF);
const Color iceWhite = Color(0xFFF8FAFC);
const Color white = Color(0xFFFFFFFF);
const Color kSuccess = Color(0xFF00C853);

class TeacherAttendanceScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const TeacherAttendanceScreen({super.key, required this.user});

  @override
  State<TeacherAttendanceScreen> createState() => _TeacherAttendanceScreenState();
}

class _TeacherAttendanceScreenState extends State<TeacherAttendanceScreen> {
  final _storage = const FlutterSecureStorage();
  final String baseUrl = Config.apiBaseUrl;

  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _learners = [];
  Map<int, bool> _attendanceStatus = {};
  Map<int, Map<String, int>> _attendanceStats = {};

  int? _selectedClassId;
  DateTime _selectedDate = DateTime.now();
  bool _isLoading = false;
  bool _isFetchingClasses = false;
  bool _isSaving = false;
  String? _error;

  // Term management
  int _currentTerm = 1;
  int _currentYear = DateTime.now().year;
  int _totalDaysInTerm = 30;
  bool _isEditingTotalDays = false;
  final TextEditingController _totalDaysController = TextEditingController();
  bool _isLoadingTermSettings = false;

  // Track unsaved changes
  bool _hasUnsavedChanges = false;

  @override
  void initState() {
    super.initState();
    _fetchClasses();
  }

  // ==================== API METHODS ====================

  Future<void> _fetchClasses() async {
    setState(() {
      _isFetchingClasses = true;
      _error = null;
    });

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        setState(() {
          _error = "Authentication required";
          _isFetchingClasses = false;
        });
        return;
      }

      final response = await http.get(
        Uri.parse('$baseUrl/api/classes'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);

        // Filter out duplicates
        final seenIds = <int>{};
        final uniqueClasses = <Map<String, dynamic>>[];

        for (var item in data) {
          final id = item['id'] as int;
          if (!seenIds.contains(id)) {
            seenIds.add(id);
            uniqueClasses.add(Map<String, dynamic>.from(item));
          }
        }

        setState(() {
          _classes = uniqueClasses;
          _isFetchingClasses = false;
        });
      } else {
        setState(() {
          _error = "Failed to load classes: ${response.statusCode}";
          _isFetchingClasses = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = "Connection error";
        _isFetchingClasses = false;
      });
    }
  }

  Future<void> _loadTermSettings() async {
    if (_selectedClassId == null) return;

    setState(() => _isLoadingTermSettings = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('$baseUrl/api/term-settings?class_id=$_selectedClassId&term=$_currentTerm&year=$_currentYear'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          setState(() {
            _totalDaysInTerm = data['total_days'] ?? 30;
            _totalDaysController.text = _totalDaysInTerm.toString();
          });
        }
      } else if (response.statusCode == 404) {
        setState(() {
          _totalDaysInTerm = 30;
          _totalDaysController.text = '30';
        });
      }
    } catch (e) {
      print('Error loading term settings: $e');
    } finally {
      setState(() => _isLoadingTermSettings = false);
    }
  }

  Future<void> _fetchLearners() async {
    if (_selectedClassId == null) return;

    setState(() {
      _isLoading = true;
      _learners = [];
      _attendanceStatus.clear();
      _attendanceStats.clear();
      _hasUnsavedChanges = false;
      _error = null;
    });

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) throw Exception("No token");

      final response = await http.get(
        Uri.parse('$baseUrl/api/teacher/learners/$_selectedClassId'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        final List<Map<String, dynamic>> learners =
        data.map((e) => Map<String, dynamic>.from(e)).toList();

        setState(() {
          _learners = learners;
          _isLoading = false;
        });

        await _loadTermSettings();
        await Future.wait([
          _fetchTodayAttendance(),
          _fetchAttendanceStats(),
        ]);
      } else {
        setState(() {
          _error = "Failed to load learners";
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = "Error loading learners";
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchTodayAttendance() async {
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      final today = _selectedDate.toIso8601String().split('T')[0];

      for (var learner in _learners) {
        final id = learner['id'];

        final response = await http.get(
          Uri.parse('$baseUrl/api/learner/attendance/today/$id?date=$today'),
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 5));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (mounted) {
            setState(() {
              _attendanceStatus[id] = data['status'] == 'present';
            });
          }
        } else {
          if (mounted) {
            setState(() {
              _attendanceStatus[id] = false;
            });
          }
        }
      }
    } catch (e) {
      print('Error fetching today\'s attendance: $e');
      for (var learner in _learners) {
        if (mounted) {
          setState(() {
            _attendanceStatus[learner['id']] = false;
          });
        }
      }
    }
  }

  Future<void> _fetchAttendanceStats() async {
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      for (var learner in _learners) {
        final id = learner['id'];

        final presentResponse = await http.get(
          Uri.parse('$baseUrl/api/attendance/count/$id?term=$_currentTerm&year=$_currentYear'),
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 5));

        if (presentResponse.statusCode == 200) {
          final presentData = json.decode(presentResponse.body);

          int presentCount = 0;
          if (presentData['count'] is int) {
            presentCount = presentData['count'] as int;
          } else if (presentData['count'] is double) {
            presentCount = (presentData['count'] as double).toInt();
          } else if (presentData['count'] is String) {
            presentCount = int.tryParse(presentData['count']) ?? 0;
          }

          int absentCount = _totalDaysInTerm - presentCount;
          if (absentCount < 0) absentCount = 0;

          if (mounted) {
            setState(() {
              _attendanceStats[id] = {
                'present': presentCount,
                'absent': absentCount,
                'total': _totalDaysInTerm,
              };
            });
          }
        }
      }
    } catch (e) {
      print('Error fetching attendance stats: $e');
    }
  }

  Future<void> _saveTotalDays() async {
    if (_selectedClassId == null) {
      _showSnackBar("Please select a class first");
      return;
    }

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        _showSnackBar("Authentication required");
        return;
      }

      final response = await http.post(
        Uri.parse('$baseUrl/api/term-settings'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'class_id': _selectedClassId,
          'term': _currentTerm,
          'year': _currentYear,
          'total_days': _totalDaysInTerm,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        _showSnackBar("Term settings saved", isError: false);
        await _loadTermSettings();
        await _fetchAttendanceStats();
      } else {
        String errorMessage = "Failed to save term settings";
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? errorMessage;
        } catch (_) {}
        _showSnackBar(errorMessage);
      }
    } catch (e) {
      print('Error saving term settings: $e');
      _showSnackBar("Network error: $e");
    }
  }

  void _toggleAttendance(int learnerId) {
    setState(() {
      final newStatus = !(_attendanceStatus[learnerId] ?? false);
      _attendanceStatus[learnerId] = newStatus;
      _hasUnsavedChanges = true;

      if (_attendanceStats.containsKey(learnerId)) {
        final currentStats = _attendanceStats[learnerId]!;
        final oldStatus = !newStatus;

        if (oldStatus) {
          currentStats['present'] = currentStats['present']! - 1;
          currentStats['absent'] = currentStats['absent']! + 1;
        } else {
          currentStats['present'] = currentStats['present']! + 1;
          currentStats['absent'] = currentStats['absent']! - 1;
        }

        if (currentStats['present']! < 0) currentStats['present'] = 0;
        if (currentStats['absent']! < 0) currentStats['absent'] = 0;

        _attendanceStats[learnerId] = currentStats;
      }
    });
  }

  Future<void> _saveAttendance() async {
    setState(() => _isSaving = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        _showSnackBar("Authentication required");
        setState(() => _isSaving = false);
        return;
      }

      final formattedDate = _selectedDate.toIso8601String().split('T')[0];

      final records = _learners.map((learner) {
        final id = learner['id'];
        return {
          'learnerId': id,
          'isPresent': _attendanceStatus[id] ?? false,
        };
      }).toList();

      final response = await http.post(
        Uri.parse('$baseUrl/api/teacher/attendance/project'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'date': formattedDate,
          'records': records,
          'term': _currentTerm,
          'year': _currentYear,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 201) {
        setState(() {
          _hasUnsavedChanges = false;
        });
        _showSnackBar("Attendance saved successfully", isError: false);
        await _fetchAttendanceStats();
      } else {
        _showSnackBar("Failed to save attendance. Status: ${response.statusCode}");
      }
    } catch (e) {
      print('Error saving attendance: $e');
      _showSnackBar("Error: $e");
    } finally {
      setState(() => _isSaving = false);
    }
  }

  void _showSnackBar(String message, {bool isError = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : kSuccess,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ==================== UI HELPERS ====================

  InputDecoration _inputStyle(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: Colors.white70, size: 20),
      labelStyle: const TextStyle(color: Colors.white70, fontSize: 13),
      filled: true,
      fillColor: Colors.white.withOpacity(0.1),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      appBar: AppBar(
        backgroundColor: darkBlue,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: iceWhite),
          onPressed: () {
            if (_hasUnsavedChanges) {
              _showUnsavedChangesDialog();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: const Text(
          "Attendance Register",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_learners.isNotEmpty)
            IconButton(
              icon: _isSaving
                  ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
              )
                  : const Icon(Icons.save, color: Colors.white),
              onPressed: _isSaving ? null : _saveAttendance,
            ),
        ],
      ),
      body: Column(
        children: [
          _buildHeader(),
          _buildTermSettings(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: darkBlue))
                : _learners.isEmpty
                ? _buildEmptyState()
                : _buildLearnerList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTermSettings() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: iceWhite,
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: darkBlue.withOpacity(0.1)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_note, color: darkBlue, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    "Term $_currentTerm",
                    style: const TextStyle(
                      color: darkBlue,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _isLoadingTermSettings
                ? const Center(child: SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ))
                : _isEditingTotalDays
                ? Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _totalDaysController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: "Total days",
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      filled: true,
                      fillColor: white,
                    ),
                    onSubmitted: (value) {
                      final newTotal = int.tryParse(value);
                      if (newTotal != null && newTotal > 0) {
                        setState(() {
                          _totalDaysInTerm = newTotal;
                          _isEditingTotalDays = false;
                        });
                        _saveTotalDays();
                      }
                    },
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.check, color: kSuccess),
                  onPressed: () {
                    final newTotal = int.tryParse(_totalDaysController.text);
                    if (newTotal != null && newTotal > 0) {
                      setState(() {
                        _totalDaysInTerm = newTotal;
                        _isEditingTotalDays = false;
                      });
                      _saveTotalDays();
                    }
                  },
                ),
              ],
            )
                : Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: darkBlue.withOpacity(0.1)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_month, color: darkBlue, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "$_totalDaysInTerm days",
                      style: const TextStyle(
                        color: darkBlue,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      setState(() {
                        _isEditingTotalDays = true;
                        _totalDaysController.text = _totalDaysInTerm.toString();
                      });
                    },
                    child: const Icon(Icons.edit, color: azure, size: 16),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: darkBlue,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Column(
        children: [
          _isFetchingClasses
              ? const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: Colors.white),
            ),
          )
              : DropdownButtonFormField<int>(
            value: _selectedClassId,
            dropdownColor: darkBlue,
            style: const TextStyle(color: Colors.white),
            decoration: _inputStyle('Select Class', Icons.school),
            hint: Text(
              _classes.isEmpty ? 'No classes available' : 'Select Form',
              style: const TextStyle(color: Colors.white70),
            ),
            icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
            items: _classes.map((cls) {
              String displayName = cls['name'];
              if (!displayName.toLowerCase().contains('form')) {
                displayName = 'Form $displayName';
              }
              return DropdownMenuItem<int>(
                value: cls['id'],
                child: Text(
                  displayName,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (_hasUnsavedChanges) {
                _showUnsavedChangesDialog();
              } else {
                setState(() {
                  _selectedClassId = val;
                });
                if (val != null) {
                  _fetchLearners();
                }
              }
            },
          ),
          const SizedBox(height: 16),

          InkWell(
            onTap: () async {
              if (_hasUnsavedChanges) {
                _showUnsavedChangesDialog();
                return;
              }

              final date = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2030),
              );
              if (date != null) {
                setState(() {
                  _selectedDate = date;
                });
                if (_selectedClassId != null) {
                  _fetchLearners();
                }
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today, color: Colors.white70, size: 20),
                  const SizedBox(width: 12),
                  Text(
                    '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  const Spacer(),
                  const Icon(Icons.edit_calendar, color: azure, size: 20),
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 14),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.people_outline, size: 64, color: darkBlue.withOpacity(0.3)),
          const SizedBox(height: 16),
          Text(
            _selectedClassId == null
                ? "Select a class to view learners"
                : "No learners in this class",
            style: TextStyle(color: darkBlue, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildLearnerList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _learners.length,
      itemBuilder: (context, index) {
        final learner = _learners[index];
        final id = learner['id'];
        final isPresent = _attendanceStatus[id] ?? false;
        final stats = _attendanceStats[id] ?? {'present': 0, 'absent': 0, 'total': _totalDaysInTerm};

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 2,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isPresent ? kSuccess.withOpacity(0.3) : Colors.red.withOpacity(0.3),
                width: 1.5,
              ),
            ),
            child: Column(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: isPresent ? kSuccess.withOpacity(0.1) : Colors.red.withOpacity(0.1),
                    child: Icon(
                      Icons.person,
                      color: isPresent ? kSuccess : Colors.red,
                      size: 22,
                    ),
                  ),
                  title: Text(
                    learner['username'] ?? 'Unknown',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  subtitle: Text(
                    'Reg: ${learner['reg_number'] ?? 'N/A'}',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 13,
                    ),
                  ),
                  trailing: GestureDetector(
                    onTap: () => _toggleAttendance(id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: isPresent ? kSuccess : Colors.red,
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: [
                          BoxShadow(
                            color: (isPresent ? kSuccess : Colors.red).withOpacity(0.3),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isPresent ? Icons.check_circle : Icons.cancel,
                            size: 18,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isPresent ? 'PRESENT' : 'ABSENT',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: iceWhite,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(16),
                      bottomRight: Radius.circular(16),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStatItem(
                        icon: Icons.check_circle,
                        label: 'Present',
                        count: stats['present'] ?? 0,
                        color: kSuccess,
                      ),
                      Container(
                        height: 30,
                        width: 1,
                        color: Colors.grey.shade300,
                      ),
                      _buildStatItem(
                        icon: Icons.cancel,
                        label: 'Absent',
                        count: stats['absent'] ?? 0,
                        color: Colors.red,
                      ),
                      Container(
                        height: 30,
                        width: 1,
                        color: Colors.grey.shade300,
                      ),
                      _buildStatItem(
                        icon: Icons.calendar_month,
                        label: 'Total',
                        count: stats['total'] ?? _totalDaysInTerm,
                        color: darkBlue,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatItem({
    required IconData icon,
    required String label,
    required int count,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                count.toString(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  void _showUnsavedChangesDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Unsaved Changes"),
        content: const Text("You have unsaved attendance records. Do you want to save before leaving?"),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text("Discard"),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _saveAttendance().then((_) {
                Navigator.pop(context);
              });
            },
            style: TextButton.styleFrom(foregroundColor: darkBlue),
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _totalDaysController.dispose();
    super.dispose();
  }
}