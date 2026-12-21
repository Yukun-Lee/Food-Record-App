import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

class ApiError implements Exception {
  final String message;
  final int status;
  ApiError(this.message, [this.status = 0]);
  @override
  String toString() => message;
}

class Api {
  String baseUrl;
  String? token;
  void Function()? onExpired;
  final http.Client client;
  Api(this.baseUrl, {http.Client? client}) : client = client ?? http.Client();

  Future<dynamic> request(String method, String path,
      [Map<String, dynamic>? body]) async {
    final req = http.Request(method, Uri.parse('$baseUrl$path'));
    req.headers['Content-Type'] = 'application/json';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) req.body = jsonEncode(body);
    try {
      final response =
          await client.send(req).timeout(const Duration(seconds: 20));
      return decode(await http.Response.fromStream(response)
          .timeout(const Duration(seconds: 20)));
    } on ApiError {
      rethrow;
    } on TimeoutException {
      throw ApiError('连接超时，请检查网络后重试');
    } catch (_) {
      throw ApiError('连接失败，请检查后端地址和网络');
    }
  }

  dynamic decode(http.Response response) {
    dynamic data;
    try {
      data = response.body.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw ApiError('服务器返回内容无法解析');
    }
    if (response.statusCode >= 400) {
      if (response.statusCode == 401 && token != null) onExpired?.call();
      final detail = data is Map ? data['detail'] : null;
      throw ApiError(
          detail is String ? detail : '输入内容不符合要求，请检查后重试', response.statusCode);
    }
    return data;
  }

  Future<Map<String, dynamic>> estimateText(String text) async {
    try {
      final response = await client
          .post(Uri.parse('$baseUrl/estimates/text'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token'
              },
              body: jsonEncode({'text': text}))
          .timeout(const Duration(seconds: 75));
      return Map<String, dynamic>.from(decode(response));
    } on ApiError {
      rethrow;
    } on TimeoutException {
      throw ApiError('文字估算超时，请重试或手动填写');
    } catch (_) {
      throw ApiError('文字估算失败，请检查网络');
    }
  }

  Future<Map<String, dynamic>> analyze(Uint8List bytes, String filename) async {
    if (bytes.length > 8 * 1024 * 1024) throw ApiError('照片不能超过 8 MB');
    final request =
        http.MultipartRequest('POST', Uri.parse('$baseUrl/analyses'));
    request.headers['Authorization'] = 'Bearer $token';
    request.files
        .add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    try {
      final response =
          await client.send(request).timeout(const Duration(seconds: 75));
      return Map<String, dynamic>.from(decode(
          await http.Response.fromStream(response)
              .timeout(const Duration(seconds: 75))));
    } on ApiError {
      rethrow;
    } on TimeoutException {
      throw ApiError('识别超时，请重试或手动记录');
    } catch (_) {
      throw ApiError('照片上传失败，请检查网络');
    }
  }
}

String dayKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
