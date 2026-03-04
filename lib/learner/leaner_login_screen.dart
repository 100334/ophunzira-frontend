import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'learners_dashboard.dart';

// --- Global Theme Palette ---
const Color darkBlue = Color(0xFF1A237E);      // Deep Primary
const Color azure = Color(0xFF00B0FF);         // Action/Focus Color
const Color iceWhite = Color(0xFFF8FAFC);      // Background Tint
const Color white = Color(0xFFFFFFFF);         // Surface/Card Color

class LearnerLoginScreen extends StatefulWidget {
  const LearnerLoginScreen({super.key});

  @override
  State<LearnerLoginScreen> createState() => _LearnerLoginScreenState();
}

class _LearnerLoginScreenState extends State<LearnerLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _regNumberController = TextEditingController();
  bool _isLoading = false;
  bool _rememberMe = false;
  final _storage = const FlutterSecureStorage();

  String get baseUrl {
    if (kIsWeb) return 'http://localhost:5000';
    return 'http://192.168.1.196:5000';
  }

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  Future<void> _loadSavedCredentials() async {
    try {
      String? savedUser = await _storage.read(key: 'rem_user');
      String? savedReg = await _storage.read(key: 'rem_reg');
      if (savedUser != null && savedReg != null) {
        setState(() {
          _usernameController.text = savedUser;
          _regNumberController.text = savedReg;
          _rememberMe = true;
        });
      }
    } catch (e) {
      debugPrint('Error loading saved credentials: $e');
    }
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    final navigator = Navigator.of(context);

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/learner-login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'username': _usernameController.text.trim().toLowerCase(),
          'registrationNumber': _regNumberController.text.trim(),
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final Map<String, dynamic> userData = data['user'];
        await _storage.write(key: 'jwt', value: data['token']);

        if (_rememberMe) {
          await _storage.write(key: 'rem_user', value: _usernameController.text);
          await _storage.write(key: 'rem_reg', value: _regNumberController.text);
        } else {
          await _storage.delete(key: 'rem_user');
          await _storage.delete(key: 'rem_reg');
        }

        if (mounted) {
          navigator.pushReplacement(
            MaterialPageRoute(builder: (context) => LearnerDashboard(user: userData)),
          );
        }
      } else {
        final error = json.decode(response.body)['message'] ?? 'Login failed';
        _showNotification(error, isError: true);
      }
    } catch (e) {
      _showNotification('Connection error. Please try again.', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showNotification(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: isError ? Colors.redAccent : darkBlue,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: white,
      body: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 40),
                        // Forward arrow on the far right
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_forward_ios_rounded, color: darkBlue, size: 18),
                              onPressed: () => Navigator.pushReplacementNamed(context, '/login'),
                              tooltip: 'Go to Staff Login',
                            ),
                          ],
                        ),
                        Center(
                          child: Column(
                            children: [
                              Container(
                                height: 90, width: 90, padding: const EdgeInsets.all(15),
                                decoration: BoxDecoration(
                                  color: white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: darkBlue.withOpacity(0.15),
                                      blurRadius: 20,
                                      offset: const Offset(0, 10),
                                    )
                                  ],
                                ),
                                child: Image.asset(
                                  'res/logo.png',
                                  errorBuilder: (context, error, stackTrace) =>
                                  const Icon(Icons.school_rounded, size: 40, color: darkBlue),
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                "STUDENT LOGIN",
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: darkBlue,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(width: 40, height: 4, color: azure),
                            ],
                          ),
                        ),
                        const SizedBox(height: 48),
                        _buildFormalField(
                          controller: _usernameController,
                          label: "USERNAME",
                          icon: Icons.person_outline_rounded,
                          hint: "Enter your full name",
                          validator: (v) => v == null || v.isEmpty ? 'Username required' : null,
                        ),
                        const SizedBox(height: 32),
                        _buildFormalField(
                          controller: _regNumberController,
                          label: "REGISTRATION NUMBER",
                          icon: Icons.badge_outlined,
                          hint: "PROG-XXXXX",
                          validator: (v) => v == null || v.isEmpty ? 'Registration number required' : null,
                        ),
                        const SizedBox(height: 12),
                        // Remember Me row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  height: 24, width: 24,
                                  child: Checkbox(
                                    value: _rememberMe,
                                    activeColor: azure,
                                    checkColor: white,
                                    side: BorderSide(color: darkBlue.withOpacity(0.3)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                    onChanged: (v) => setState(() => _rememberMe = v!),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  "Remember me",
                                  style: TextStyle(color: Colors.blueGrey, fontSize: 13, fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 48),
                        _isLoading
                            ? const Center(child: CircularProgressIndicator(color: darkBlue))
                            : SizedBox(
                          width: double.infinity,
                          height: 55,
                          child: ElevatedButton(
                            onPressed: _login,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: darkBlue,
                              foregroundColor: white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                              elevation: 0,
                            ),
                            child: const Text(
                              'LOGIN',
                              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 60),
                        Center(
                          child: Column(
                            children: [
                              const Text(
                                "STUDENT ACCESS ONLY",
                                style: TextStyle(fontSize: 10, letterSpacing: 1, color: Colors.grey, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    "Lost credentials? ",
                                    style: TextStyle(fontSize: 13, color: Colors.grey),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      _showNotification('Contact your class teacher');
                                    },
                                    child: Text(
                                      "Contact Admin",
                                      style: TextStyle(color: azure, fontWeight: FontWeight.bold, fontSize: 13),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormalField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hint,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: Colors.blueGrey,
            letterSpacing: 1.2,
          ),
        ),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 16, color: darkBlue, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            prefixIcon: Icon(icon, color: darkBlue, size: 18),
            prefixIconConstraints: const BoxConstraints(minWidth: 40),
            enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: darkBlue, width: 1.2),
            ),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: azure, width: 2),
            ),
            errorBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.redAccent),
            ),
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey.shade300, fontSize: 14),
          ),
          validator: validator,
        ),
      ],
    );
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _regNumberController.dispose();
    super.dispose();
  }
}