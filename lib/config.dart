// lib/config.dart
class Config {
  static const String apiBaseUrl = 'http://192.168.1.196:5000';

  static String getEndpoint(String path) {
    // Ensure path starts with /api
    if (!path.startsWith('/api')) {
      return '$apiBaseUrl/api$path';
    }
    return '$apiBaseUrl$path';
  }
}