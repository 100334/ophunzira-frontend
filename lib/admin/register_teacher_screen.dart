import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../config.dart';

// --- Global Theme Palette (Maintained) ---
const Color navyPrimary = Color(0xFF1A237E);
const Color navyDark = Color(0xFF0D1240);
const Color azureAccent = Color(0xFF00B0FF);
const Color iceWhite = Color(0xFFF4F7FA);

class RegisterTeacherScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const RegisterTeacherScreen({super.key, required this.user});

  @override
  State<RegisterTeacherScreen> createState() => _RegisterTeacherScreenState();
}

class _RegisterTeacherScreenState extends State<RegisterTeacherScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _departmentController = TextEditingController();
  final _specializationController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  bool _isLoading = false;
  final _storage = const FlutterSecureStorage();

  String get baseUrl {
    if (kIsWeb) return 'http://localhost:5000';
    return 'http://192.168.1.196:5000';
  }

  // FIXED: Complete register teacher method
  Future<void> _registerTeacher() async {
    // Validate form
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        _showSnackBar('Authentication required. Please login again.', isError: true);
        setState(() => _isLoading = false);
        return;
      }

      print('Registering teacher with token: ${token.substring(0, min(20, token.length))}...');

      // Prepare request body
      final requestBody = {
        'username': _usernameController.text.trim(),
        'email': _emailController.text.trim().toLowerCase(),
        'password': _passwordController.text,
        'department': _departmentController.text.trim(),
        'specialization': _specializationController.text.trim(),
        'phone': _phoneController.text.trim(),
        'address': _addressController.text.trim(),
      };

      print('Request body: $requestBody');

      // Make API call to register teacher
      final response = await http.post(
        Uri.parse(Config.getEndpoint('/admin/teachers')),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(requestBody),
      ).timeout(const Duration(seconds: 15));

      print('Response status: ${response.statusCode}');
      print('Response body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final responseData = json.decode(response.body);

        if (responseData['success'] == true) {
          // Clear form
          _usernameController.clear();
          _emailController.clear();
          _passwordController.clear();
          _confirmPasswordController.clear();
          _departmentController.clear();
          _specializationController.clear();
          _phoneController.clear();
          _addressController.clear();

          // Show success dialog
          _showSuccessDialog(responseData['teacher'] ?? requestBody);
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
      print('Exception during registration: $e');
      if (e.toString().contains('Timeout')) {
        _showSnackBar('Connection timeout. Check your network.', isError: true);
      } else if (e.toString().contains('SocketException')) {
        _showSnackBar('Cannot connect to server. Verify the server is running.', isError: true);
      } else {
        _showSnackBar('Error: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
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

  void _showSuccessDialog(Map<String, dynamic> teacherData) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 60),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Registration Successful',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: navyDark)),
            const SizedBox(height: 16),
            Text('Teacher ${_usernameController.text} has been added successfully.'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: iceWhite,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text('Email: ${_emailController.text}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                  if (_departmentController.text.isNotEmpty)
                    Text('Department: ${_departmentController.text}',
                        style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context); // Return to admin dashboard
            },
            style: TextButton.styleFrom(
              foregroundColor: navyPrimary,
              minimumSize: const Size(100, 40),
            ),
            child: const Text('OK', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx); // Close dialog but stay on screen to add another
            },
            style: TextButton.styleFrom(
              foregroundColor: azureAccent,
            ),
            child: const Text('ADD ANOTHER', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  int min(int a, int b) => a < b ? a : b;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      body: Column(
        children: [
          // Header with gradient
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
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  "Register Teacher",
                  style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                ),
                const Text(
                  "Add a new educator to the system",
                  style: TextStyle(color: Colors.white70, fontSize: 14),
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
                      "PERSONAL INFORMATION",
                      style: TextStyle(letterSpacing: 1.5, fontSize: 11, fontWeight: FontWeight.w900, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _usernameController,
                      label: 'Full Name *',
                      hint: 'e.g. John Doe',
                      icon: Icons.person_outline_rounded,
                      validator: (v) => v!.isEmpty ? 'Name is required' : null,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _emailController,
                      label: 'Email Address *',
                      hint: 'teacher@school.edu',
                      icon: Icons.email_outlined,
                      keyboard: TextInputType.emailAddress,
                      validator: (v) {
                        if (v!.isEmpty) return 'Email is required';
                        if (!v.contains('@') || !v.contains('.')) return 'Enter a valid email';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _phoneController,
                      label: 'Phone Number',
                      hint: '+265 888 123 456',
                      icon: Icons.phone_outlined,
                      keyboard: TextInputType.phone,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _addressController,
                      label: 'Address',
                      hint: 'Physical address',
                      icon: Icons.location_on_outlined,
                    ),

                    const SizedBox(height: 30),
                    const Text(
                      "PROFESSIONAL DETAILS",
                      style: TextStyle(letterSpacing: 1.5, fontSize: 11, fontWeight: FontWeight.w900, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _departmentController,
                      label: 'Department',
                      hint: 'e.g. Mathematics, Science',
                      icon: Icons.business_outlined,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _specializationController,
                      label: 'Specialization',
                      hint: 'e.g. Physics, Literature',
                      icon: Icons.science_outlined,
                    ),

                    const SizedBox(height: 30),
                    const Text(
                      "ACCOUNT SECURITY",
                      style: TextStyle(letterSpacing: 1.5, fontSize: 11, fontWeight: FontWeight.w900, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _passwordController,
                      label: 'Password *',
                      hint: '••••••••',
                      icon: Icons.key_rounded,
                      isObscure: true,
                      validator: (v) {
                        if (v!.isEmpty) return 'Password is required';
                        if (v.length < 6) return 'Minimum 6 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _confirmPasswordController,
                      label: 'Confirm Password *',
                      hint: '••••••••',
                      icon: Icons.shield_rounded,
                      isObscure: true,
                      validator: (v) {
                        if (v!.isEmpty) return 'Please confirm password';
                        if (v != _passwordController.text) return 'Passwords do not match';
                        return null;
                      },
                    ),

                    const SizedBox(height: 40),

                    _isLoading
                        ? const Center(child: CircularProgressIndicator(color: navyPrimary))
                        : SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton(
                        onPressed: _registerTeacher,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: navyPrimary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          elevation: 4,
                        ),
                        child: const Text(
                          'REGISTER TEACHER',
                          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1, fontSize: 16),
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Help text
                    Center(
                      child: Text(
                        'All fields marked with * are required',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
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

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool isObscure = false,
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: isObscure,
      keyboardType: keyboard,
      style: const TextStyle(fontWeight: FontWeight.w600, color: navyDark),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: navyPrimary),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.blueGrey.withOpacity(0.1), width: 1),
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
      validator: validator,
    );
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _departmentController.dispose();
    _specializationController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }
}