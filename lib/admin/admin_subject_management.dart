import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// --- Global Theme Palette ---
const Color navyPrimary = Color(0xFF1A237E);
const Color navyDark = Color(0xFF0D1240);
const Color azureAccent = Color(0xFF00B0FF);
const Color iceWhite = Color(0xFFF4F7FA);
const Color lightSlate = Color(0xFFF1F5F9);

class AdminSubjectManagement extends StatefulWidget {
  final Map<String, dynamic> user;
  final int classId;
  final String className;
  const AdminSubjectManagement({
    super.key,
    required this.user,
    required this.classId,
    required this.className,
  });

  @override
  State<AdminSubjectManagement> createState() => _AdminSubjectManagementState();
}

class _AdminSubjectManagementState extends State<AdminSubjectManagement> {
  final _storage = const FlutterSecureStorage();
  final String baseUrl = 'http://192.168.1.196:5000';

  List<Map<String, dynamic>> _subjects = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchSubjects();
  }

  // ==================== API LOGIC ====================

  Future<void> _fetchSubjects() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        setState(() { _error = 'Authentication token missing'; _isLoading = false; });
        return;
      }
      final response = await http.get(
        Uri.parse('$baseUrl/admin/subjects/${widget.classId}'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _subjects = data.cast<Map<String, dynamic>>();
          _isLoading = false;
        });
      } else {
        setState(() { _error = 'Failed to load subjects (${response.statusCode})'; _isLoading = false; });
      }
    } catch (e) {
      setState(() { _error = 'Network error: $e'; _isLoading = false; });
    }
  }

  // ==================== UI HELPERS ====================

  InputDecoration _inputStyle(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: navyPrimary.withOpacity(0.7), size: 20),
      labelStyle: const TextStyle(color: navyPrimary, fontWeight: FontWeight.w500),
      filled: true,
      fillColor: Colors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: navyPrimary.withOpacity(0.2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: azureAccent, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }

  Future<void> _addSubject() async {
    final nameController = TextEditingController();
    final marksController = TextEditingController();
    final orderController = TextEditingController(
      text: (_subjects.length + 1).toString(), // auto‑increment
    );
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: azureAccent.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.menu_book_rounded, color: navyPrimary, size: 28),
              ),
              const SizedBox(height: 16),
              const Text(
                'Add New Subject',
                style: TextStyle(color: navyDark, fontWeight: FontWeight.w900, fontSize: 20),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: _inputStyle('Subject Name', Icons.subject),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: marksController,
                    keyboardType: TextInputType.number,
                    decoration: _inputStyle('Total Marks', Icons.grade),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: orderController,
                    keyboardType: TextInputType.number,
                    decoration: _inputStyle('Display Order', Icons.sort),
                  ),
                  if (isSaving)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: CircularProgressIndicator(color: navyPrimary),
                    ),
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel', style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.bold)),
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
                    onPressed: isSaving ? null : () async {
                      setStateDialog(() => isSaving = true);
                      final name = nameController.text.trim();
                      final total = int.tryParse(marksController.text);
                      final order = int.tryParse(orderController.text);

                      if (name.isEmpty || total == null || order == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please fill all fields correctly'), backgroundColor: Colors.red),
                        );
                        setStateDialog(() => isSaving = false);
                        return;
                      }
                      try {
                        final token = await _storage.read(key: 'jwt');
                        final response = await http.post(
                          Uri.parse('$baseUrl/admin/subjects'),
                          headers: {
                            'Authorization': 'Bearer $token',
                            'Content-Type': 'application/json',
                          },
                          body: json.encode({
                            'name': name,
                            'class_id': widget.classId,
                            'total_marks': total,
                            'display_order': order,
                          }),
                        );
                        if (response.statusCode == 201) {
                          Navigator.pop(context);
                          _fetchSubjects();
                        } else {
                          setStateDialog(() => isSaving = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error: ${response.body}'), backgroundColor: Colors.red),
                          );
                        }
                      } catch (e) {
                        setStateDialog(() => isSaving = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Network error: $e'), backgroundColor: Colors.red),
                        );
                      }
                    },
                    child: const Text('Save Subject', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editSubject(Map<String, dynamic> subject) async {
    final nameController = TextEditingController(text: subject['name']);
    final marksController = TextEditingController(text: subject['total_marks'].toString());
    final orderController = TextEditingController(text: subject['display_order']?.toString() ?? '1');
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: azureAccent.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.edit, color: navyPrimary, size: 28),
              ),
              const SizedBox(height: 16),
              const Text(
                'Edit Subject',
                style: TextStyle(color: navyDark, fontWeight: FontWeight.w900, fontSize: 20),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameController, decoration: _inputStyle('Subject Name', Icons.subject)),
              const SizedBox(height: 16),
              TextField(controller: marksController, keyboardType: TextInputType.number, decoration: _inputStyle('Total Marks', Icons.grade)),
              const SizedBox(height: 16),
              TextField(controller: orderController, keyboardType: TextInputType.number, decoration: _inputStyle('Display Order', Icons.sort)),
              if (isSaving) const Padding(
                padding: EdgeInsets.only(top: 16),
                child: CircularProgressIndicator(color: navyPrimary),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel', style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.bold)),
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
                    onPressed: isSaving ? null : () async {
                      setStateDialog(() { isSaving = true; });
                      final name = nameController.text.trim();
                      final total = int.tryParse(marksController.text);
                      final order = int.tryParse(orderController.text);

                      if (name.isEmpty || total == null || order == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please fill all fields correctly'), backgroundColor: Colors.red),
                        );
                        setStateDialog(() { isSaving = false; });
                        return;
                      }
                      try {
                        final token = await _storage.read(key: 'jwt');
                        final response = await http.put(
                          Uri.parse('$baseUrl/admin/subjects/${subject['id']}'),
                          headers: {
                            'Authorization': 'Bearer $token',
                            'Content-Type': 'application/json',
                          },
                          body: json.encode({
                            'name': name,
                            'total_marks': total,
                            'display_order': order,
                          }),
                        );
                        if (response.statusCode == 200) {
                          Navigator.pop(context);
                          _fetchSubjects();
                        } else {
                          setStateDialog(() { isSaving = false; });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error: ${response.body}'), backgroundColor: Colors.red),
                          );
                        }
                      } catch (e) {
                        setStateDialog(() { isSaving = false; });
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Network error: $e'), backgroundColor: Colors.red),
                        );
                      }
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

  Future<void> _deleteSubject(int id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Confirm Delete', style: TextStyle(color: navyDark, fontWeight: FontWeight.bold)),
        content: const Text('Delete this subject? This will affect all report cards using it.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.blueGrey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final token = await _storage.read(key: 'jwt');
      final response = await http.delete(
        Uri.parse('$baseUrl/admin/subjects/$id'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        _fetchSubjects();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: ${response.body}'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Network error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // ==================== BUILD ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      appBar: AppBar(
        title: const Text('Curriculum Management', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: navyPrimary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle, size: 28),
            onPressed: _addSubject,
          ),
        ],
      ),
      body: Column(
        children: [
          // Class header info
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: navyPrimary.withOpacity(0.05),
            child: Row(
              children: [
                const Icon(Icons.class_outlined, color: navyPrimary),
                const SizedBox(width: 12),
                Text(
                  'Managing Subjects for: ${widget.className}',
                  style: const TextStyle(color: navyPrimary, fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
          ),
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
                    Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: _fetchSubjects,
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
                : _subjects.isEmpty
                ? const Center(child: Text('No subjects yet. Tap + to add.'))
                : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _subjects.length,
              itemBuilder: (context, index) {
                final subject = _subjects[index];
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 2,
                  child: ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: navyPrimary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          subject['display_order']?.toString() ?? (index + 1).toString(),
                          style: const TextStyle(color: navyPrimary, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    title: Text(subject['name'], style: const TextStyle(fontWeight: FontWeight.bold, color: navyDark)),
                    subtitle: Text('Max Score: ${subject['total_marks']}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildActionButton(
                          icon: Icons.edit,
                          color: navyPrimary,
                          onPressed: () => _editSubject(subject),
                        ),
                        const SizedBox(width: 8),
                        _buildActionButton(
                          icon: Icons.delete,
                          color: Colors.red,
                          onPressed: () => _deleteSubject(subject['id']),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({required IconData icon, required Color color, required VoidCallback onPressed}) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }
}