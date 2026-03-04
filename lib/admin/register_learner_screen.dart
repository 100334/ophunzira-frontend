import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:math';
import '../config.dart';

// --- Global Theme Palette ---
const Color navyPrimary = Color(0xFF1A237E);
const Color navyDark = Color(0xFF0D1240);
const Color azureAccent = Color(0xFF00B0FF);
const Color iceWhite = Color(0xFFF4F7FA);

class RegisterLearnerScreen extends StatefulWidget {
  const RegisterLearnerScreen({super.key});

  @override
  State<RegisterLearnerScreen> createState() => _RegisterLearnerScreenState();
}

class _RegisterLearnerScreenState extends State<RegisterLearnerScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _regNumberController = TextEditingController();
  bool _isLoading = false;
  final _storage = const FlutterSecureStorage();

  // Mode toggle
  bool _isEditMode = false;

  // Data
  List<Map<String, dynamic>> _classes = [];
  int? _selectedClassId;
  String? _selectedClassName;

  List<Map<String, dynamic>> _learners = [];
  int? _selectedLearnerId;
  Map<String, dynamic>? _selectedLearnerData;

  bool _loadingClasses = true;
  bool _loadingLearners = false;

  @override
  void initState() {
    super.initState();
    _fetchClasses();
  }

  // ==================== HELPER FUNCTIONS ====================

  // Get class prefix based on class name
  String _getClassPrefix(String? className) {
    if (className == null) return 'STU';

    final lowercaseName = className.toLowerCase();

    if (lowercaseName.contains('form 1') || lowercaseName.contains('1a') || lowercaseName.contains('1b')) {
      return 'PRO1';
    } else if (lowercaseName.contains('form 2') || lowercaseName.contains('2a') || lowercaseName.contains('2b')) {
      return 'PRO2';
    } else if (lowercaseName.contains('form 3') || lowercaseName.contains('3a') || lowercaseName.contains('3b')) {
      return 'PRO3';
    } else if (lowercaseName.contains('form 4') || lowercaseName.contains('4a') || lowercaseName.contains('4b')) {
      return 'PRO4';
    }

    final RegExp regex = RegExp(r'(\d+)');
    final match = regex.firstMatch(className);
    if (match != null) {
      final num = match.group(1);
      return 'PRO$num';
    }

    return 'STU';
  }

  // Generate random 4-character alphanumeric string
  String _generateRandomAlphanumeric() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return String.fromCharCodes(
        Iterable.generate(
            4,
                (_) => chars.codeUnitAt(random.nextInt(chars.length))
        )
    );
  }

  // Automatically generate registration number based on selected class
  String _generateRegNumber() {
    if (_selectedClassId == null || _selectedClassName == null) {
      return 'STU${_generateRandomAlphanumeric()}';
    }

    final prefix = _getClassPrefix(_selectedClassName);
    final randomPart = _generateRandomAlphanumeric();

    return '$prefix$randomPart';
  }

  // Generate a new registration number and update the controller
  void _generateNewRegNumber() {
    _regNumberController.text = _generateRegNumber();
  }

  // ==================== API CALLS ====================

  Future<void> _fetchClasses() async {
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        if (mounted) Navigator.pushReplacementNamed(context, '/login');
        return;
      }

      final response = await http.get(
        Uri.parse(Config.getEndpoint('/admin/classes')),
        headers: {'Authorization': 'Bearer $token'},
      );

      print('Classes response: ${response.statusCode}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);
        if (responseData['success'] == true) {
          final List<dynamic> data = responseData['classes'] ?? [];
          setState(() {
            _classes = List<Map<String, dynamic>>.from(data);
            _loadingClasses = false;
          });
        } else {
          setState(() => _loadingClasses = false);
        }
      } else {
        setState(() => _loadingClasses = false);
      }
    } catch (e) {
      print('Error fetching classes: $e');
      setState(() => _loadingClasses = false);
    }
  }

  Future<void> _fetchLearnersForClass(int classId) async {
    setState(() {
      _loadingLearners = true;
      _learners = [];
      _selectedLearnerId = null;
      _selectedLearnerData = null;
      _usernameController.clear();
      _regNumberController.clear();
    });

    try {
      final token = await _storage.read(key: 'jwt');

      final response = await http.get(
        Uri.parse(Config.getEndpoint('/teacher/learners/$classId')),
        headers: {'Authorization': 'Bearer $token'},
      );

      print('Learners response: ${response.statusCode}');

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _learners = List<Map<String, dynamic>>.from(data);
          _loadingLearners = false;
        });
      } else {
        setState(() => _loadingLearners = false);
      }
    } catch (e) {
      print('Error fetching learners: $e');
      setState(() => _loadingLearners = false);
    }
  }

  void _onLearnerSelected(int? learnerId) {
    if (learnerId == null) {
      setState(() {
        _selectedLearnerId = null;
        _selectedLearnerData = null;
        _usernameController.clear();
        _regNumberController.clear();
      });
      return;
    }

    final learner = _learners.firstWhere((l) => l['id'] == learnerId);
    setState(() {
      _selectedLearnerId = learnerId;
      _selectedLearnerData = learner;
      _usernameController.text = learner['username'] ?? '';
      _regNumberController.text = learner['reg_number'] ?? '';
    });
  }

  Future<void> _registerLearner() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedClassId == null) {
      _showSnackBar('Please select a class', isError: true);
      return;
    }

    if (_regNumberController.text.trim().isEmpty) {
      _generateNewRegNumber();
    }

    setState(() => _isLoading = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        _showSnackBar('Authentication required', isError: true);
        setState(() => _isLoading = false);
        return;
      }

      final Map<String, dynamic> body = {
        'username': _usernameController.text.trim().toLowerCase(),
        'reg_number': _regNumberController.text.trim().toUpperCase(),
        'class_id': _selectedClassId,
      };

      print('=' * 50);
      print('REGISTERING LEARNER');
      print('URL: ${Config.getEndpoint('/admin/learners')}');
      print('Body: $body');

      final response = await http.post(
        Uri.parse(Config.getEndpoint('/admin/learners')),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
        body: json.encode(body),
      ).timeout(const Duration(seconds: 10));

      print('Response status: ${response.statusCode}');
      print('Response body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final Map<String, dynamic> responseData = json.decode(response.body);

        if (responseData['success'] == true) {
          final learner = responseData['learner'] as Map<String, dynamic>;

          if (_selectedClassId != null) {
            await _fetchLearnersForClass(_selectedClassId!);
          }

          _showSuccessDialog(learner);
          _usernameController.clear();
          _regNumberController.clear();
        } else {
          _showSnackBar(responseData['message'] ?? 'Registration failed', isError: true);
        }
      } else {
        String errorMessage = 'Registration failed';
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? 'Server error: ${response.statusCode}';
        } catch (_) {
          errorMessage = 'Server error: ${response.statusCode}';
        }
        _showSnackBar(errorMessage, isError: true);
      }
    } catch (e) {
      print('Error registering learner: $e');
      _showSnackBar('Connection error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // FIXED: Enhanced update method with better error handling
  Future<void> _updateLearner() async {
    if (_selectedLearnerId == null) {
      _showSnackBar('Please select a learner', isError: true);
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    // Check if anything actually changed
    if (_selectedLearnerData != null) {
      bool usernameChanged = _usernameController.text.trim().toLowerCase() !=
          (_selectedLearnerData!['username'] ?? '').toString().toLowerCase();
      bool classChanged = _selectedClassId != _selectedLearnerData!['class_id'];

      if (!usernameChanged && !classChanged) {
        _showSnackBar('No changes detected', isError: true);
        return;
      }
    }

    setState(() => _isLoading = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        _showSnackBar('Authentication required', isError: true);
        setState(() => _isLoading = false);
        return;
      }

      // Build request body - only include changed fields
      final Map<String, dynamic> body = {};

      // Only include username if it changed
      if (_selectedLearnerData == null ||
          _usernameController.text.trim().toLowerCase() !=
              (_selectedLearnerData!['username'] ?? '').toString().toLowerCase()) {
        body['username'] = _usernameController.text.trim().toLowerCase();
      }

      // Only include class_id if it changed
      if (_selectedClassId != null &&
          (_selectedLearnerData == null || _selectedClassId != _selectedLearnerData!['class_id'])) {
        body['class_id'] = _selectedClassId;
      }

      // If no fields to update, show message and return
      if (body.isEmpty) {
        _showSnackBar('No changes to update', isError: true);
        setState(() => _isLoading = false);
        return;
      }

      print('=' * 50);
      print('UPDATING LEARNER');
      print('Learner ID: $_selectedLearnerId');
      print('URL: ${Config.getEndpoint('/admin/learners/$_selectedLearnerId')}');
      print('Request body: $body');
      print('Original data: $_selectedLearnerData');

      final response = await http.put(
        Uri.parse(Config.getEndpoint('/admin/learners/$_selectedLearnerId')),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
        body: json.encode(body),
      ).timeout(const Duration(seconds: 10));

      print('Response status: ${response.statusCode}');
      print('Response body: ${response.body}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);

        if (responseData['success'] == true) {
          _showSnackBar('Learner updated successfully', isError: false);

          // Refresh the learners list
          if (_selectedClassId != null) {
            await _fetchLearnersForClass(_selectedClassId!);
          }

          // Clear form
          setState(() {
            _selectedLearnerId = null;
            _selectedLearnerData = null;
            _usernameController.clear();
            _regNumberController.clear();
          });
        } else {
          _showSnackBar(responseData['message'] ?? 'Update failed', isError: true);
        }
      } else if (response.statusCode == 400) {
        String errorMessage = 'Bad request';
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? 'Invalid data';
        } catch (_) {}
        _showSnackBar(errorMessage, isError: true);
      } else if (response.statusCode == 404) {
        _showSnackBar('Learner not found. It may have been deleted.', isError: true);
      } else if (response.statusCode == 409) {
        _showSnackBar('Username already exists. Please choose a different name.', isError: true);
      } else {
        String errorMessage = 'Update failed';
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? 'Server error: ${response.statusCode}';
        } catch (_) {
          errorMessage = 'Server error: ${response.statusCode}';
        }
        _showSnackBar(errorMessage, isError: true);
      }
    } catch (e) {
      print('Error updating learner: $e');
      if (e.toString().contains('SocketException')) {
        _showSnackBar('Network error. Cannot connect to server.', isError: true);
      } else if (e.toString().contains('Timeout')) {
        _showSnackBar('Request timed out. Server may be busy.', isError: true);
      } else {
        _showSnackBar('Connection error: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.redAccent : navyPrimary,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showSuccessDialog(Map<String, dynamic> learner) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 60),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Admission Successful', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 16),
            _infoRow('Reg Number:', learner['reg_number']?.toString() ?? ''),
            _infoRow('Username:', learner['username']?.toString() ?? ''),
            _infoRow('Class ID:', learner['class_id']?.toString() ?? ''),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
            },
            child: const Text('OK', style: TextStyle(color: azureAccent, fontWeight: FontWeight.bold)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _isEditMode = true;
                _selectedLearnerId = learner['id'];
                _selectedLearnerData = learner;
                _usernameController.text = learner['username'] ?? '';
                _regNumberController.text = learner['reg_number'] ?? '';
              });
            },
            child: const Text('Edit', style: TextStyle(color: navyPrimary, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          Text(val, style: const TextStyle(fontWeight: FontWeight.bold, color: navyDark)),
        ],
      ),
    );
  }

  // ==================== UI BUILD ====================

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
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios, color: Colors.white, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _modeChip('ADD', false),
                          const SizedBox(width: 4),
                          _modeChip('EDIT', true),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  _isEditMode ? "Edit Learner" : "Enroll Learner",
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                ),
                Text(
                  _isEditMode ? "Modify learner details or reassign class" : "Register a student to the academic database",
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),

          // Form
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "LEARNER IDENTITY",
                      style: TextStyle(letterSpacing: 1.5, fontSize: 11, fontWeight: FontWeight.w900, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _usernameController,
                      label: 'Username *',
                      hint: 'e.g. john_doe_2026',
                      icon: Icons.person_outline_rounded,
                      validator: (value) => (value == null || value.isEmpty) ? 'Username required' : null,
                    ),
                    const SizedBox(height: 16),

                    // Registration Number Field
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildTextField(
                            controller: _regNumberController,
                            label: _isEditMode ? 'Registration Number (read-only)' : 'Registration Number',
                            hint: 'Auto-generated',
                            icon: Icons.badge_outlined,
                            readOnly: _isEditMode,
                            validator: (value) {
                              if (!_isEditMode && (value == null || value.isEmpty)) {
                                return 'Registration number required';
                              }
                              return null;
                            },
                          ),
                        ),
                        if (!_isEditMode) ...[
                          const SizedBox(width: 8),
                          Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: azureAccent.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: azureAccent.withOpacity(0.3)),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.refresh, color: azureAccent),
                              onPressed: _generateNewRegNumber,
                              tooltip: 'Generate new registration number',
                            ),
                          ),
                        ],
                      ],
                    ),

                    if (!_isEditMode) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'Format: PRO1-4 + 4 alphanumeric characters',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),
                    const Text(
                      "ACADEMIC PLACEMENT",
                      style: TextStyle(letterSpacing: 1.5, fontSize: 11, fontWeight: FontWeight.w900, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 16),

                    if (_loadingClasses)
                      const Center(child: CircularProgressIndicator(color: azureAccent))
                    else
                      _buildClassDropdown(),

                    if (_isEditMode && _selectedClassId != null) ...[
                      const SizedBox(height: 16),
                      _loadingLearners
                          ? const Center(child: CircularProgressIndicator(color: azureAccent))
                          : _buildLearnerDropdown(),
                    ],

                    const SizedBox(height: 40),

                    _isLoading
                        ? const Center(child: CircularProgressIndicator(color: navyPrimary))
                        : SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton(
                        onPressed: _isEditMode ? _updateLearner : _registerLearner,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: navyPrimary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          elevation: 4,
                        ),
                        child: Text(
                          _isEditMode ? 'UPDATE LEARNER' : 'COMPLETE REGISTRATION',
                          style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeChip(String label, bool isEditMode) {
    final bool selected = _isEditMode == isEditMode;
    return GestureDetector(
      onTap: () {
        setState(() {
          _isEditMode = isEditMode;
          _selectedClassId = null;
          _selectedClassName = null;
          _selectedLearnerId = null;
          _selectedLearnerData = null;
          _usernameController.clear();
          _regNumberController.clear();
          _learners = [];
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? navyPrimary : Colors.white70,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool readOnly = false,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: navyPrimary),
        suffixIcon: readOnly ? null : (controller.text.isEmpty ? null : IconButton(
          icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
          onPressed: () => controller.clear(),
        )),
        filled: true,
        fillColor: readOnly ? Colors.grey[100] : Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.blueGrey.withOpacity(0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: azureAccent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.red.shade300, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.red.shade500, width: 2),
        ),
      ),
      validator: validator,
    );
  }

  Widget _buildClassDropdown() {
    return DropdownButtonFormField<int>(
      value: _selectedClassId,
      dropdownColor: Colors.white,
      menuMaxHeight: 300,
      hint: const Text('Select a class (required)'),
      items: _classes.map((c) {
        return DropdownMenuItem<int>(
          value: c['id'] as int,
          child: Text(
            c['name'] ?? 'Unknown',
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        );
      }).toList(),
      onChanged: (val) {
        if (val != null) {
          final selectedClass = _classes.firstWhere((c) => c['id'] == val);
          setState(() {
            _selectedClassId = val;
            _selectedClassName = selectedClass['name'];

            if (_isEditMode) {
              _fetchLearnersForClass(val);
            } else {
              _learners = [];
              _selectedLearnerId = null;
              _selectedLearnerData = null;
              _usernameController.clear();
              _generateNewRegNumber();
            }
          });
        }
      },
      decoration: InputDecoration(
        labelText: 'Assign Class *',
        prefixIcon: const Icon(Icons.school_outlined, color: navyPrimary),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.blueGrey.withOpacity(0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: azureAccent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.red.shade300, width: 1),
        ),
      ),
      validator: (value) {
        if (value == null) {
          return 'Please select a class';
        }
        return null;
      },
    );
  }

  Widget _buildLearnerDropdown() {
    return Container(
      constraints: const BoxConstraints(maxWidth: double.infinity),
      child: DropdownButtonFormField<int>(
        value: _selectedLearnerId,
        dropdownColor: Colors.white,
        menuMaxHeight: 300,
        isExpanded: true,
        hint: const Text(
          'Select a learner',
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        items: _learners.map((l) {
          return DropdownMenuItem<int>(
            value: l['id'] as int,
            child: Text(
              '${l['username'] ?? 'Unknown'} (${l['reg_number'] ?? 'N/A'})',
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          );
        }).toList(),
        onChanged: _onLearnerSelected,
        decoration: InputDecoration(
          labelText: 'Select Learner',
          prefixIcon: const Icon(Icons.person_search, color: navyPrimary),
          filled: true,
          fillColor: Colors.white,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: Colors.blueGrey.withOpacity(0.1)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: azureAccent, width: 2),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _regNumberController.dispose();
    super.dispose();
  }
}