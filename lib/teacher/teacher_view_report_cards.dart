import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'teacher_fill_report_screen.dart';

// --- Global Theme Palette ---
const Color navyPrimary = Color(0xFF1A237E);
const Color navyDark = Color(0xFF0D1240);
const Color azureAccent = Color(0xFF00B0FF);
const Color iceWhite = Color(0xFFF4F7FA);

class TeacherViewReportCards extends StatefulWidget {
  final Map<String, dynamic> user;
  const TeacherViewReportCards({super.key, required this.user});

  @override
  State<TeacherViewReportCards> createState() => _TeacherViewReportCardsState();
}

class _TeacherViewReportCardsState extends State<TeacherViewReportCards> {
  final _storage = const FlutterSecureStorage();
  final String baseUrl = 'http://192.168.1.196:5000';

  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _learners = [];
  Map<int, bool> _reportCardExists = {};
  Map<int, bool> _reportLoading = {};

  int? _selectedClassId;
  int _term = 1;
  int _year = DateTime.now().year;

  bool _isLoading = false;
  bool _isFetchingClasses = false;
  String? _error;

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
          _error = "Authentication required. Please login again.";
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

        // Filter out any potential duplicate IDs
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

        // Clear selected class if it no longer exists
        if (_selectedClassId != null && !seenIds.contains(_selectedClassId)) {
          setState(() {
            _selectedClassId = null;
            _learners = [];
            _reportCardExists.clear();
          });
        }
      } else {
        setState(() {
          _error = "Failed to load classes: ${response.statusCode}";
          _isFetchingClasses = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = "Server connection error. Please check if backend is running.";
        _isFetchingClasses = false;
      });
    }
  }

  Future<void> _fetchLearners() async {
    if (_selectedClassId == null) {
      setState(() => _error = "Please select a class first");
      return;
    }

    setState(() {
      _isLoading = true;
      _learners = [];
      _reportCardExists.clear();
      _reportLoading.clear();
      _error = null;
    });

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        setState(() {
          _error = "Authentication required";
          _isLoading = false;
        });
        return;
      }

      final learnersResp = await http.get(
        Uri.parse('$baseUrl/api/teacher/learners/$_selectedClassId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      if (learnersResp.statusCode == 200) {
        final List<dynamic> data = json.decode(learnersResp.body);
        final List<Map<String, dynamic>> list =
        data.map((e) => Map<String, dynamic>.from(e)).toList();

        setState(() {
          _learners = list;
          _isLoading = false;
        });

        // Check report existence for each learner
        for (var learner in list) {
          final id = learner['id'] as int;
          setState(() => _reportLoading[id] = true);
          await _checkReportExistence(id);
          if (mounted) {
            setState(() => _reportLoading[id] = false);
          }
        }
      } else {
        setState(() {
          _error = 'Failed to load learners: ${learnersResp.statusCode}';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Failed to load learners. Check connection.';
        _isLoading = false;
      });
    }
  }

  Future<void> _checkReportExistence(int learnerId) async {
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('$baseUrl/api/teacher/report-card/$learnerId/exists?term=$_term&year=$_year'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            _reportCardExists[learnerId] = data['exists'] == true;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _reportCardExists[learnerId] = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _reportCardExists[learnerId] = false;
        });
      }
    }
  }

  Future<void> _deleteReportCard(int learnerId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          "Delete Report Card?",
          style: TextStyle(color: navyDark, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          "This will permanently remove all marks for this term. This action cannot be undone.",
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: Colors.grey),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _reportLoading[learnerId] = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) throw Exception("No token");

      final response = await http.delete(
        Uri.parse('$baseUrl/api/teacher/report-card/$learnerId?term=$_term&year=$_year'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Report deleted successfully"),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        await _fetchLearners();
      } else {
        throw Exception("Failed to delete: ${response.statusCode}");
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error deleting report: $e"),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      setState(() => _reportLoading[learnerId] = false);
    }
  }

  // ==================== NAVIGATION ====================

  void _navigateToEdit(Map<String, dynamic> learner) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TeacherFillReportScreen(
          user: widget.user,
          learner: learner,
          term: _term,
          year: _year,
        ),
      ),
    ).then((refresh) {
      if (refresh == true) {
        _fetchLearners();
      }
    });
  }

  // ==================== UI HELPERS ====================

  InputDecoration _inputStyle(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70, fontSize: 13),
      prefixIcon: Icon(icon, color: Colors.white70, size: 18),
      filled: true,
      fillColor: Colors.white.withOpacity(0.1),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: azureAccent, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _isLoading
                  ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: navyPrimary),
                    SizedBox(height: 16),
                    Text("Loading learners...", style: TextStyle(color: navyPrimary)),
                  ],
                ),
              )
                  : _error != null && _learners.isEmpty
                  ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error_outline, size: 48, color: Colors.red.shade300),
                      const SizedBox(height: 16),
                      Text(
                        _error!,
                        style: const TextStyle(color: navyPrimary),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _selectedClassId != null ? _fetchLearners : _fetchClasses,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text("Retry"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: azureAccent,
                          foregroundColor: navyDark,
                          minimumSize: const Size(120, 40),
                        ),
                      ),
                    ],
                  ),
                ),
              )
                  : _learners.isEmpty
                  ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.people_outline, size: 64, color: navyPrimary.withOpacity(0.3)),
                      const SizedBox(height: 16),
                      Text(
                        _selectedClassId == null
                            ? "Select a class to view learners"
                            : "No learners found in this class",
                        style: const TextStyle(color: navyPrimary, fontSize: 16),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
                  : _buildLearnerList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [navyDark, navyPrimary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Academic Reports",
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          // Class dropdown
          Container(
            constraints: const BoxConstraints(maxHeight: 52),
            child: DropdownButtonFormField<int>(
              dropdownColor: navyDark,
              value: _selectedClassId,
              hint: const Text(
                "Select Class",
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              style: const TextStyle(color: Colors.white, fontSize: 14),
              icon: const Icon(Icons.arrow_drop_down, color: Colors.white, size: 24),
              isExpanded: true,
              items: _classes.isEmpty
                  ? const [
                DropdownMenuItem<int>(
                  value: null,
                  child: Text(
                    "No classes available",
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                )
              ]
                  : _classes.map<DropdownMenuItem<int>>((c) {
                return DropdownMenuItem<int>(
                  value: c['id'] as int,
                  child: Text(
                    c['name'] ?? 'Unknown',
                    style: const TextStyle(fontSize: 14),
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (val) {
                setState(() {
                  _selectedClassId = val;
                  _learners = [];
                  _reportCardExists.clear();
                });
                if (val != null) {
                  _fetchLearners();
                }
              },
              decoration: _inputStyle('Class', Icons.school_outlined),
              // Add validator to prevent null issues
              validator: (value) => value == null ? 'Please select a class' : null,
            ),
          ),
          const SizedBox(height: 12),
          // Term, Year and Refresh row
          Row(
            children: [
              // Term field
              Expanded(
                flex: 2,
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 48),
                  child: TextFormField(
                    initialValue: _term.toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: _inputStyle('Term', Icons.tag),
                    keyboardType: TextInputType.number,
                    onChanged: (val) {
                      setState(() {
                        _term = int.tryParse(val) ?? 1;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Year field
              Expanded(
                flex: 3,
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 48),
                  child: TextFormField(
                    initialValue: _year.toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: _inputStyle('Year', Icons.calendar_month),
                    keyboardType: TextInputType.number,
                    onChanged: (val) {
                      setState(() {
                        _year = int.tryParse(val) ?? DateTime.now().year;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Refresh button
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: azureAccent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: IconButton(
                  onPressed: _selectedClassId != null ? _fetchLearners : null,
                  icon: const Icon(Icons.refresh, color: Colors.white, size: 20),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Refresh learners',
                ),
              ),
            ],
          ),
          if (_isFetchingClasses)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(
                color: azureAccent,
                backgroundColor: Colors.white24,
                minHeight: 2,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLearnerList() {
    return RefreshIndicator(
      onRefresh: _fetchLearners,
      color: azureAccent,
      backgroundColor: navyPrimary,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        itemCount: _learners.length,
        itemBuilder: (context, index) {
          final learner = _learners[index];
          final id = learner['id'] as int;
          final exists = _reportCardExists[id] ?? false;
          final isLoading = _reportLoading[id] ?? false;

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _navigateToEdit(learner),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(
                    children: [
                      // Avatar
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: navyPrimary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.person, color: navyPrimary, size: 22),
                      ),
                      const SizedBox(width: 12),
                      // Learner info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              learner['username'] ?? 'Unknown',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: navyDark,
                                fontSize: 15,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                // Status badge
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: exists
                                        ? Colors.green.withOpacity(0.1)
                                        : Colors.orange.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        exists ? Icons.check_circle : Icons.pending,
                                        size: 12,
                                        color: exists ? Colors.green : Colors.orange,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        exists ? "Done" : "Pending",
                                        style: TextStyle(
                                          color: exists ? Colors.green : Colors.orange,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Reg number
                                Expanded(
                                  child: Text(
                                    learner['reg_number'] ?? 'No Reg',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Action buttons
                      SizedBox(
                        width: 80,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (isLoading)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: navyPrimary,
                                ),
                              )
                            else if (exists) ...[
                              // Delete button
                              InkWell(
                                onTap: () => _deleteReportCard(id),
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: Colors.red.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.redAccent,
                                    size: 18,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              // Edit button
                              InkWell(
                                onTap: () => _navigateToEdit(learner),
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: navyPrimary.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    Icons.edit_outlined,
                                    color: navyPrimary,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ] else
                            // Create button
                              InkWell(
                                onTap: () => _navigateToEdit(learner),
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: azureAccent.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(
                                    Icons.add_circle_outline,
                                    color: azureAccent,
                                    size: 22,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}