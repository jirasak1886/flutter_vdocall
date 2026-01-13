import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ApiServer {
  static const String baseUrl = 'http://203.185.99.254:5000';

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  static Future<Map<String, dynamic>> checkStatus({String? userId}) async {
    String endpoint = '/api/check';
    if (userId != null) {
      endpoint += '?user_id=$userId';
    }

    return await get(endpoint);
  }

  // ================== GENERIC METHODS ==================

  static Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> data,
  ) async {
    return _request(
      () => http.post(
        Uri.parse('$baseUrl$endpoint'),
        headers: _jsonHeaders,
        body: jsonEncode(data),
      ),
    );
  }

  static Future<Map<String, dynamic>> upload(
    String endpoint,
    File file, {
    String fileField = 'file',
    Map<String, String>? fields,
  }) async {
    try {
      var uri = Uri.parse('$baseUrl$endpoint');
      var request = http.MultipartRequest('POST', uri);
      //request.headers['ngrok-skip-browser-warning'] = 'true';
      //request.headers['User-Agent'] = 'PostmanRuntime/7.29.0';
      request.files.add(
        await http.MultipartFile.fromPath(fileField, file.path),
      );

      if (fields != null) {
        request.fields.addAll(fields);
      }

      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response);
    } catch (e) {
      return {'success': false, 'message': 'Upload Error: $e'};
    }
  }

  static Future<Map<String, dynamic>> get(String endpoint) async {
    return _request(
      () => http.get(Uri.parse('$baseUrl$endpoint'), headers: _jsonHeaders),
    );
  }

  static Future<Map<String, dynamic>> markAsRead(String userId) async {
    return await post('/api/markread', {'user_id': userId});
  }

  // ================== HELPERS ==================
  static Future<Map<String, dynamic>> _request(
    Future<http.Response> Function() fn,
  ) async {
    try {
      final response = await fn();
      return _processResponse(response);
    } catch (e) {
      return {'success': false, 'message': 'Connection Error: $e'};
    }
  }

  static Map<String, dynamic> _processResponse(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));

      if (decoded is List) {
        return {
          'success': true,
          'data': decoded,
          'status': response.statusCode,
        };
      }
      if (decoded is Map<String, dynamic>) {
        bool isSuccess = decoded.containsKey('success')
            ? decoded['success']
            : (response.statusCode >= 200 && response.statusCode < 300);
        return {
          'success': isSuccess,
          'status': response.statusCode,
          ...decoded,
        };
      }

      return {'success': false, 'message': 'Invalid response format'};
    } catch (e) {
      return {
        'success': false,
        'status': response.statusCode,
        'message': 'Parse Error: ${response.body}',
      };
    }
  }
}
