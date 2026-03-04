import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

// --- Global Theme Palette (Updated to match learner_login) ---
const Color darkBlue = Color(0xFF1A237E);      // Deep Primary (replaces navyPrimary)
const Color azure = Color(0xFF00B0FF);         // Action/Focus Color (replaces azureAccent)
const Color iceWhite = Color(0xFFF8FAFC);      // Background Tint (replaces iceWhite)
const Color white = Color(0xFFFFFFFF);         // Surface/Card Color

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _rememberMe = false;
  final _storage = const FlutterSecureStorage();

  // Dynamic Base URL for better connectivity
  String get baseUrl {
    if (kIsWeb) return 'http://localhost:5000';
    // Use 10.0.2.2 for Android Emulator, otherwise use your PC IP
    if (Platform.isAndroid) {
      return 'http://192.168.1.196:5000';
    }
    return 'http://192.168.1.196:5000';
  }

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  // Load saved email/password if any
  Future<void> _loadSavedCredentials() async {
    String? savedEmail = await _storage.read(key: 'staff_rem_email');
    String? savedPass = await _storage.read(key: 'staff_rem_pass');
    if (savedEmail != null && savedPass != null) {
      setState(() {
        _emailController.text = savedEmail;
        _passwordController.text = savedPass;
        _rememberMe = true;
      });
    }
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': _emailController.text.trim().toLowerCase(),
          'password': _passwordController.text,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final userData = data['user'];

        // Save Token
        await _storage.write(key: 'jwt', value: data['token']);

        // Handle "Remember Me" Logic
        if (_rememberMe) {
          await _storage.write(key: 'staff_rem_email', value: _emailController.text);
          await _storage.write(key: 'staff_rem_pass', value: _passwordController.text);
        } else {
          await _storage.delete(key: 'staff_rem_email');
          await _storage.delete(key: 'staff_rem_pass');
        }

        if (mounted) {
          // Route based on role
          String route = userData['role'] == 'admin'
              ? '/admin-dashboard'
              : '/teacher-dashboard';

          Navigator.pushReplacementNamed(
              context,
              route,
              arguments: userData
          );
        }
      } else {
        final error = json.decode(response.body)['message'] ?? 'Login failed';
        _showNotification(error, isError: true);
      }
    } catch (e) {
      debugPrint("Staff Login Error: $e");
      _showNotification('Connection error: Server unreachable.', isError: true);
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
      backgroundColor: white,  // Changed from iceWhite to white
      body: Row(
        children: [
          // REMOVED the blue container completely - now just white
          // Container(width: 12, color: darkBlue),  // <-- REMOVED THIS LINE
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
                        // Back arrow to learner login - changed colors
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new, color: darkBlue, size: 18),
                          onPressed: () => Navigator.pushReplacementNamed(context, '/learner-login'),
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
                                  const Icon(Icons.shield_outlined, size: 40, color: darkBlue),
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                "STAFF LOGIN",
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: darkBlue,  // Changed from navyDark to darkBlue
                                ),
                              ),
                              const SizedBox(height: 8),
                              // Accent line - changed from azureAccent to azure
                              Container(width: 40, height: 4, color: azure),
                            ],
                          ),
                        ),
                        const SizedBox(height: 48),
                        _buildFormalField(
                          controller: _emailController,
                          label: "EMAIL ADDRESS",
                          icon: Icons.badge_outlined,
                          keyboardType: TextInputType.emailAddress,
                          validator: (v) => (v == null || !v.contains('@')) ? 'Invalid email format' : null,
                        ),
                        const SizedBox(height: 32),
                        _buildFormalField(
                          controller: _passwordController,
                          label: "PASSWORD",
                          icon: Icons.lock_open_outlined,
                          obscure: true,
                          validator: (v) => v == null || v.isEmpty ? 'Entry required' : null,
                        ),
                        const SizedBox(height: 12),
                        // Row containing Forgot Password (left) and Remember Me (right)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            InkWell(
                              onTap: () {},
                              child: const Text(
                                "Forgot password?",
                                style: TextStyle(color: Colors.blueGrey, fontSize: 13),
                              ),
                            ),
                            // Remember Me checkbox
                            Row(
                              children: [
                                SizedBox(
                                  height: 24, width: 24,
                                  child: Checkbox(
                                    value: _rememberMe,
                                    activeColor: azure,  // Changed from navyPrimary to azure
                                    checkColor: white,
                                    side: BorderSide(color: darkBlue.withOpacity(0.3)),  // Added border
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
                            ? const Center(child: CircularProgressIndicator(color: darkBlue))  // Changed to darkBlue
                            : SizedBox(
                          width: double.infinity,
                          height: 55,
                          child: ElevatedButton(
                            onPressed: _login,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: darkBlue,  // Changed from navyDark to darkBlue
                              foregroundColor: white,    // Changed from Colors.white to white constant
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),  // Added border radius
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
                                "OFFICIAL USE ONLY",
                                style: TextStyle(fontSize: 10, letterSpacing: 1, color: Colors.grey, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    "No account? ",
                                    style: TextStyle(fontSize: 13, color: Colors.grey),
                                  ),
                                  GestureDetector(
                                    onTap: () => Navigator.pushReplacementNamed(context, '/admin-register'),
                                    child: Text(
                                      "Request Access",
                                      style: TextStyle(color: azure, fontWeight: FontWeight.bold, fontSize: 13),  // Changed to azure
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
    bool obscure = false,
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
          obscureText: obscure,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 16, color: darkBlue, fontWeight: FontWeight.w600),  // Changed to darkBlue
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            prefixIcon: Icon(icon, color: darkBlue, size: 18),  // Changed from navyPrimary to darkBlue
            prefixIconConstraints: const BoxConstraints(minWidth: 40),
            enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: darkBlue, width: 1.2),  // Changed to darkBlue
            ),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: azure, width: 2),  // Changed to azure
            ),
            errorBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.redAccent),
            ),
            hintText: obscure ? "••••••••" : "staff@progress.edu",
            hintStyle: TextStyle(color: Colors.grey.shade300, fontSize: 14),
          ),
          validator: validator,
        ),
      ],
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
}