import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../config.dart';

// Theme Constants
const Color navyPrimary = Color(0xFF1A237E);
const Color navyDark = Color(0xFF0D1240);
const Color azureAccent = Color(0xFF00B0FF);
const Color iceWhite = Color(0xFFF4F7FA);
const Color kSuccess = Color(0xFF00C853);
const Color kWarning = Color(0xFFFFA000);
const Color kError = Color(0xFFD50000);

class TeacherAnnouncementScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const TeacherAnnouncementScreen({super.key, required this.user});

  @override
  State<TeacherAnnouncementScreen> createState() => _TeacherAnnouncementScreenState();
}

class _TeacherAnnouncementScreenState extends State<TeacherAnnouncementScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _storage = const FlutterSecureStorage();

  List<Map<String, dynamic>> _classes = [];
  int? _selectedClassId;
  String _selectedPriority = 'normal';
  bool _targetAll = true; // Default to all classes
  DateTime? _expiryDate;
  bool _isLoading = false;
  bool _isLoadingClasses = true;
  String? _classesError;

  final List<String> _priorities = ['high', 'normal', 'low'];

  @override
  void initState() {
    super.initState();
    _fetchClasses();
  }

  // FIXED: Proper class fetching with error handling
  Future<void> _fetchClasses() async {
    setState(() {
      _isLoadingClasses = true;
      _classesError = null;
    });

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        setState(() {
          _classesError = 'Authentication required';
          _isLoadingClasses = false;
        });
        return;
      }

      print('Fetching classes for teacher...'); // Debug log

      // Use the correct endpoint for teacher's classes
      final response = await http.get(
        Uri.parse('${Config.apiBaseUrl}/api/classes'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      print('Classes response status: ${response.statusCode}'); // Debug log
      print('Classes response body: ${response.body}'); // Debug log

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _classes = List<Map<String, dynamic>>.from(data);
          _isLoadingClasses = false;
        });
        print('Loaded ${_classes.length} classes'); // Debug log
      } else {
        setState(() {
          _classesError = 'Failed to load classes (${response.statusCode})';
          _isLoadingClasses = false;
        });
      }
    } catch (e) {
      print('Error fetching classes: $e'); // Debug log
      setState(() {
        _classesError = 'Network error: $e';
        _isLoadingClasses = false;
      });
    }
  }

  Future<void> _postAnnouncement() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) throw Exception('No token');

      final Map<String, dynamic> body = {
        'title': _titleController.text.trim(),
        'content': _contentController.text.trim(),
        'priority': _selectedPriority,
        'target_all': _targetAll,
      };

      if (!_targetAll && _selectedClassId != null) {
        body['class_id'] = _selectedClassId;
      } else if (!_targetAll && _selectedClassId == null) {
        _showSnackBar('Please select a class', isError: true);
        setState(() => _isLoading = false);
        return;
      }

      if (_expiryDate != null) {
        body['expires_at'] = _expiryDate!.toIso8601String();
      }

      print('Posting announcement: $body'); // Debug log

      final response = await http.post(
        Uri.parse('${Config.apiBaseUrl}/api/teacher/announcements'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      ).timeout(const Duration(seconds: 10));

      print('Response status: ${response.statusCode}'); // Debug log
      print('Response body: ${response.body}'); // Debug log

      if (response.statusCode == 200 || response.statusCode == 201) {
        _showSnackBar('Announcement posted successfully!', isSuccess: true);
        _clearForm();
      } else {
        String errorMessage = 'Failed to post announcement';
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? errorMessage;
        } catch (_) {}
        _showSnackBar(errorMessage, isError: true);
      }
    } catch (e) {
      _showSnackBar('Error: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _clearForm() {
    _titleController.clear();
    _contentController.clear();
    setState(() {
      _selectedClassId = null;
      _selectedPriority = 'normal';
      _targetAll = true;
      _expiryDate = null;
    });
  }

  void _showSnackBar(String message, {bool isError = false, bool isSuccess = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? kError : (isSuccess ? kSuccess : navyPrimary),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      appBar: AppBar(
        backgroundColor: navyPrimary,
        title: const Text('Post Announcement', style: TextStyle(color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history, color: Colors.white),
            onPressed: _viewAnnouncementHistory,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              _buildTitleField(),
              const SizedBox(height: 20),
              _buildContentField(),
              const SizedBox(height: 20),
              _buildTargetSelector(),
              const SizedBox(height: 20),
              _buildPrioritySelector(),
              const SizedBox(height: 20),
              _buildExpiryPicker(),
              const SizedBox(height: 30),
              _buildSubmitButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [navyPrimary, navyDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: azureAccent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.campaign, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Create Announcement',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Reach students instantly',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitleField() {
    return TextFormField(
      controller: _titleController,
      style: const TextStyle(color: navyDark),
      decoration: InputDecoration(
        labelText: 'Announcement Title *',
        hintText: 'e.g., Holiday Notice, Assignment Deadline',
        prefixIcon: Icon(Icons.title, color: azureAccent),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: azureAccent.withOpacity(0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: azureAccent, width: 2),
        ),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Please enter a title';
        }
        return null;
      },
    );
  }

  Widget _buildContentField() {
    return TextFormField(
      controller: _contentController,
      maxLines: 5,
      style: const TextStyle(color: navyDark),
      decoration: InputDecoration(
        labelText: 'Announcement Content *',
        hintText: 'Write your announcement here...',
        prefixIcon: Icon(Icons.description, color: azureAccent),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: azureAccent.withOpacity(0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: azureAccent, width: 2),
        ),
        alignLabelWithHint: true,
      ),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Please enter announcement content';
        }
        return null;
      },
    );
  }

  // FIXED: Better class selector with loading states
  Widget _buildTargetSelector() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: azureAccent.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Target Audience',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: navyDark,
            ),
          ),
          const SizedBox(height: 12),
          // Target All toggle
          Row(
            children: [
              Expanded(
                child: const Text(
                  'Announce to all classes',
                  style: TextStyle(fontSize: 14),
                ),
              ),
              Switch(
                value: _targetAll,
                onChanged: (value) {
                  setState(() {
                    _targetAll = value;
                    if (_targetAll) {
                      _selectedClassId = null;
                    }
                  });
                },
                activeColor: azureAccent,
              ),
            ],
          ),
          if (!_targetAll) ...[
            const Divider(),
            const SizedBox(height: 12),
            _buildClassDropdown(),
          ],
        ],
      ),
    );
  }

  // FIXED: Separate widget for class dropdown with proper loading
  Widget _buildClassDropdown() {
    if (_isLoadingClasses) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_classesError != null) {
      return Column(
        children: [
          Text(
            _classesError!,
            style: const TextStyle(color: kError, fontSize: 12),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _fetchClasses,
            style: ElevatedButton.styleFrom(
              backgroundColor: azureAccent,
              foregroundColor: navyDark,
            ),
            child: const Text('Retry'),
          ),
        ],
      );
    }

    if (_classes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: iceWhite,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            const Text(
              'No classes found',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Text(
              'You need to be assigned to classes first',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return DropdownButtonFormField<int?>(
      value: _selectedClassId,
      hint: const Text('Select a class'),
      isExpanded: true,
      items: [
        ..._classes.map((cls) {
          return DropdownMenuItem<int?>(
            value: cls['id'],
            child: Text(
              cls['name'] ?? 'Unknown Class',
              style: const TextStyle(fontSize: 14),
            ),
          );
        }),
      ],
      onChanged: (value) {
        setState(() {
          _selectedClassId = value;
        });
      },
      decoration: InputDecoration(
        prefixIcon: Icon(Icons.class_, color: azureAccent),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        filled: true,
        fillColor: iceWhite,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      validator: (value) {
        if (!_targetAll && value == null) {
          return 'Please select a class';
        }
        return null;
      },
    );
  }

  Widget _buildPrioritySelector() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: azureAccent.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Priority Level',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: navyDark,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildPriorityOption('low', 'Low', Colors.green),
              const SizedBox(width: 8),
              _buildPriorityOption('normal', 'Normal', azureAccent),
              const SizedBox(width: 8),
              _buildPriorityOption('high', 'High', kError),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPriorityOption(String value, String label, Color color) {
    bool isSelected = _selectedPriority == value;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedPriority = value;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? color : color.withOpacity(0.3),
              width: 1,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isSelected ? Colors.white : color,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpiryPicker() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: azureAccent.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Expiry Date (Optional)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: navyDark,
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: _expiryDate ?? DateTime.now().add(const Duration(days: 7)),
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (date != null) {
                setState(() {
                  _expiryDate = date;
                });
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: iceWhite,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.calendar_today, color: azureAccent, size: 18),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _expiryDate == null
                          ? 'No expiry date'
                          : 'Expires on: ${_expiryDate!.day}/${_expiryDate!.month}/${_expiryDate!.year}',
                      style: TextStyle(
                        color: _expiryDate == null ? Colors.grey : navyDark,
                      ),
                    ),
                  ),
                  if (_expiryDate != null)
                    IconButton(
                      icon: const Icon(Icons.clear, color: kError, size: 18),
                      onPressed: () {
                        setState(() {
                          _expiryDate = null;
                        });
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _postAnnouncement,
        style: ElevatedButton.styleFrom(
          backgroundColor: azureAccent,
          foregroundColor: navyDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 2,
        ),
        child: _isLoading
            ? const CircularProgressIndicator(color: navyDark)
            : const Text(
          'POST ANNOUNCEMENT',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  void _viewAnnouncementHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TeacherAnnouncementHistoryScreen(user: widget.user),
      ),
    );
  }
}

// Teacher Announcement History Screen (unchanged, but ensure imports are correct)
class TeacherAnnouncementHistoryScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const TeacherAnnouncementHistoryScreen({super.key, required this.user});

  @override
  State<TeacherAnnouncementHistoryScreen> createState() => _TeacherAnnouncementHistoryScreenState();
}

class _TeacherAnnouncementHistoryScreenState extends State<TeacherAnnouncementHistoryScreen> {
  final _storage = const FlutterSecureStorage();
  List<dynamic> _announcements = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchAnnouncements();
  }

  Future<void> _fetchAnnouncements() async {
    setState(() => _isLoading = true);
    try {
      final token = await _storage.read(key: 'jwt');
      final response = await http.get(
        Uri.parse('${Config.apiBaseUrl}/api/teacher/announcements'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        setState(() {
          _announcements = data['announcements'] ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching announcements: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteAnnouncement(int id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Announcement'),
        content: const Text('Are you sure you want to delete this announcement?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: kError),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final token = await _storage.read(key: 'jwt');
      final response = await http.delete(
        Uri.parse('${Config.apiBaseUrl}/api/teacher/announcements/$id'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        _showSnackBar('Announcement deleted', isSuccess: true);
        _fetchAnnouncements();
      }
    } catch (e) {
      _showSnackBar('Error deleting announcement', isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false, bool isSuccess = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? kError : (isSuccess ? kSuccess : navyPrimary),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Color _getPriorityColor(String priority) {
    switch (priority) {
      case 'high':
        return kError;
      case 'low':
        return Colors.green;
      default:
        return azureAccent;
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return '';
    try {
      final date = DateTime.parse(dateStr).toLocal();
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return dateStr;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: iceWhite,
      appBar: AppBar(
        backgroundColor: navyPrimary,
        title: const Text('Announcement History', style: TextStyle(color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _fetchAnnouncements,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: azureAccent))
          : _announcements.isEmpty
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.campaign_outlined, size: 64, color: navyPrimary.withOpacity(0.3)),
            const SizedBox(height: 16),
            const Text(
              'No announcements yet',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap + to create your first announcement',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ],
        ),
      )
          : ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _announcements.length,
        itemBuilder: (context, index) {
          final ann = _announcements[index];
          final priorityColor = _getPriorityColor(ann['priority'] ?? 'normal');

          return Dismissible(
            key: Key(ann['id'].toString()),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              color: kError,
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            onDismissed: (_) => _deleteAnnouncement(ann['id']),
            child: Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: priorityColor.withOpacity(0.3)),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: Container(
                  width: 8,
                  height: 50,
                  decoration: BoxDecoration(
                    color: priorityColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        ann['title'] ?? 'No Title',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: priorityColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        (ann['priority'] ?? 'normal').toUpperCase(),
                        style: TextStyle(
                          color: priorityColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    Text(ann['content'] ?? ''),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.access_time, size: 14, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(
                          'Posted: ${_formatDate(ann['created_at'])}',
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        if (ann['target_all'] == true) ...[
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: azureAccent.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'All Classes',
                              style: TextStyle(fontSize: 10),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}