import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';

const defaultApiBase = String.fromEnvironment('API_BASE_URL',
    defaultValue: 'http://localhost:8000');
const _serverAddressKey = 'server_address';
const sameOriginApi = bool.fromEnvironment('SAME_ORIGIN_API');

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

String normalizeServerAddress(String input) {
  final value = input.trim();
  if (value.isEmpty) {
    throw ApiException(
        'Enter the PC IP address, for example 192.168.1.25:8000.');
  }
  final uri = Uri.tryParse(value.contains('://') ? value : 'http://$value');
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.port < 1 ||
      uri.port > 65535) {
    throw ApiException(
        'Enter a valid server address, such as 192.168.1.25:8000.');
  }
  final parts = uri.host.split('.');
  if (parts.length == 4 &&
      parts.every((part) => int.tryParse(part) != null) &&
      parts.any((part) => part.isEmpty || int.parse(part) > 255)) {
    throw ApiException('Enter a valid PC IP address.');
  }
  final port = uri.hasPort ? uri.port : 8000;
  return '${uri.scheme}://${uri.host}:$port';
}

class Api {
  String serverAddress = sameOriginApi ? Uri.base.origin : defaultApiBase;
  String? token;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!sameOriginApi) {
      serverAddress = prefs.getString(_serverAddressKey) ?? defaultApiBase;
    }
    token = prefs.getString('token');
  }

  Future<void> useServer(String address) async {
    if (sameOriginApi) return;
    final normalized = normalizeServerAddress(address);
    final prefs = await SharedPreferences.getInstance();
    if (serverAddress != normalized) {
      token = null;
      await prefs.remove('token');
    }
    serverAddress = normalized;
    await prefs.setString(_serverAddressKey, normalized);
  }

  Future<void> checkServer() async {
    try {
      final response = await http
          .get(Uri.parse('$serverAddress/health'))
          .timeout(const Duration(seconds: 6));
      final body = jsonDecode(response.body);
      if (response.statusCode != 200 || body is! Map || body['ok'] != true) {
        throw ApiException('This address is not a V-Clear Aligners server.');
      }
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
          'Connection timed out. Check the PC address and Wi-Fi.');
    } on SocketException {
      throw ApiException(
          'Cannot reach the PC. Check its IP, Wi-Fi, and firewall.');
    } on http.ClientException {
      throw ApiException(
          'Cannot reach the PC. Check its IP, Wi-Fi, and firewall.');
    } on FormatException {
      throw ApiException('This address is not a V-Clear Aligners server.');
    }
  }

  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    try {
      final response = http.Request(method, Uri.parse('$serverAddress$path'));
      response.headers['Content-Type'] = 'application/json';
      if (token != null) response.headers['Authorization'] = 'Bearer $token';
      if (data != null) response.body = jsonEncode(data);
      final sent = await response.send().timeout(const Duration(seconds: 10));
      final body = await sent.stream.bytesToString();
      Map<String, dynamic> decoded = {};
      if (body.isNotEmpty) decoded = jsonDecode(body) as Map<String, dynamic>;
      if (sent.statusCode < 200 || sent.statusCode >= 300) {
        throw ApiException(decoded['detail']?.toString() ??
            'Server returned ${sent.statusCode}.');
      }
      return decoded;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('The server did not respond in time.');
    } on SocketException {
      throw ApiException('Connection lost. Check the PC and Wi-Fi.');
    } on http.ClientException {
      throw ApiException('Connection lost. Check the PC and Wi-Fi.');
    } on FormatException {
      throw ApiException('The server sent an invalid response.');
    }
  }

  Map<String, String> get authHeaders =>
      {if (token != null) 'Authorization': 'Bearer $token'};

  Future<Uint8List> fetchOpportunityPhoto(String path) async {
    final response = await http
        .get(Uri.parse('$serverAddress$path'), headers: authHeaders)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) throw ApiException('Could not load photo.');
    return response.bodyBytes;
  }

  Future<void> saveOpportunity(
      Map<String, dynamic> payload, List<Uint8List> photos,
      {int? opportunityId}) async {
    final path = opportunityId == null
        ? '/api/opportunities'
        : '/api/opportunities/$opportunityId';
    final request = http.MultipartRequest(
        opportunityId == null ? 'POST' : 'PUT',
        Uri.parse('$serverAddress$path'))
      ..headers.addAll(authHeaders)
      ..fields['payload'] = jsonEncode(payload);
    for (final photo in photos) {
      request.files.add(http.MultipartFile.fromBytes('files', photo,
          filename: 'clinic-photo'));
    }
    final response = await http.Response.fromStream(await request.send())
        .timeout(const Duration(minutes: 2));
    if (response.statusCode >= 300) {
      final body = jsonDecode(response.body) as Map;
      final detail = body['detail'];
      throw ApiException(detail is List
          ? detail.map((entry) => entry['msg']).join('\n')
          : detail?.toString() ?? 'Could not save opportunity.');
    }
  }

  Future<Map<String, dynamic>> addOpportunityPhoto(int id, Uint8List bytes,
          {Map<String, dynamic>? capture}) =>
      addOpportunityPhotos(id, [bytes],
          captures: [if (capture != null) capture]);

  Future<Map<String, dynamic>> addOpportunityPhotos(
      int id, List<Uint8List> photos,
      {List<Map<String, dynamic>> captures = const []}) async {
    final request = http.MultipartRequest(
        'POST', Uri.parse('$serverAddress/api/opportunities/$id/photos'))
      ..headers.addAll(authHeaders)
      ..fields['payload'] = jsonEncode({
        'platform': captures.isEmpty ? 'web' : 'android',
        'captures': captures,
      })
      ..files.addAll([
        for (final bytes in photos)
          http.MultipartFile.fromBytes('files', bytes, filename: 'clinic-photo')
      ]);
    final response = await http.Response.fromStream(await request.send())
        .timeout(const Duration(minutes: 2));
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 300) {
      throw ApiException(
          body['detail']?.toString() ?? 'Could not upload photo.');
    }
    return body;
  }

  Future<Map<String, dynamic>> uploadOrderFile(
      String orderId, PlatformFile file,
      {String? checklistId,
      String? issueId,
      String? category,
      int? scanVersion,
      int? planVersion,
      int? imageVersion}) async {
    if ((await file.length() ?? 0) > 20 * 1024 * 1024) {
      throw ApiException('File exceeds 20 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > 20 * 1024 * 1024) {
      throw ApiException('File exceeds 20 MB.');
    }
    final request = http.MultipartRequest(
        'POST', Uri.parse('$serverAddress/api/orders/$orderId/documents'));
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (checklistId != null) request.fields['checklist_id'] = checklistId;
    if (issueId != null) request.fields['issue_id'] = issueId;
    if (category != null) request.fields['category'] = category;
    if (scanVersion != null) request.fields['scan_version'] = '$scanVersion';
    if (planVersion != null) request.fields['plan_version'] = '$planVersion';
    if (imageVersion != null) request.fields['image_version'] = '$imageVersion';
    request.files
        .add(http.MultipartFile.fromBytes('file', bytes, filename: file.name));
    try {
      final response = await request.send().timeout(const Duration(minutes: 2));
      final body = jsonDecode(await response.stream.bytesToString())
          as Map<String, dynamic>;
      if (response.statusCode >= 300) {
        throw ApiException(body['detail']?.toString() ?? 'Upload failed.');
      }
      return body;
    } on ApiException {
      rethrow;
    } on SocketException {
      throw ApiException(
          'Connection lost while uploading the file. Check the PC and Wi-Fi.');
    } on http.ClientException {
      throw ApiException(
          'Connection lost while uploading the file. Check the PC and Wi-Fi.');
    } on TimeoutException {
      throw ApiException('File upload timed out. Check the PC and Wi-Fi.');
    }
  }

  Future<List<int>> downloadOrderFile(String orderId, String fileId) async {
    final response = await http.get(
        Uri.parse('$serverAddress/api/orders/$orderId/documents/$fileId'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token'
        }).timeout(const Duration(minutes: 2));
    if (response.statusCode >= 300) throw ApiException('Download failed.');
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> login(String username, String password) async {
    final result = await request(
        'POST', '/api/login', {'username': username, 'password': password});
    token = result['token'] as String;
    await (await SharedPreferences.getInstance()).setString('token', token!);
    return result['user'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> me() async =>
      (await request('GET', '/api/me'))['user'] as Map<String, dynamic>;

  Future<void> logout() async {
    try {
      if (token != null) await request('POST', '/api/logout');
    } catch (_) {
      // A local sign-out must still work if the session has expired or the API is offline.
    } finally {
      token = null;
      await (await SharedPreferences.getInstance()).remove('token');
    }
  }
}
