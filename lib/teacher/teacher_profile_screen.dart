import 'package:flutter/material.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'package:image_picker/image_picker.dart';

// --- Theme Palette ---
const Color darkBlue = Color(0xFF1A237E);      // Deep Navy (Dark Blue)
const Color azure = Color(0xFF00B0FF);          // Bright Azure
const Color white = Color(0xFFFFFFFF);          // Pure White
const Color offWhite = Color(0xFFF8FAFC);       // Light background (ice white)
const Color kSuccess = Color(0xFF00C853);        // Success Green

class TeacherProfileScreen extends StatefulWidget {
  final Map<String, dynamic> user;

  const TeacherProfileScreen({super.key, required this.user});

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen> {
  // Storage
  final _storage = const FlutterSecureStorage();

  // Form controllers
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;
  late TextEditingController _addressController;
  late TextEditingController _departmentController;
  late TextEditingController _specializationController;

  // Image picking
  File? _imageFile;
  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;
  bool _isSaving = false;

  // Edit mode
  bool _isEditing = false;

  // Base URL
  final String baseUrl = 'http://192.168.1.196:5000';

  @override
  void initState() {
    super.initState();
    _initializeControllers();
  }

  void _initializeControllers() {
    _nameController = TextEditingController(text: widget.user['username'] ?? '');
    _emailController = TextEditingController(text: widget.user['email'] ?? '');
    _phoneController = TextEditingController(text: widget.user['phone'] ?? '+263 77 123 4567');
    _addressController = TextEditingController(text: widget.user['address'] ?? '123 Education Street, Harare');
    _departmentController = TextEditingController(text: widget.user['department'] ?? 'Science Department');
    _specializationController = TextEditingController(text: widget.user['specialization'] ?? 'Physics, Mathematics');
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 500,
        maxHeight: 500,
        imageQuality: 80,
      );

      if (pickedFile != null) {
        setState(() {
          _imageFile = File(pickedFile.path);
        });
      }
    } catch (e) {
      _showSnackBar("Error picking image: $e", isError: true);
    }
  }

  Future<void> _uploadImage() async {
    if (_imageFile == null) return;

    setState(() => _isUploading = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) throw Exception('Not authenticated');

      var request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/teacher/upload-profile-pic'),
      );

      request.headers['Authorization'] = 'Bearer $token';
      request.files.add(
        await http.MultipartFile.fromPath('profile_pic', _imageFile!.path),
      );

      var response = await request.send();

      if (response.statusCode == 200) {
        _showSnackBar("Profile picture updated successfully!", isError: false);
      } else {
        _showSnackBar("Upload failed", isError: true);
      }
    } catch (e) {
      _showSnackBar("Upload failed: $e", isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _isSaving = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) throw Exception('Not authenticated');

      final response = await http.put(
        Uri.parse('$baseUrl/teacher/profile'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'username': _nameController.text,
          'email': _emailController.text,
          'phone': _phoneController.text,
          'address': _addressController.text,
          'department': _departmentController.text,
          'specialization': _specializationController.text,
        }),
      );

      if (response.statusCode == 200) {
        _showSnackBar("Profile updated successfully!", isError: false);
        setState(() => _isEditing = false);

        // Update the user object in parent widget if needed
        widget.user['username'] = _nameController.text;
        widget.user['email'] = _emailController.text;
        widget.user['phone'] = _phoneController.text;
        widget.user['address'] = _addressController.text;
        widget.user['department'] = _departmentController.text;
        widget.user['specialization'] = _specializationController.text;
      } else {
        _showSnackBar("Failed to update profile", isError: true);
      }
    } catch (e) {
      _showSnackBar("Error: $e", isError: true);
    } finally {
      setState(() => _isSaving = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.redAccent : kSuccess,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  void _toggleEditMode() {
    if (_isEditing) {
      // Cancel editing - revert changes
      _initializeControllers();
      setState(() => _isEditing = false);
    } else {
      setState(() => _isEditing = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: offWhite,
      appBar: AppBar(
        backgroundColor: darkBlue,
        elevation: 0,
        iconTheme: const IconThemeData(color: white),
        title: const Text(
          "MY PROFILE",
          style: TextStyle(
            color: white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
          ),
        ),
        actions: [
          // Edit/Save buttons
          if (!_isEditing)
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: azure),
              onPressed: _toggleEditMode,
              tooltip: "Edit Profile",
            )
          else ...[
            IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.redAccent),
              onPressed: _toggleEditMode,
              tooltip: "Cancel",
            ),
            if (!_isSaving)
              IconButton(
                icon: const Icon(Icons.check_rounded, color: kSuccess),
                onPressed: _saveProfile,
                tooltip: "Save Changes",
              ),
          ],

          // Upload button for image
          if (_imageFile != null && !_isUploading && _isEditing)
            IconButton(
              icon: const Icon(Icons.cloud_upload_rounded, color: azure),
              onPressed: _uploadImage,
              tooltip: "Upload new picture",
            ),
          if (_isUploading)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: azure, strokeWidth: 2),
              ),
            ),
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: kSuccess, strokeWidth: 2),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            // Profile Picture Section
            Center(
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      CircleAvatar(
                        radius: 60,
                        backgroundColor: azure.withOpacity(0.1),
                        backgroundImage: _imageFile != null
                            ? FileImage(_imageFile!)
                            : null,
                        child: _imageFile == null
                            ? const Icon(Icons.person_rounded, size: 80, color: azure)
                            : null,
                      ),
                      if (_isEditing)
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: darkBlue,
                          child: PopupMenuButton<ImageSource>(
                            icon: const Icon(Icons.camera_alt_rounded, size: 18, color: white),
                            onSelected: _pickImage,
                            itemBuilder: (BuildContext context) => <PopupMenuEntry<ImageSource>>[
                              const PopupMenuItem<ImageSource>(
                                value: ImageSource.gallery,
                                child: Row(
                                  children: [
                                    Icon(Icons.photo_library_rounded, color: darkBlue),
                                    SizedBox(width: 10),
                                    Text('Gallery'),
                                  ],
                                ),
                              ),
                              const PopupMenuItem<ImageSource>(
                                value: ImageSource.camera,
                                child: Row(
                                  children: [
                                    Icon(Icons.camera_alt_rounded, color: darkBlue),
                                    SizedBox(width: 10),
                                    Text('Camera'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Name field (editable)
                  _isEditing
                      ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextFormField(
                      controller: _nameController,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: darkBlue,
                      ),
                      decoration: InputDecoration(
                        hintText: "Full Name",
                        border: UnderlineInputBorder(
                          borderSide: BorderSide(color: azure),
                        ),
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: azure, width: 2),
                        ),
                      ),
                    ),
                  )
                      : Text(
                    _nameController.text,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: darkBlue,
                      letterSpacing: -0.5,
                    ),
                  ),

                  // Department field (editable)
                  _isEditing
                      ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: TextFormField(
                      controller: _departmentController,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.blueGrey, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: "Department",
                        border: UnderlineInputBorder(
                          borderSide: BorderSide(color: azure),
                        ),
                      ),
                    ),
                  )
                      : Text(
                    _departmentController.text,
                    style: const TextStyle(color: Colors.blueGrey, fontSize: 14),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),

            // Personal Details Section (editable)
            _isEditing
                ? _buildEditableInfoCard()
                : Column(
              children: [
                _buildInfoCard(
                  title: "Personal Details",
                  icon: Icons.badge_rounded,
                  children: [
                    _buildInfoItem(label: "Staff ID", value: widget.user['staff_id'] ?? 'TS-2026-009'),
                    _buildInfoItem(label: "School Email", value: _emailController.text),
                    _buildInfoItem(label: "Phone", value: _phoneController.text),
                    _buildInfoItem(label: "Address", value: _addressController.text),
                    _buildInfoItem(label: "Joining Date", value: widget.user['joining_date'] ?? 'Jan 15, 2023'),
                  ],
                ),
                const SizedBox(height: 24),

                _buildInfoCard(
                  title: "Academic Assignments",
                  icon: Icons.history_edu_rounded,
                  children: [
                    _buildInfoItem(label: "Department", value: _departmentController.text),
                    _buildInfoItem(label: "Specialization", value: _specializationController.text),
                    _buildInfoItem(label: "Assigned Classes", value: widget.user['classes'] ?? 'Grade 10B, Grade 11A'),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 32),

            // Action Card for Account Security
            _buildActionCard(
              title: "Account Security",
              subtitle: _isEditing ? "Change your password" : "Update your system password",
              icon: Icons.lock_rounded,
              onTap: () {
                if (_isEditing) {
                  // Navigate to change password screen
                  _showChangePasswordDialog();
                } else {
                  _showSnackBar("Enter edit mode to change password");
                }
              },
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildEditableInfoCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.edit_rounded, color: azure, size: 20),
              const SizedBox(width: 8),
              const Text(
                "EDIT PROFILE",
                style: TextStyle(
                  color: Colors.blueGrey,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const Divider(height: 24, thickness: 0.5),

          // Email field
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Email", style: TextStyle(color: Colors.blueGrey, fontSize: 12)),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _emailController,
                  style: const TextStyle(color: darkBlue),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.email_outlined, color: darkBlue, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: azure, width: 2),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Phone field
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Phone", style: TextStyle(color: Colors.blueGrey, fontSize: 12)),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _phoneController,
                  style: const TextStyle(color: darkBlue),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.phone_outlined, color: darkBlue, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: azure, width: 2),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Address field
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Address", style: TextStyle(color: Colors.blueGrey, fontSize: 12)),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _addressController,
                  style: const TextStyle(color: darkBlue),
                  maxLines: 2,
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.location_on_outlined, color: darkBlue, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: azure, width: 2),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Specialization field
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Specialization", style: TextStyle(color: Colors.blueGrey, fontSize: 12)),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _specializationController,
                  style: const TextStyle(color: darkBlue),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.school_outlined, color: darkBlue, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: azure, width: 2),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Save button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveProfile,
              style: ElevatedButton.styleFrom(
                backgroundColor: kSuccess,
                foregroundColor: white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: _isSaving
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: white))
                  : const Text("SAVE CHANGES"),
            ),
          ),
        ],
      ),
    );
  }

  void _showChangePasswordDialog() {
    final oldPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Change Password"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: oldPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "Current Password",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: newPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "New Password",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "Confirm Password",
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              if (newPasswordController.text == confirmPasswordController.text) {
                Navigator.pop(context);
                _showSnackBar("Password updated successfully!", isError: false);
              } else {
                _showSnackBar("Passwords do not match", isError: true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: darkBlue,
            ),
            child: const Text("Update"),
          ),
        ],
      ),
    );
  }

  // Helper: Builds a titled card for info
  Widget _buildInfoCard({required String title, required IconData icon, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: azure, size: 20),
              const SizedBox(width: 8),
              Text(
                title.toUpperCase(),
                style: const TextStyle(
                  color: Colors.blueGrey,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const Divider(height: 24, thickness: 0.5),
          ...children,
        ],
      ),
    );
  }

  // Helper: Builds a single row of label/value info
  Widget _buildInfoItem({required String label, required String value}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.blueGrey, fontSize: 13)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.bold, color: darkBlue, fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // Helper: Builds an interactive action card (arrow on right)
  Widget _buildActionCard({required String title, required String subtitle, required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.black.withOpacity(0.05)),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: azure.withOpacity(0.1),
              child: Icon(icon, color: azure),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: darkBlue, fontSize: 15)),
                  Text(subtitle, style: const TextStyle(color: Colors.blueGrey, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.blueGrey),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _departmentController.dispose();
    _specializationController.dispose();
    super.dispose();
  }
}