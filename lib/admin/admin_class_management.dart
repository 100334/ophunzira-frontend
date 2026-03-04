import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'admin_subject_management.dart';
import '../config.dart';

// --- Global Theme Palette ---
const Color navyPrimary = Color(0xFF1A237E);
const Color navyDark = Color(0xFF0D1240);
const Color azureAccent = Color(0xFF00B0FF);
const Color iceWhite = Color(0xFFF4F7FA);

class AdminClassManagement extends StatefulWidget {
  final Map<String, dynamic> user;
  const AdminClassManagement({super.key, required this.user});

  @override
  State<AdminClassManagement> createState() => _AdminClassManagementState();
}

class _AdminClassManagementState extends State<AdminClassManagement> {
  final _storage = const FlutterSecureStorage();
  final String baseUrl = 'http://192.168.1.196:5000';

  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _teachers = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchClasses();
    _fetchTeachers();
  }

  // ==================== API LOGIC ====================

  Future<void> _fetchClasses() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        setState(() {
          _error = 'Authentication token missing. Please log in again.';
          _isLoading = false;
        });
        return;
      }

      // FIXED: Added /api prefix
      final response = await http.get(
        Uri.parse(Config.getEndpoint('/admin/classes')),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      print('Classes response status: ${response.statusCode}');
      print('Classes response body: ${response.body}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);

        if (responseData['success'] == true) {
          final List<dynamic> data = responseData['classes'] ?? [];
          setState(() {
            _classes = List<Map<String, dynamic>>.from(data);
            _isLoading = false;
          });
          print('Loaded ${_classes.length} classes');
        } else {
          setState(() {
            _error = responseData['message'] ?? 'Failed to load classes';
            _isLoading = false;
          });
        }
      } else {
        String message;
        try {
          final errorData = json.decode(response.body);
          message = errorData['message'] ?? errorData['error'] ?? 'Server error (${response.statusCode})';
        } catch (_) {
          message = 'Server error (${response.statusCode})';
        }
        setState(() {
          _error = message;
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error fetching classes: $e');
      setState(() {
        _error = 'Network error: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchTeachers() async {
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      // FIXED: Added /api prefix
      final response = await http.get(
        Uri.parse(Config.getEndpoint('/admin/teachers')),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      print('Teachers response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);
        if (responseData['success'] == true) {
          final List<dynamic> data = responseData['teachers'] ?? [];
          setState(() {
            _teachers = List<Map<String, dynamic>>.from(data);
          });
          print('Loaded ${_teachers.length} teachers');
        }
      } else {
        debugPrint("Failed to load teachers: ${response.statusCode}");
      }
    } catch (e) {
      debugPrint("Error fetching teachers: $e");
    }
  }

  Future<void> _createClass(String name, String yearStr, int? teacherId) async {
    final token = await _storage.read(key: 'jwt');
    if (token == null) {
      _showSnackBar('Authentication required', isError: true);
      return;
    }

    // Validate inputs
    if (name.trim().isEmpty) {
      _showSnackBar('Class name is required', isError: true);
      return;
    }

    int year = int.tryParse(yearStr) ?? DateTime.now().year;
    if (year < 2000 || year > 2100) {
      _showSnackBar('Please enter a valid year (2000-2100)', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // FIXED: Added /api prefix
      final response = await http.post(
        Uri.parse(Config.getEndpoint('/admin/classes')),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'name': name.trim(),
          'year': year,
          'teacher_id': teacherId, // Can be null
        }),
      );

      print('Create class response: ${response.statusCode}');
      print('Create class body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final responseData = json.decode(response.body);

        if (responseData['success'] == true) {
          _showSnackBar('Class created successfully', isError: false);
          _fetchClasses(); // refresh list
        } else {
          _showSnackBar(responseData['message'] ?? 'Failed to create class', isError: true);
        }
      } else {
        String msg;
        try {
          final errorData = json.decode(response.body);
          msg = errorData['message'] ?? errorData['error'] ?? 'Server error (${response.statusCode})';
        } catch (_) {
          msg = 'Server error (${response.statusCode})';
        }
        _showSnackBar(msg, isError: true);
      }
    } catch (e) {
      print('Error creating class: $e');
      _showSnackBar('Network error: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _updateClass(int classId, String name, String yearStr, int? teacherId) async {
    final token = await _storage.read(key: 'jwt');
    if (token == null) {
      _showSnackBar('Authentication required', isError: true);
      return;
    }

    // Validate inputs
    if (name.trim().isEmpty) {
      _showSnackBar('Class name is required', isError: true);
      return;
    }

    int year = int.tryParse(yearStr) ?? DateTime.now().year;
    if (year < 2000 || year > 2100) {
      _showSnackBar('Please enter a valid year (2000-2100)', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // FIXED: Added /api prefix
      final response = await http.put(
        Uri.parse(Config.getEndpoint('/admin/classes/$classId')),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'name': name.trim(),
          'year': year,
          'teacher_id': teacherId,
        }),
      );

      print('Update class response: ${response.statusCode}');
      print('Update class body: ${response.body}');

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);

        if (responseData['success'] == true) {
          _showSnackBar('Class updated successfully', isError: false);
          _fetchClasses();
        } else {
          _showSnackBar(responseData['message'] ?? 'Update failed', isError: true);
        }
      } else {
        String msg;
        try {
          final errorData = json.decode(response.body);
          msg = errorData['message'] ?? errorData['error'] ?? 'Server error (${response.statusCode})';
        } catch (_) {
          msg = 'Server error (${response.statusCode})';
        }
        _showSnackBar(msg, isError: true);
      }
    } catch (e) {
      print('Error updating class: $e');
      _showSnackBar('Network error: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteClass(int classId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Class', style: TextStyle(color: navyDark, fontWeight: FontWeight.bold)),
        content: const Text(
          'Are you sure? This will permanently delete the class and all associated data including subjects and results.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.blueGrey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final token = await _storage.read(key: 'jwt');
    if (token == null) {
      _showSnackBar('Authentication required', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // FIXED: Added /api prefix
      final response = await http.delete(
        Uri.parse(Config.getEndpoint('/admin/classes/$classId')),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      print('Delete class response: ${response.statusCode}');

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);

        if (responseData['success'] == true) {
          _showSnackBar('Class deleted successfully', isError: false);
          _fetchClasses();
        } else {
          _showSnackBar(responseData['message'] ?? 'Delete failed', isError: true);
        }
      } else {
        String msg;
        try {
          final errorData = json.decode(response.body);
          msg = errorData['message'] ?? errorData['error'] ?? 'Server error (${response.statusCode})';
        } catch (_) {
          msg = 'Server error (${response.statusCode})';
        }
        _showSnackBar(msg, isError: true);
      }
    } catch (e) {
      print('Error deleting class: $e');
      _showSnackBar('Network error: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ==================== UI HELPERS ====================

  InputDecoration _inputStyle(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: navyPrimary, size: 20),
      labelStyle: const TextStyle(color: navyPrimary, fontWeight: FontWeight.w600),
      filled: true,
      fillColor: iceWhite,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.blueGrey.withOpacity(0.1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: azureAccent, width: 2),
      ),
    );
  }

  Widget _buildThemedField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hint,
    TextInputType keyboard = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      style: const TextStyle(color: navyDark, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: azureAccent, fontWeight: FontWeight.bold, fontSize: 13),
        hintText: hint,
        hintStyle: TextStyle(color: navyDark.withOpacity(0.3), fontSize: 14),
        prefixIcon: Icon(icon, color: azureAccent, size: 20),
        filled: true,
        fillColor: azureAccent.withOpacity(0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: azureAccent, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
      ),
    );
  }

  // Add Class Dialog with teacher dropdown
  void _showAddClassDialog() {
    final nameController = TextEditingController();
    final yearController = TextEditingController(text: DateTime.now().year.toString());
    int? selectedTeacherId;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: azureAccent.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.add_business_rounded, color: azureAccent, size: 28),
              ),
              const SizedBox(height: 16),
              const Text(
                'Create New Class',
                style: TextStyle(
                  color: navyDark,
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildThemedField(
                  controller: nameController,
                  label: 'Class Name *',
                  icon: Icons.school_outlined,
                  hint: 'e.g. Form 1A',
                ),
                const SizedBox(height: 16),
                _buildThemedField(
                  controller: yearController,
                  label: 'Academic Year *',
                  icon: Icons.calendar_month_outlined,
                  hint: 'e.g. 2026',
                  keyboard: TextInputType.number,
                ),
                const SizedBox(height: 16),
                // Teacher dropdown
                DropdownButtonFormField<int?>(
                  value: selectedTeacherId,
                  hint: const Text('Select Teacher (optional)'),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('None'),
                    ),
                    ..._teachers.map((teacher) {
                      return DropdownMenuItem<int?>(
                        value: teacher['id'],
                        child: Text(teacher['username'] ?? teacher['name'] ?? 'Unknown'),
                      );
                    }),
                  ],
                  onChanged: (value) {
                    setState(() {
                      selectedTeacherId = value;
                    });
                  },
                  decoration: InputDecoration(
                    labelText: 'Assign Teacher',
                    prefixIcon: Icon(Icons.person_outline, color: azureAccent),
                    filled: true,
                    fillColor: azureAccent.withOpacity(0.05),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navyPrimary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      if (nameController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Class name is required'), backgroundColor: Colors.red),
                        );
                        return;
                      }
                      Navigator.pop(context); // close dialog
                      await _createClass(
                        nameController.text,
                        yearController.text,
                        selectedTeacherId,
                      );
                    },
                    child: const Text('Save Class', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Edit Class Dialog with teacher dropdown
  void _showEditClassDialog(Map<String, dynamic> classData) {
    final nameController = TextEditingController(text: classData['name']);
    final yearController = TextEditingController(text: classData['year'].toString());
    int? selectedTeacherId = classData['teacher_id']; // existing teacher

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: azureAccent.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.edit, color: azureAccent, size: 28),
              ),
              const SizedBox(height: 16),
              const Text(
                'Edit Class',
                style: TextStyle(
                  color: navyDark,
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildThemedField(
                  controller: nameController,
                  label: 'Class Name *',
                  icon: Icons.school_outlined,
                  hint: 'e.g. Form 1A',
                ),
                const SizedBox(height: 16),
                _buildThemedField(
                  controller: yearController,
                  label: 'Academic Year *',
                  icon: Icons.calendar_month_outlined,
                  hint: 'e.g. 2026',
                  keyboard: TextInputType.number,
                ),
                const SizedBox(height: 16),
                // Teacher dropdown
                DropdownButtonFormField<int?>(
                  value: selectedTeacherId,
                  hint: const Text('Select Teacher (optional)'),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('None'),
                    ),
                    ..._teachers.map((teacher) {
                      return DropdownMenuItem<int?>(
                        value: teacher['id'],
                        child: Text(teacher['username'] ?? teacher['name'] ?? 'Unknown'),
                      );
                    }),
                  ],
                  onChanged: (value) {
                    setState(() {
                      selectedTeacherId = value;
                    });
                  },
                  decoration: InputDecoration(
                    labelText: 'Assign Teacher',
                    prefixIcon: Icon(Icons.person_outline, color: azureAccent),
                    filled: true,
                    fillColor: azureAccent.withOpacity(0.05),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navyPrimary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      if (nameController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Class name is required'), backgroundColor: Colors.red),
                        );
                        return;
                      }
                      Navigator.pop(context);
                      await _updateClass(
                        classData['id'],
                        nameController.text,
                        yearController.text,
                        selectedTeacherId,
                      );
                    },
                    child: const Text('Update', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      body: Column(
        children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 60, 24, 30),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [navyDark, navyPrimary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(40),
                bottomRight: Radius.circular(40),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios, color: Colors.white, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Container(
                      decoration: BoxDecoration(
                          color: azureAccent,
                          borderRadius: BorderRadius.circular(12)
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.add, color: Colors.white),
                        onPressed: _showAddClassDialog,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                    "Class Management",
                    style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)
                ),
                const Text(
                    "Configure levels and subject templates",
                    style: TextStyle(color: Colors.white70, fontSize: 14)
                ),
              ],
            ),
          ),

          // Class List or Error Message
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: navyPrimary))
                : _error != null
                ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, size: 48, color: Colors.red[300]),
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red, fontSize: 16),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: _fetchClasses,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: navyPrimary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            )
                : _classes.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.class_outlined, size: 64, color: navyPrimary.withOpacity(0.3)),
                  const SizedBox(height: 16),
                  const Text(
                    "No classes found",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: navyDark),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Tap the + button to create your first class",
                    style: TextStyle(color: Colors.blueGrey),
                  ),
                ],
              ),
            )
                : RefreshIndicator(
              onRefresh: _fetchClasses,
              color: azureAccent,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                itemCount: _classes.length,
                itemBuilder: (context, index) {
                  final cls = _classes[index];
                  // Determine teacher name (if returned by server)
                  String teacherName = cls['teacher_name'] ?? 'Unassigned';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                            color: navyPrimary.withOpacity(0.04),
                            blurRadius: 15,
                            offset: const Offset(0, 8)
                        ),
                      ],
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      leading: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: navyPrimary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Center(
                          child: Text(
                            cls['year'].toString().substring(2),
                            style: const TextStyle(color: navyPrimary, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                      ),
                      title: Text(
                          cls['name'],
                          style: const TextStyle(fontWeight: FontWeight.bold, color: navyDark, fontSize: 16)
                      ),
                      subtitle: Text(
                        "Academic Year ${cls['year']}  •  Teacher: $teacherName",
                        style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildActionButton(Icons.edit_outlined, Colors.blueGrey, () {
                            _showEditClassDialog(cls);
                          }),
                          const SizedBox(width: 8),
                          _buildActionButton(Icons.delete_outline, Colors.red, () {
                            _deleteClass(cls['id']);
                          }),
                          const SizedBox(width: 8),
                          _buildActionButton(Icons.menu_book_rounded, azureAccent, () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => AdminSubjectManagement(
                                  user: widget.user,
                                  classId: cls['id'],
                                  className: cls['name'],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }
}