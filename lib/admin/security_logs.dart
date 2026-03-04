import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config.dart'; // Add this import

// Theme Constants
const Color navyPrimary = Color(0xFF1A237E);
const Color azureAccent = Color(0xFF00B0FF);

class SecurityLogsScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const SecurityLogsScreen({super.key, required this.user});

  @override
  State<SecurityLogsScreen> createState() => _SecurityLogsScreenState();
}

class _SecurityLogsScreenState extends State<SecurityLogsScreen> {
  final _storage = const FlutterSecureStorage();
  List<dynamic> _logs = [];
  bool _isLoading = true;
  String? _error;

  // Pagination
  int _currentPage = 0;
  int _totalLogs = 0;
  final int _limit = 50;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  @override
  void initState() {
    super.initState();
    _fetchLogs();
  }

  // --- API CALL: FETCH LOGS ---
  Future<void> _fetchLogs({bool refresh = true}) async {
    if (refresh) {
      setState(() {
        _isLoading = true;
        _error = null;
        _currentPage = 0;
        _logs = [];
      });
    } else {
      if (_isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    }

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        _showSnackBar('Authentication required. Please login again.', Colors.red);
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
        return;
      }

      // FIXED: Use correct endpoint with pagination
      final offset = _currentPage * _limit;
      final url = Config.getEndpoint('/admin/audit-logs?limit=$_limit&offset=$offset');

      print('Fetching logs from: $url');

      final response = await http.get(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      print('Logs response status: ${response.statusCode}');
      print('Logs response body: ${response.body}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);

        // FIXED: Handle response structure {success: true, logs: [...], total: ...}
        if (responseData['success'] == true) {
          final List<dynamic> newLogs = responseData['logs'] ?? [];
          final int total = responseData['total'] ?? 0;

          setState(() {
            if (refresh) {
              _logs = newLogs;
            } else {
              _logs.addAll(newLogs);
            }
            _totalLogs = total;
            _hasMore = (_currentPage + 1) * _limit < _totalLogs;
            _isLoading = false;
            _isLoadingMore = false;
          });

          print('Loaded ${_logs.length} of $_totalLogs logs');
        } else {
          throw Exception(responseData['message'] ?? 'Failed to load logs');
        }
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        _showSnackBar('Access denied. Please login again.', Colors.red);
        setState(() {
          _error = 'Authentication failed';
          _isLoading = false;
          _isLoadingMore = false;
        });
      } else {
        String errorMessage;
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? 'Server error (${response.statusCode})';
        } catch (_) {
          errorMessage = 'Server error (${response.statusCode})';
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      print('Error fetching logs: $e');
      setState(() {
        _error = e.toString();
        _isLoading = false;
        _isLoadingMore = false;
      });
      _showSnackBar('Error: $e', Colors.red);
    }
  }

  // --- API CALL: CLEAR LOGS ---
  Future<void> _clearLogs() async {
    // Confirmation Dialog
    bool confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Clear Security Logs?'),
        content: const Text(
          'This will permanently delete all audit logs. This action cannot be undone and will be recorded.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('CLEAR ALL', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ) ?? false;

    if (!confirm) return;

    setState(() => _isLoading = true);

    try {
      final token = await _storage.read(key: 'jwt');
      if (token == null) {
        _showSnackBar('Authentication required', Colors.red);
        setState(() => _isLoading = false);
        return;
      }

      // FIXED: Use correct endpoint for clearing logs
      final url = Config.getEndpoint('/admin/audit-logs/clear');
      print('Clearing logs at: $url');

      final response = await http.delete(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      print('Clear logs response: ${response.statusCode}');
      print('Clear logs body: ${response.body}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);
        if (responseData['success'] == true) {
          _showSnackBar('Logs cleared successfully', Colors.green);
          _fetchLogs(refresh: true); // Refresh list
        } else {
          throw Exception(responseData['message'] ?? 'Failed to clear logs');
        }
      } else {
        String errorMessage;
        try {
          final errorData = json.decode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? 'Server error (${response.statusCode})';
        } catch (_) {
          errorMessage = 'Server error (${response.statusCode})';
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      print('Error clearing logs: $e');
      setState(() => _isLoading = false);
      _showSnackBar('Error: $e', Colors.red);
    }
  }

  // Load more logs when scrolling
  void _loadMore() {
    if (!_hasMore || _isLoadingMore) return;
    setState(() {
      _currentPage++;
    });
    _fetchLogs(refresh: false);
  }

  void _showSnackBar(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return 'Unknown';
    try {
      final date = DateTime.parse(dateStr).toLocal();
      final now = DateTime.now();
      final difference = now.difference(date);

      if (difference.inDays > 0) {
        return '${difference.inDays}d ago';
      } else if (difference.inHours > 0) {
        return '${difference.inHours}h ago';
      } else if (difference.inMinutes > 0) {
        return '${difference.inMinutes}m ago';
      } else {
        return 'Just now';
      }
    } catch (e) {
      return dateStr;
    }
  }

  Color _getActionColor(String action) {
    if (action.contains('DELETE')) return Colors.red;
    if (action.contains('CREATE')) return Colors.green;
    if (action.contains('UPDATE')) return Colors.orange;
    if (action.contains('LOGIN')) return Colors.blue;
    return navyPrimary;
  }

  IconData _getActionIcon(String action) {
    if (action.contains('DELETE')) return Icons.delete_outline;
    if (action.contains('CREATE')) return Icons.add_circle_outline;
    if (action.contains('UPDATE')) return Icons.edit_outlined;
    if (action.contains('LOGIN')) return Icons.login_outlined;
    return Icons.security_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Security Logs'),
        backgroundColor: navyPrimary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (_logs.isNotEmpty && !_isLoading)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Clear All Logs',
              onPressed: _clearLogs,
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _fetchLogs(refresh: true),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _fetchLogs(refresh: true),
        color: azureAccent,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
                const SizedBox(height: 16),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red, fontSize: 16),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () => _fetchLogs(refresh: true),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: navyPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                ),
              ],
            ),
          ),
        )
            : _logs.isEmpty
            ? ListView(
          children: [
            const SizedBox(height: 100),
            Center(
              child: Column(
                children: [
                  Icon(Icons.security_outlined, size: 80, color: Colors.grey.shade400),
                  const SizedBox(height: 16),
                  Text(
                    'No logs found',
                    style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Security events will appear here',
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
                  ),
                ],
              ),
            ),
          ],
        )
            : NotificationListener<ScrollNotification>(
          onNotification: (scrollInfo) {
            if (!_isLoadingMore && _hasMore &&
                scrollInfo.metrics.pixels >= scrollInfo.metrics.maxScrollExtent - 100) {
              _loadMore();
            }
            return true;
          },
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _logs.length + (_hasMore ? 1 : 0),
            itemBuilder: (ctx, i) {
              if (i == _logs.length) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                );
              }

              final log = _logs[i];
              final String action = log['action']?.toString() ?? 'Unknown Action';
              final Color actionColor = _getActionColor(action);
              final IconData actionIcon = _getActionIcon(action);

              return Card(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: actionColor.withOpacity(0.3),
                    width: 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: actionColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          actionIcon,
                          color: actionColor,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              action,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: actionColor,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (log['details'] != null && log['details'].toString().isNotEmpty)
                              Text(
                                log['details'],
                                style: const TextStyle(fontSize: 14),
                              ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(Icons.person_outline, size: 14, color: Colors.grey.shade600),
                                const SizedBox(width: 4),
                                Text(
                                  log['username'] ?? 'System',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                                const Spacer(),
                                Icon(Icons.access_time, size: 14, color: Colors.grey.shade600),
                                const SizedBox(width: 4),
                                Text(
                                  _formatDate(log['created_at']),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}