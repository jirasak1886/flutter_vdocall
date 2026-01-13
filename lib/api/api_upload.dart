import 'dart:io';
import 'api_server.dart';

class UploadApiService {
  static Future<Map<String, dynamic>> uploadVideo({
    required File videoFile,
    String userId = 'unknown_user',
  }) async {
    if (!videoFile.existsSync()) {
      return {'success': false, 'message': 'File not found on device'};
    }

    return await ApiServer.upload(
      '/api/uploadvdo',
      videoFile,
      fileField: 'file',
      fields: {'user_id': userId},
    );
  }

  static Map<String, String> formatResult(Map<String, dynamic> res) {
    if (res['success'] == true) {
      return {
        'status': '✅ สำเร็จ',
        'info': 'ID: ${res['video_id']}\nFile: ${res['filename']}',
      };
    } else {
      return {
        'status': '❌ ล้มเหลว',
        'info': res['message'] ?? res['error'] ?? 'Unknown Error',
      };
    }
  }
}
