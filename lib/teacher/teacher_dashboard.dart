import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:ophunzira/teacher/teacher_announcement_screen.dart';
import 'dart:convert';
import 'teacher_attendance_register.dart';
import 'teacher_view_report_cards.dart';
import 'teacher_fill_report_screen.dart';
import 'teacher_profile_screen.dart';
import '../../config.dart'; // Add this import

// --- Unified Theme Palette (consistent with admin screens) ---
const Color navyPrimary = Color(0xFF1A237E);      // Deep Navy
const Color navyDark = Color(0xFF0D1240);         // Darker Navy
const Color azureAccent = Color(0xFF00B0FF);      // Bright Azure
const Color iceWhite = Color(0xFFF4F7FA);         // Light background
const Color offWhite = Color(0xFFF8FAFC);         // Slightly off-white

class TeacherDashboard extends StatefulWidget {
  final Map<String, dynamic> user;
  const TeacherDashboard({super.key, required this.user});

  @override
  State<TeacherDashboard> createState() => _TeacherDashboardState();
}

class _TeacherDashboardState extends State<TeacherDashboard> {
  final _storage = const FlutterSecureStorage();
  final String baseUrl = Config.apiBaseUrl; // Use config

  int _activeClasses = 0;
  int _totalStudents = 0;
  bool _isLoadingStats = true;

  // Announcements (optional - if you want to show on teacher dashboard)
  List<dynamic> _announcements = [];
  bool _isLoadingAnnouncements = false;

  @override
  void initState() {
    super.initState();
    _fetchStats();
    _fetchAnnouncements(); // Optional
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

      // ✅ FIXED: Use the correct endpoint with /api prefix
      final classesResponse = await http.get(
        Uri.parse('$baseUrl/api/classes'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (classesResponse.statusCode == 200) {
        final List<dynamic> classesData = json.decode(classesResponse.body);
        setState(() => _activeClasses = classesData.length);

        // For total students, fetch learners for each class and sum counts
        int studentCount = 0;
        for (var classObj in classesData) {
          final classId = classObj['id'];
          // ✅ FIXED: Use correct endpoint with /api prefix
          final learnersResponse = await http.get(
            Uri.parse('$baseUrl/api/teacher/learners/$classId'),
            headers: {'Authorization': 'Bearer $token'},
          );
          if (learnersResponse.statusCode == 200) {
            final List<dynamic> learners = json.decode(learnersResponse.body);
            studentCount += learners.length;
          }
        }
        setState(() => _totalStudents = studentCount);
      } else {
        _showErrorSnackBar('Failed to load classes (${classesResponse.statusCode})');
      }
    } catch (e) {
      _showErrorSnackBar('Network error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingStats = false);
    }
  }

  // Optional: Fetch teacher's announcements
  Future<void> _fetchAnnouncements() async {
    setState(() => _isLoadingAnnouncements = true);
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('$baseUrl/api/teacher/announcements'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        setState(() {
          _announcements = data['announcements'] ?? [];
        });
      }
    } catch (e) {
      debugPrint('Error fetching announcements: $e');
    } finally {
      setState(() => _isLoadingAnnouncements = false);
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

  Future<void> _logout(BuildContext context) async {
    await _storage.delete(key: 'jwt');
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      appBar: _buildAppBar(context),
      body: RefreshIndicator(
        onRefresh: _fetchStats,
        color: azureAccent,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWelcomeBanner(),
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSectionLabel("Class Overview"),
                    const SizedBox(height: 16),
                    _buildStatRow(),
                    const SizedBox(height: 32),
                    _buildSectionLabel("Teaching Console"),
                    const SizedBox(height: 16),
                    _buildActionGrid(context),
                    const SizedBox(height: 32),
                    _buildAnnouncementsSection(), // Optional
                    const SizedBox(height: 40),
                    _buildSystemFooter(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: navyPrimary,
      elevation: 0,
      automaticallyImplyLeading: false,
      title: const Text(
        "INSTRUCTOR CONSOLE",
        style: TextStyle(
          color: Colors.white60,
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.5,
        ),
      ),
      actions: [
        IconButton(
          onPressed: () => _logout(context),
          icon: const Icon(Icons.logout_rounded, color: iceWhite, size: 22),
          tooltip: "Secure Logout",
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildWelcomeBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 32),
      decoration: BoxDecoration(
        color: navyPrimary,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(32),
          bottomRight: Radius.circular(32),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Welcome back,", style: TextStyle(color: Colors.white54, fontSize: 14)),
          const SizedBox(height: 4),
          Text(
            "Teacher. ${widget.user['username'] ?? 'User'}",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: Colors.blueGrey,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    );
  }

  Widget _buildStatRow() {
    return Row(
      children: [
        Expanded(
          child: _isLoadingStats
              ? const _MiniStat(label: "Active Classes", value: "--", icon: Icons.grid_view_rounded)
              : _MiniStat(label: "Active Classes", value: _activeClasses.toString(), icon: Icons.grid_view_rounded),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _isLoadingStats
              ? const _MiniStat(label: "Total Students", value: "--", icon: Icons.groups_rounded)
              : _MiniStat(label: "Total Students", value: _totalStudents.toString(), icon: Icons.groups_rounded),
        ),
      ],
    );
  }

  Widget _buildActionGrid(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      crossAxisCount: 2,
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      childAspectRatio: 1.1,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _ConsoleCard(
          title: "Attendance",
          icon: Icons.fact_check_rounded,
          color: azureAccent,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TeacherAttendanceScreen(user: widget.user)),
          ),
        ),
        _ConsoleCard(
          title: "Grades",
          icon: Icons.edit_note_rounded,
          color: Colors.orange,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TeacherFillReportScreen(user: widget.user)),
          ),
        ),
        _ConsoleCard(
          title: "Announcements", // NEW: Announcement button
          icon: Icons.campaign_rounded,
          color: Colors.purple,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TeacherAnnouncementScreen(user: widget.user)),
          ),
        ),
        _ConsoleCard(
          title: "Archive",
          icon: Icons.inventory_2_rounded,
          color: Colors.blueGrey,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TeacherViewReportCards(user: widget.user)),
          ),
        ),
        _ConsoleCard(
          title: "Profile",
          icon: Icons.person_rounded,
          color: Colors.teal,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TeacherProfileScreen(user: widget.user)),
          ),
        ),
      ],
    );
  }
  // Optional: Add announcements section for teachers
  Widget _buildAnnouncementsSection() {
    if (_isLoadingAnnouncements) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_announcements.isEmpty) {
      return const SizedBox.shrink(); // Hide if no announcements
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel("Your Announcements"),
        const SizedBox(height: 16),
        ..._announcements.take(2).map((ann) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: azureAccent.withOpacity(0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ann['title'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(ann['content'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
        )),
      ],
    );
  }

  Widget _buildSystemFooter() {
    return const Center(
      child: Column(
        children: [
          Divider(thickness: 0.5),
          SizedBox(height: 16),
          Text(
            "ACADEMIC SESSION 2026",
            style: TextStyle(color: Colors.black26, fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _MiniStat({required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: azureAccent, size: 24),
          const SizedBox(height: 16),
          Text(value, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: navyPrimary)),
          Text(label, style: const TextStyle(color: Colors.blueGrey, fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _ConsoleCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ConsoleCard({required this.title, required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.black.withOpacity(0.05)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: color.withOpacity(0.1),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, color: navyPrimary, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}