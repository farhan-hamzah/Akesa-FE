import 'dart:convert';

import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:http_parser/http_parser.dart';

import '../config/api_config.dart';
import '../models/access_request_data.dart';
import '../models/api_exception.dart';
import '../models/audit_log_data.dart';
import '../models/hospital_data.dart';
import '../models/patient_profile_data.dart';
import '../models/patient_qr.dart';
import '../models/identity_verification_data.dart';
import '../models/ktp_ocr_data.dart';
import '../models/staff_admin_models.dart';
import '../models/notification_data.dart';

class AkesaApi {
  final ClerkAuthState authState;

  AkesaApi({required this.authState});

  /// Mengambil token JWT session dari Clerk.
  /// Dilengkapi retry mechanism untuk mengantisipasi kondisi race condition
  /// saat autentikasi Clerk di FE baru saja selesai / sedang difinalisasi.
  Future<String?> getSessionToken({
    int maxRetries = 5,
    Duration retryDelay = const Duration(milliseconds: 300),
  }) async {
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      if (!authState.isSignedIn) {
        if (attempt < maxRetries) {
          await Future.delayed(retryDelay);
          continue;
        }
        return null;
      }

      try {
        final sessionToken = await authState.sessionToken();
        final jwt = sessionToken.jwt.trim();
        if (jwt.isNotEmpty) {
          return jwt;
        }
      } catch (e) {
        debugPrint(
          '[AkesaApi] Menunggu session token Clerk siap (percobaan $attempt/$maxRetries): $e',
        );
      }

      if (attempt < maxRetries) {
        await Future.delayed(retryDelay);
      }
    }

    return null;
  }

  dynamic _decodeResponse(http.Response response) {
    if (response.body.isEmpty) {
      return null;
    }

    try {
      return jsonDecode(response.body);
    } catch (_) {
      return response.body;
    }
  }

  dynamic _unwrapData(dynamic json) {
    if (json is Map<String, dynamic> && json.containsKey('data')) {
      return json['data'];
    }
    return json;
  }

  dynamic _handleResponse(http.Response response) {
    final body = _decodeResponse(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message = 'Request gagal.';

      if (body is Map<String, dynamic>) {
        message =
            body['error']?.toString() ?? body['message']?.toString() ?? message;
      }

      debugPrint(
        '[AkesaApi] <-- ${response.statusCode} ${response.request?.url.path} | Error: $message | Body: ${response.body}',
      );
      throw ApiException(response.statusCode, message);
    }

    debugPrint(
      '[AkesaApi] <-- ${response.statusCode} ${response.request?.url.path}',
    );
    return _unwrapData(body);
  }

  Future<Map<String, String>> _authHeaders() async {
    final token = await getSessionToken();

    if (token == null || token.trim().isEmpty) {
      throw ApiException(
        401,
        'Session token tidak tersedia. Pastikan proses autentikasi telah selesai.',
      );
    }

    return {
      'Authorization': 'Bearer ${token.trim()}',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  Future<dynamic> _get(String path) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    debugPrint('[AkesaApi] --> GET $uri');
    final response = await http.get(uri, headers: headers);
    return _handleResponse(response);
  }

  Future<dynamic> _post(String path) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    debugPrint('[AkesaApi] --> POST $uri');
    final response = await http.post(uri, headers: headers);
    return _handleResponse(response);
  }

  Future<dynamic> _postJson(String path, Map<String, dynamic> body) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    debugPrint('[AkesaApi] --> POST $uri');
    final response = await http.post(
      uri,
      headers: headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  Future<dynamic> _putJson(String path, Map<String, dynamic> body) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    debugPrint('[AkesaApi] --> PUT $uri');
    final response = await http.put(
      uri,
      headers: headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  Future<dynamic> _patch(String path) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    debugPrint('[AkesaApi] --> PATCH $uri');
    final response = await http.patch(uri, headers: headers);
    return _handleResponse(response);
  }

  Future<dynamic> _deleteJson(String path, Map<String, dynamic> body) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    debugPrint('[AkesaApi] --> DELETE $uri');
    final response = await http.delete(
      uri,
      headers: headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  Future<dynamic> syncUser() => _post('/api/v1/users/sync');

  Future<dynamic> getMe() => _get('/api/v1/me');

  Future<PatientProfileData> getPatientProfile() async {
    final json = await _get('/api/v1/patient/profile');

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format profile pasien tidak valid.');
    }

    return PatientProfileData.fromJson(json);
  }

  Future<PatientProfileData> updatePatientProfile({
    required String nik,
    required String fullName,
    required String dateOfBirth,
    required String gender,
    required String phoneNumber,
    required String address,
    String? bloodType,
    String? drugAllergy,
    String? medicalHistory,
    String? insuranceNumber,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) async {
    final headers = await _authHeaders();

    final response = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/api/v1/patient/profile'),
      headers: headers,
      body: jsonEncode({
        'nik': nik,
        'fullName': fullName,
        'dateOfBirth': dateOfBirth,
        'gender': gender,
        'phoneNumber': phoneNumber,
        'address': address,
        'bloodType': bloodType,
        'drugAllergy': drugAllergy,
        'medicalHistory': medicalHistory,
        'insuranceNumber': insuranceNumber,
        'emergencyContactName': emergencyContactName,
        'emergencyContactPhone': emergencyContactPhone,
      }),
    );

    final json = _handleResponse(response);

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format profile pasien tidak valid.');
    }

    return PatientProfileData.fromJson(json);
  }

  Future<List<HospitalData>> getHospitals() async {
    final json = await _get('/api/v1/hospitals');

    if (json is! List) {
      return [];
    }

    return json
        .whereType<Map<String, dynamic>>()
        .map(HospitalData.fromJson)
        .toList();
  }

  Future<List<AccessRequestData>> getAccessRequests() async {
    final json = await _get('/api/v1/patient/access-requests');

    if (json is! List) {
      return [];
    }

    return json
        .whereType<Map<String, dynamic>>()
        .map(AccessRequestData.fromJson)
        .toList();
  }

  Future<AccessRequestData?> approveAccessRequest(String id) async {
    final json = await _post('/api/v1/patient/access-requests/$id/approve');
    return json is Map<String, dynamic>
        ? AccessRequestData.fromJson(json)
        : null;
  }

  Future<AccessRequestData?> rejectAccessRequest(String id) async {
    final json = await _post('/api/v1/patient/access-requests/$id/reject');
    return json is Map<String, dynamic>
        ? AccessRequestData.fromJson(json)
        : null;
  }

  Future<AccessRequestData?> revokeAccessRequest(String id) async {
    final json = await _post('/api/v1/patient/access-requests/$id/revoke');
    return json is Map<String, dynamic>
        ? AccessRequestData.fromJson(json)
        : null;
  }

  Future<List<AuditLogData>> getHistory() async {
    final json = await _get('/api/v1/patient/history');

    if (json is! List) {
      return [];
    }

    return json
        .whereType<Map<String, dynamic>>()
        .map(AuditLogData.fromJson)
        .toList();
  }

  Future<PatientQr> getPatientQr() async {
    final json = await _get('/api/v1/patient/qr');

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format QR pasien tidak valid.');
    }

    return PatientQr.fromJson(json);
  }

  Future<PatientQr> rotatePatientQr() async {
    final json = await _post('/api/v1/patient/qr/rotate');

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format QR pasien tidak valid.');
    }

    return PatientQr.fromJson(json);
  }

  Future<KtpOcrData> uploadKtpForOcr(XFile image) async {
    final token = await getSessionToken();

    if (token == null || token.isEmpty) {
      throw ApiException(401, 'Session token tidak tersedia.');
    }

    final uri = Uri.parse('${ApiConfig.ktpOcrBaseUrl}/api/v1/ktp/ocr');

    final extension = image.name.toLowerCase().split('.').last;

    final MediaType contentType;
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        contentType = MediaType('image', 'jpeg');
        break;
      case 'png':
        contentType = MediaType('image', 'png');
        break;
      default:
        contentType = MediaType('image', 'jpeg');
        break;
    }

    final request = http.MultipartRequest('POST', uri);

    request.headers['Authorization'] = 'Bearer $token';
    request.headers['Accept'] = 'application/json';

    request.files.add(
      await http.MultipartFile.fromPath(
        'image',
        image.path,
        filename: image.name,
        contentType: contentType,
      ),
    );

    debugPrint('[AkesaApi] --> POST Multipart $uri (KTP OCR)');
    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    final body = _decodeResponse(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message = 'Gagal memindai KTP.';
      if (body is Map<String, dynamic>) {
        message =
            body['error']?.toString() ?? body['message']?.toString() ?? message;
      }
      throw ApiException(response.statusCode, message);
    }

    if (body is Map<String, dynamic>) {
      return KtpOcrData.fromJson(body);
    } else if (body is Map) {
      return KtpOcrData.fromJson(Map<String, dynamic>.from(body));
    }

    throw ApiException(500, 'Format hasil OCR KTP tidak valid.');
  }

  Future<IdentityVerificationData> getIdentityVerification(
    String verificationId,
  ) async {
    final response = await _get(
      '/api/v1/patient/identity/verifications/$verificationId',
    );

    return IdentityVerificationData.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  Future<IdentityVerificationData> createIdentityVerification() async {
    final response = await _post('/api/v1/patient/identity/verifications');

    return IdentityVerificationData.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  Future<IdentityVerificationData> uploadIdentityDocument({
    required String verificationId,
    required XFile file,
  }) async {
    final token = await getSessionToken();

    if (token == null || token.isEmpty) {
      throw ApiException(401, 'Session token tidak tersedia.');
    }

    final request = http.MultipartRequest(
      'POST',
      Uri.parse(
        '${ApiConfig.baseUrl}'
        '/api/v1/patient/identity/verifications/'
        '$verificationId/document',
      ),
    );

    request.headers['Authorization'] = 'Bearer $token';
    request.headers['Accept'] = 'application/json';

    final extension = file.name.toLowerCase().split('.').last;

    MediaType contentType;

    switch (extension) {
      case 'png':
        contentType = MediaType('image', 'png');
        break;

      case 'jpg':
      case 'jpeg':
        contentType = MediaType('image', 'jpeg');
        break;

      default:
        throw ApiException(400, 'Format KTP harus JPG atau PNG.');
    }

    request.files.add(
      await http.MultipartFile.fromPath(
        'document',
        file.path,
        contentType: contentType,
      ),
    );

    final streamedResponse = await request.send();

    final response = await http.Response.fromStream(streamedResponse);

    final body = _handleResponse(response);

    return IdentityVerificationData.fromJson(Map<String, dynamic>.from(body));
  }

  Future<IdentityVerificationData> uploadIdentitySelfie({
    required String verificationId,
    required XFile file,
  }) async {
    final token = await getSessionToken();

    if (token == null || token.isEmpty) {
      throw ApiException(401, 'Session token tidak tersedia.');
    }

    final request = http.MultipartRequest(
      'POST',
      Uri.parse(
        '${ApiConfig.baseUrl}'
        '/api/v1/patient/identity/verifications/'
        '$verificationId/selfie',
      ),
    );

    request.headers['Authorization'] = 'Bearer $token';
    request.headers['Accept'] = 'application/json';

    final extension = file.name.toLowerCase().split('.').last;

    MediaType contentType;

    switch (extension) {
      case 'png':
        contentType = MediaType('image', 'png');
        break;

      case 'jpg':
      case 'jpeg':
        contentType = MediaType('image', 'jpeg');
        break;

      default:
        throw ApiException(400, 'Format selfie harus JPG atau PNG.');
    }

    request.files.add(
      await http.MultipartFile.fromPath(
        'selfie',
        file.path,
        contentType: contentType,
      ),
    );

    final streamedResponse = await request.send();

    final response = await http.Response.fromStream(streamedResponse);

    final body = _handleResponse(response);

    if (body is! Map<String, dynamic>) {
      throw ApiException(500, 'Format response verifikasi tidak valid.');
    }

    return IdentityVerificationData.fromJson(body);
  }

  Future<PatientProfileData> createPatientProfile({
    required String nik,
    required String fullName,
    required String dateOfBirth,
    required String gender,
    required String phoneNumber,
    required String address,
    String? bloodType,
    String? drugAllergy,
    String? medicalHistory,
    String? insuranceNumber,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) async {
    final headers = await _authHeaders();

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/api/v1/patient/profile'),
      headers: headers,
      body: jsonEncode({
        'nik': nik,
        'fullName': fullName,
        'dateOfBirth': dateOfBirth,
        'gender': gender,
        'phoneNumber': phoneNumber,
        'address': address,
        'bloodType': bloodType,
        'drugAllergy': drugAllergy,
        'medicalHistory': medicalHistory,
        'insuranceNumber': insuranceNumber,
        'emergencyContactName': emergencyContactName,
        'emergencyContactPhone': emergencyContactPhone,
      }),
    );

    final json = _handleResponse(response);

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format profile pasien tidak valid.');
    }

    return PatientProfileData.fromJson(json);
  }

  Future<IdentityVerificationData?> getLatestIdentityVerification() async {
    try {
      final response = await _get(
        '/api/v1/patient/identity/verifications/latest',
      );

      if (response is! Map<String, dynamic>) {
        throw ApiException(500, 'Format verifikasi identitas tidak valid.');
      }

      return IdentityVerificationData.fromJson(response);
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        return null;
      }

      rethrow;
    }
  }

  Future<List<AccessRequestData>> getHospitalAccessRequests() async {
    final json = await _get('/api/v1/hospital/access-requests');

    if (json is! List) {
      return [];
    }

    return json
        .whereType<Map<String, dynamic>>()
        .map(AccessRequestData.fromJson)
        .toList();
  }

  Future<AccessRequestData?> createHospitalAccessRequest({
    required String patientCode,
    required String purpose,
    required List<String> categories,
  }) async {
    final headers = await _authHeaders();

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/api/v1/hospital/access-requests'),
      headers: headers,
      body: jsonEncode({
        'patientCode': patientCode,
        'purpose': purpose,
        'categories': categories,
      }),
    );

    final json = _handleResponse(response);

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format permintaan akses tidak valid.');
    }

    return AccessRequestData.fromJson(json);
  }

  Future<Map<String, dynamic>> getApprovedPatientData(String requestId) async {
    try {
      final json = await _get(
        '/api/v1/hospital/access-requests/$requestId/data',
      );

      if (json is! Map<String, dynamic>) {
        throw ApiException(500, 'Format data pasien tidak valid.');
      }

      return json;
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        throw ApiException(
          409,
          'Data pasien tidak dapat ditampilkan karena '
          'integritas data tidak dapat diverifikasi.',
        );
      }

      rethrow;
    }
  }

  Future<Map<String, dynamic>> verifyAuditChain() async {
    final json = await _get('/api/v1/audit/verify-chain');

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format hasil audit tidak valid.');
    }

    return json;
  }

  // --------------------------------------------------- HOSPITAL REGISTRATION FLOW
  Future<String> uploadHospitalLicenseDocument(XFile file) async {
    final token = await getSessionToken();
    if (token == null || token.isEmpty) {
      throw ApiException(401, 'Session token tidak tersedia.');
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}/api/v1/hospitals/documents');
    final request = http.MultipartRequest('POST', uri);
    request.headers['Authorization'] = 'Bearer $token';
    request.headers['Accept'] = 'application/json';

    final pathLower = file.path.toLowerCase();
    MediaType contentType;
    if (pathLower.endsWith('.png')) {
      contentType = MediaType('image', 'png');
    } else if (pathLower.endsWith('.pdf')) {
      contentType = MediaType('application', 'pdf');
    } else {
      contentType = MediaType('image', 'jpeg');
    }

    request.files.add(
      await http.MultipartFile.fromPath(
        'document',
        file.path,
        contentType: contentType,
      ),
    );

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);
    final body = _handleResponse(response);

    if (body is! Map<String, dynamic> ||
        body['licenseDocumentUrl'] == null ||
        body['licenseDocumentUrl'].toString().trim().isEmpty) {
      throw ApiException(500, 'Format respon unggah dokumen tidak valid.');
    }

    return body['licenseDocumentUrl'].toString().trim();
  }

  Future<Uint8List> getMyHospitalApplicationDocument() async {
    final token = await getSessionToken();
    if (token == null || token.isEmpty) {
      throw ApiException(401, 'Session token tidak tersedia.');
    }

    final uri = Uri.parse(
      '${ApiConfig.baseUrl}/api/v1/hospitals/my-application/document',
    );
    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'image/jpeg, image/png, application/pdf',
      },
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        'Gagal memuat berkas legalitas rumah sakit.',
      );
    }

    if (response.bodyBytes.isEmpty) {
      throw ApiException(404, 'Berkas legalitas kosong.');
    }

    return response.bodyBytes;
  }

  Future<HospitalInvitationValidation> validateHospitalInvitation(
    String keyCode,
  ) async {
    final key = Uri.encodeComponent(keyCode.trim());
    final json = await _get('/api/v1/hospitals/invitations/validate?key=$key');
    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format respon validasi tidak valid.');
    }
    return HospitalInvitationValidation.fromJson(json);
  }

  Future<HospitalApplication> registerHospitalWithKey({
    required String keyCode,
    required String name,
    required String address,
    required String phone,
    required String email,
    required String registrationNumber,
    String? npwp,
    String? licenseDocumentUrl,
    String? picFullName,
    String? picPosition,
  }) async {
    final json = await _postJson('/api/v1/hospitals/register', {
      'keyCode': keyCode.trim(),
      'name': name.trim(),
      'address': address.trim(),
      'phone': phone.trim(),
      'email': email.trim(),
      'registrationNumber': registrationNumber.trim(),
      'npwp': npwp?.trim() ?? '',
      'licenseDocumentUrl': licenseDocumentUrl?.trim() ?? '',
      'picFullName': picFullName?.trim() ?? '',
      'picPosition': picPosition?.trim() ?? '',
    });

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format respon pendaftaran tidak valid.');
    }

    return HospitalApplication.fromJson(json);
  }

  Future<HospitalApplication?> getMyHospitalApplication() async {
    try {
      final json = await _get('/api/v1/hospitals/my-application');
      if (json == null || json is! Map<String, dynamic>) return null;
      return HospitalApplication.fromJson(json);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<HospitalApplication> resubmitHospitalApplication({
    required String name,
    required String address,
    required String phone,
    required String email,
    required String registrationNumber,
    String? npwp,
    String? licenseDocumentUrl,
    String? picFullName,
    String? picPosition,
  }) async {
    final json = await _putJson('/api/v1/hospitals/my-application', {
      'name': name.trim(),
      'address': address.trim(),
      'phone': phone.trim(),
      'email': email.trim(),
      'registrationNumber': registrationNumber.trim(),
      'npwp': npwp?.trim() ?? '',
      'licenseDocumentUrl': licenseDocumentUrl?.trim() ?? '',
      'picFullName': picFullName?.trim() ?? '',
      'picPosition': picPosition?.trim() ?? '',
    });

    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format respon revisi tidak valid.');
    }

    return HospitalApplication.fromJson(json);
  }

  // ----------------------------------------------------------
  // NOTIFICATIONS
  // ----------------------------------------------------------

  Future<NotificationListResponse> getNotifications({
    bool unreadOnly = false,
    int limit = 20,
    int offset = 0,
  }) async {
    final queryParams = <String, String>{
      if (unreadOnly) 'unread_only': 'true',
      'limit': limit.toString(),
      'offset': offset.toString(),
    };
    final queryString = Uri(queryParameters: queryParams).query;
    final json = await _get('/api/v1/notifications?$queryString');
    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format daftar notifikasi tidak valid.');
    }
    return NotificationListResponse.fromJson(json);
  }

  Future<int> getUnreadNotificationCount() async {
    final json = await _get('/api/v1/notifications/unread-count');
    if (json is Map<String, dynamic> && json.containsKey('unreadCount')) {
      final count = json['unreadCount'];
      if (count is int) return count;
      return int.tryParse(count.toString()) ?? 0;
    }
    return 0;
  }

  Future<NotificationData> markNotificationAsRead(String id) async {
    final json = await _patch('/api/v1/notifications/$id/read');
    if (json is! Map<String, dynamic>) {
      throw ApiException(500, 'Format respon baca notifikasi tidak valid.');
    }
    return NotificationData.fromJson(json);
  }

  Future<void> markAllNotificationsAsRead() async {
    await _post('/api/v1/notifications/read-all');
  }

  Future<void> registerDeviceToken({
    required String token,
    String platform = 'android',
  }) async {
    await _postJson('/api/v1/notifications/device-token', {
      'token': token,
      'platform': platform,
    });
  }

  Future<void> unregisterDeviceToken(String token) async {
    await _deleteJson('/api/v1/notifications/device-token', {
      'token': token,
    });
  }
}
