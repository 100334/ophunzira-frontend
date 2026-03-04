import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'admin_class_management.dart';
import 'register_teacher_screen.dart';
import 'security_logs.dart';
import '../../config.dart'; // 👈 Import the config file

// --- Refined Theme Palette ---
const Color navyDark = Color(0xFF0A192F);       // Deep Midnight Navy
const Color navyPrimary = Color(0xFF172A45);    // Soft Navy
const Color azureAccent = Color(0xFF007BFF);    // Vibrant Azure Blue
const Color azureLight = Color(0xFFE3F2FD);     // Pale Azure Mist
const Color iceWhite = Color(0xFFF8FAFC);       // Crisp Studio White

class AdminDashboard extends StatefulWidget {
  final Map<String, dynamic> user;
  const AdminDashboard({super.key, required this.user});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final _storage = const FlutterSecureStorage();

  // 👇 Use Config for API base URL
  String get baseUrl => Config.apiBaseUrl;

  int _learnersCount = 0;
  int _teachersCount = 0;
  int _classesCount = 0;
  bool _isLoadingStats = true;

  @override
  void initState() {
    super.initState();
    _fetchStats();
  }

  Future<void> _fetchStats() async {
    setState(() => _isLoadingStats = true);
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        _showErrorSnackBar('Not authenticated');
        setState(() => _isLoadingStats = false);
        return;
      }

      // 👇 Use Config.getEndpoint for consistent API paths
      final response = await http.get(
        Uri.parse(Config.getEndpoint('/admin/stats')),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _learnersCount = data['learners'] ?? 0;
          _teachersCount = data['teachers'] ?? 0;
          _classesCount = data['classes'] ?? 0;
        });
      } else {
        _showErrorSnackBar('Failed to load stats (${response.statusCode})');
      }
    } catch (e) {
      _showErrorSnackBar('Network error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingStats = false);
    }
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _logout() async {
    // Clear stored credentials
    await _storage.delete(key: 'jwt');
    await _storage.delete(key: 'staff_rem_email');
    await _storage.delete(key: 'staff_rem_pass');

    if (mounted) {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      body: RefreshIndicator(
        onRefresh: _fetchStats,
        color: azureAccent,
        child: Stack(
          children: [
            // 1. Subtle Azure Background Glow
            Positioned(
              top: -50,
              left: -50,
              child: CircleAvatar(
                radius: 120,
                backgroundColor: azureAccent.withValues(alpha: 0.05),
              ),
            ),
            SafeArea(
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // 2. Elegant Header with Logout Button
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "ADMINISTRATION",
                                style: TextStyle(
                                  letterSpacing: 1.5,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: azureAccent,
                                ),
                              ),
                              Text(
                                "Hello, ${widget.user['username'] ?? 'Admin'}",
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: navyDark,
                                ),
                              ),
                            ],
                          ),
                          _buildLogoutButton(context),
                        ],
                      ),
                    ),
                  ),

                  // 3. The "Power Card" (Navy & Azure Gradient) with live stats
                  SliverToBoxAdapter(
                    child: Container(
                      margin: const EdgeInsets.all(24),
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [navyDark, Color(0xFF1E3A8A)], // Navy to Deep Azure
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: navyDark.withValues(alpha: 0.2),
                            blurRadius: 15,
                            offset: const Offset(0, 8),
                          )
                        ],
                      ),
                      child: _isLoadingStats
                          ? const Center(child: CircularProgressIndicator(color: Colors.white))
                          : Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _HeroStat(label: "Learners", value: _learnersCount.toString()),
                              _HeroStat(label: "Teachers", value: _teachersCount.toString()),
                              _HeroStat(label: "Classes", value: _classesCount.toString()),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Divider(color: Colors.white10, thickness: 1),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(color: Colors.greenAccent, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                "SYSTEM ONLINE",
                                style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1),
                              )
                            ],
                          )
                        ],
                      ),
                    ),
                  ),

                  // 4. Action Grid/List
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 16),
                          child: Text(
                            "CORE MANAGEMENT",
                            style: TextStyle(
                              letterSpacing: 1.2,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.blueGrey,
                            ),
                          ),
                        ),
                        _ManagementTile(
                          title: "Register a Teacher",
                          subtitle: "Onboard new Teachers",
                          icon: Icons.assignment_ind_outlined,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => RegisterTeacherScreen(user: widget.user)),
                          ),
                        ),
                        _ManagementTile(
                          title: "Class Management",
                          subtitle: "Manage subjects and classes",
                          icon: Icons.account_tree_outlined,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => AdminClassManagement(user: widget.user)),
                          ),
                        ),
                        _ManagementTile(
                          title: "Register a student",
                          subtitle: "Enroll & view learners",
                          icon: Icons.school_outlined,
                          onTap: () => Navigator.pushNamed(context, '/register-learner'),
                        ),
                        _ManagementTile(
                          title: "Security Logs",
                          subtitle: "Audit system activity",
                          icon: Icons.admin_panel_settings_outlined,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => SecurityLogsScreen(user: widget.user)),
                          ),
                        ),
                        const SizedBox(height: 30),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Logout button instead of back button
  Widget _buildLogoutButton(BuildContext context) {
    return GestureDetector(
      onTap: _logout,
      child: Container(
        height: 45,
        width: 45,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: azureLight),
          boxShadow: [
            BoxShadow(color: azureAccent.withValues(alpha: 0.1), blurRadius: 10, offset: const Offset(0, 4))
          ],
        ),
        child: const Icon(Icons.logout_rounded, color: azureAccent, size: 22),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label, value;
  const _HeroStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _ManagementTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _ManagementTile({required this.title, required this.subtitle, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: navyDark.withValues(alpha: 0.03),
            blurRadius: 15,
            offset: const Offset(0, 5),
          )
        ],
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        leading: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: azureLight,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: azureAccent, size: 24),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, color: navyDark, fontSize: 15),
        ),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.blueGrey, fontSize: 12)),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.black12, size: 16),
      ),
    );
  }
}