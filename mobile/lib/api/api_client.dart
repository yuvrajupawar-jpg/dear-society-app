import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Thin API client for the NestJS backend.
/// Android emulator reaches the host machine on 10.0.2.2.
class ApiClient {
  ApiClient({String? baseUrl})
      : baseUrl = baseUrl ?? const String.fromEnvironment(
          'API_BASE',
          // Default to the LIVE backend so the web app works with a plain
          // `flutter run` (no --dart-define needed). Override with
          // --dart-define=API_BASE=http://10.0.2.2:3000/api for local dev.
          defaultValue: 'https://dear-society-api.onrender.com/api',
        );

  final String baseUrl;
  String? _token;

  /// Host without the /api suffix, for building static file URLs (/uploads/...).
  String get baseHost => baseUrl.replaceFirst(RegExp(r'/api/?$'), '');

  Future<void> _loadToken() async {
    final sp = await SharedPreferences.getInstance();
    _token = sp.getString('token');
  }

  Future<void> _saveToken(String token) async {
    _token = token;
    final sp = await SharedPreferences.getInstance();
    await sp.setString('token', token);
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  // ---- Silent (OTP-less) verification — first choice ----
  Future<Map<String, dynamic>> silentStart(String phone) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/silent/start'),
        headers: _headers, body: jsonEncode({'phone': phone}));
    return _json(r);
  }

  /// Completes silent verification; on success stores the token and returns the role.
  Future<String?> silentComplete(Map<String, dynamic> body) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/silent/complete'),
        headers: _headers, body: jsonEncode(body));
    if (r.statusCode >= 400) return null;
    final data = jsonDecode(r.body.isEmpty ? '{}' : r.body) as Map<String, dynamic>;
    if (data['token'] != null) {
      await _saveToken(data['token'] as String);
      return data['role'] as String?;
    }
    return null;
  }

  Future<Map<String, dynamic>> requestOtp(String phone, {String channel = 'WHATSAPP'}) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/request-otp'),
        headers: _headers, body: jsonEncode({'phone': phone, 'channel': channel}));
    return _json(r);
  }

  Future<String> verifyOtp(String phone, String code) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/verify-otp'),
        headers: _headers, body: jsonEncode({'phone': phone, 'code': code}));
    final data = _json(r);
    await _saveSession(data);
    return data['role'] as String;
  }

  // ---- Team / staff login (User ID + Password) ----
  /// Logs a team member in with username + password; stores the session, returns the role.
  Future<String> loginPassword(String username, String password) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/login-password'),
        headers: _headers, body: jsonEncode({'username': username, 'password': password}));
    final data = _json(r);
    await _saveSession(data);
    return data['role'] as String;
  }

  /// Persist token + role + society (tenant scope) from a login response.
  Future<void> _saveSession(Map<String, dynamic> data) async {
    await _saveToken(data['token'] as String);
    final sp = await SharedPreferences.getInstance();
    if (data['role'] != null) await sp.setString('role', data['role'].toString());
    if (data['societyId'] != null) {
      await sp.setString('societyId', data['societyId'].toString());
    } else {
      await sp.remove('societyId'); // office/global admin
    }
  }

  Future<String?> currentRole() async =>
      (await SharedPreferences.getInstance()).getString('role');
  Future<String?> currentSocietyId() async =>
      (await SharedPreferences.getInstance()).getString('societyId');
  /// Office admin picks which society to operate on (stored as the active tenant).
  Future<void> setActiveSociety(String societyId) async =>
      (await SharedPreferences.getInstance()).setString('societyId', societyId);

  /// Requests a password-reset email. Returns the server's generic message.
  Future<String> forgotPassword(String identifier) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/forgot-password'),
        headers: _headers, body: jsonEncode({'username': identifier, 'email': identifier}));
    final data = _json(r);
    return (data['message'] ?? 'If that account exists, a reset link has been emailed.').toString();
  }

  /// Sets a new password using the token from the reset email.
  Future<void> resetPassword(String token, String password) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/reset-password'),
        headers: _headers, body: jsonEncode({'token': token, 'password': password}));
    _json(r);
  }

  Future<Map<String, dynamic>> statusSummary(String societyId) async {
    await _loadToken();
    final r = await http.get(
        Uri.parse('$baseUrl/members/status-summary?societyId=$societyId'),
        headers: _headers);
    return _json(r);
  }

  Future<List<dynamic>> listSocieties() async {
    await _loadToken();
    final r = await http.get(Uri.parse('$baseUrl/societies'), headers: _headers);
    return _jsonList(r);
  }

  Future<Map<String, dynamic>> createSociety(String name) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/societies'),
        headers: _headers, body: jsonEncode({'name': name}));
    return _json(r);
  }

  // ---- Team-user management (office admin) ----
  Future<List<dynamic>> listTeamUsers({String? societyId}) async {
    await _loadToken();
    final q = societyId != null ? '?societyId=$societyId' : '';
    final r = await http.get(Uri.parse('$baseUrl/auth/team$q'), headers: _headers);
    return _jsonList(r);
  }

  Future<Map<String, dynamic>> createTeamUser(Map<String, dynamic> body) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/auth/team/create'),
        headers: _headers, body: jsonEncode(body));
    return _json(r);
  }

  Future<void> setTeamUserStatus(String id, String status) async {
    await _loadToken();
    final r = await http.patch(Uri.parse('$baseUrl/auth/team/$id/status'),
        headers: _headers, body: jsonEncode({'status': status}));
    _json(r);
  }

  Future<Map<String, dynamic>> resendInvite(String id) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/auth/team/$id/resend'), headers: _headers);
    return _json(r);
  }

  Future<void> deleteTeamUser(String id) async {
    await _loadToken();
    final r = await http.delete(Uri.parse('$baseUrl/auth/team/$id'), headers: _headers);
    if (r.statusCode >= 400) throw ApiException('Delete failed (${r.statusCode})');
  }

  Future<List<dynamic>> rosterMembers(String societyId) async {
    await _loadToken();
    final r = await http.get(
        Uri.parse('$baseUrl/roster/members?societyId=$societyId'),
        headers: _headers);
    return _jsonList(r);
  }

  // ---------- Owner (P2) ----------
  Future<Map<String, dynamic>> me() async {
    await _loadToken();
    final r = await http.get(Uri.parse('$baseUrl/me'), headers: _headers);
    return _json(r);
  }

  Future<void> declare(String reason) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/me/declare'),
        headers: _headers, body: jsonEncode({'reason': reason}));
    _json(r);
  }

  Future<Map<String, dynamic>> uploadDocument(
      String docType, List<int> bytes, String filename) async {
    await _loadToken();
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/me/documents'));
    if (_token != null) req.headers['Authorization'] = 'Bearer $_token';
    req.fields['docType'] = docType;
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final resp = await http.Response.fromStream(await req.send());
    return _json(resp);
  }

  Future<Map<String, dynamic>> ocrDocument(String docId) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/me/documents/$docId/ocr'), headers: _headers);
    return _json(r);
  }

  /// Generates the membership application PDF; returns a full openable URL.
  Future<String> generateApplication({String? occupation, String? address, int? shares}) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/me/application:generate'),
        headers: _headers,
        body: jsonEncode({
          if (occupation != null) 'occupation': occupation,
          if (address != null) 'address': address,
          if (shares != null) 'shares': shares,
        }));
    final data = _json(r);
    return '$baseHost${data['url']}';
  }

  /// Upload the fixed-format roster (xlsx/csv). Returns {importId,totalRows,created,errors}.
  Future<Map<String, dynamic>> importRoster(
      String societyId, List<int> bytes, String filename) async {
    await _loadToken();
    final req = http.MultipartRequest(
        'POST', Uri.parse('$baseUrl/roster/import?societyId=$societyId'));
    if (_token != null) req.headers['Authorization'] = 'Bearer $_token';
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final resp = await http.Response.fromStream(await req.send());
    return _json(resp);
  }

  // ---------- Cases (P3) ----------
  Future<Map<String, dynamic>> classifyUnit(String unitId) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/cases/classify'),
        headers: _headers, body: jsonEncode({'unitId': unitId}));
    return _json(r);
  }

  Future<Map<String, dynamic>> approveCase(String caseId) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/cases/$caseId/approve'), headers: _headers);
    return _json(r);
  }

  Future<Map<String, dynamic>> referCase(String caseId, {String? note}) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/cases/$caseId/refer'),
        headers: _headers, body: jsonEncode({if (note != null) 'note': note}));
    return _json(r);
  }

  Future<String> generateForm(String caseId, String type) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/cases/$caseId/form?type=$type'), headers: _headers);
    final data = _json(r);
    return '$baseHost${data['url']}';
  }

  // ---------- Records (P4) ----------
  Future<Map<String, dynamic>> allotShares(String membershipId) async {
    await _loadToken();
    final r = await http.post(
        Uri.parse('$baseUrl/membership/$membershipId/shares:allot'), headers: _headers);
    return _json(r);
  }

  Future<String> generateCertificate(String membershipId) async {
    await _loadToken();
    final r = await http.post(
        Uri.parse('$baseUrl/membership/$membershipId/certificate:generate'), headers: _headers);
    return '$baseHost${_json(r)['url']}';
  }

  Future<List<dynamic>> generateRegisters(String societyId, {String type = 'all'}) async {
    await _loadToken();
    final r = await http.post(
        Uri.parse('$baseUrl/registers:generate?societyId=$societyId&type=$type'), headers: _headers);
    final list = _jsonList(r);
    return list.map((e) => {'type': e['type'], 'url': '$baseHost${e['url']}'}).toList();
  }

  Future<void> addNomination(String nomineeName, {String? relationship, int? proportion}) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/me/nomination'),
        headers: _headers,
        body: jsonEncode({
          'nomineeName': nomineeName,
          if (relationship != null) 'relationship': relationship,
          if (proportion != null) 'proportion': proportion,
        }));
    _json(r);
  }

  Future<String> generateNomination() async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/me/nomination:generate'), headers: _headers);
    return '$baseHost${_json(r)['url']}';
  }

  // ---------- Reports (P5) ----------
  Future<Map<String, dynamic>> reportsQuery(String societyId, Map<String, dynamic> filters) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/reports/query'),
        headers: _headers, body: jsonEncode({'societyId': societyId, ...filters}));
    return _json(r);
  }

  Future<String> reportsExport(String societyId, Map<String, dynamic> filters) async {
    await _loadToken();
    final qp = {'societyId': societyId, ...filters.map((k, v) => MapEntry(k, v.toString()))};
    final uri = Uri.parse('$baseUrl/reports/export').replace(queryParameters: qp);
    final r = await http.get(uri, headers: _headers);
    return '$baseHost${_json(r)['url']}';
  }

  // ---------- Admin: Banners ----------
  Future<List<dynamic>> bannersAll() async {
    await _loadToken();
    final r = await http.get(Uri.parse('$baseUrl/banners/all'), headers: _headers);
    return _jsonList(r);
  }

  /// Uploads a banner image (jpg/png/webp, ≤3 MB); returns the stored imageUri.
  Future<String> uploadBannerImage(List<int> bytes, String filename) async {
    await _loadToken();
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/banners/upload'));
    if (_token != null) req.headers['Authorization'] = 'Bearer $_token';
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final resp = await http.Response.fromStream(await req.send());
    return _json(resp)['imageUri'] as String;
  }

  Future<Map<String, dynamic>> createBanner({
    required String imageUri, String? title, String? linkTarget, bool? active,
  }) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/banners'),
        headers: _headers,
        body: jsonEncode({
          'imageUri': imageUri,
          if (title != null) 'title': title,
          if (linkTarget != null) 'linkTarget': linkTarget,
          if (active != null) 'active': active,
        }));
    return _json(r);
  }

  Future<void> updateBanner(String id, Map<String, dynamic> patch) async {
    await _loadToken();
    final r = await http.patch(Uri.parse('$baseUrl/banners/$id'),
        headers: _headers, body: jsonEncode(patch));
    _json(r);
  }

  Future<void> deleteBanner(String id) async {
    await _loadToken();
    final r = await http.delete(Uri.parse('$baseUrl/banners/$id'), headers: _headers);
    if (r.statusCode >= 400) throw ApiException('Delete failed (${r.statusCode})');
  }

  Future<void> reorderBanners(List<String> ids) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/banners/reorder'),
        headers: _headers, body: jsonEncode({'ids': ids}));
    _json(r);
  }

  // ---------- Admin: Checklist builder ----------
  Future<List<dynamic>> checklistItems() async {
    await _loadToken();
    final r = await http.get(Uri.parse('$baseUrl/checklist'), headers: _headers);
    return _jsonList(r);
  }

  Future<Map<String, dynamic>> createChecklistItem(Map<String, dynamic> body) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/checklist'),
        headers: _headers, body: jsonEncode(body));
    return _json(r);
  }

  Future<void> updateChecklistItem(String id, Map<String, dynamic> patch) async {
    await _loadToken();
    final r = await http.patch(Uri.parse('$baseUrl/checklist/$id'),
        headers: _headers, body: jsonEncode(patch));
    _json(r);
  }

  Future<void> deleteChecklistItem(String id) async {
    await _loadToken();
    final r = await http.delete(Uri.parse('$baseUrl/checklist/$id'), headers: _headers);
    if (r.statusCode >= 400) throw ApiException('Delete failed (${r.statusCode})');
  }

  Map<String, dynamic> _json(http.Response r) {
    final body = r.body.isEmpty ? '{}' : r.body;
    final data = jsonDecode(body) as Map<String, dynamic>;
    if (r.statusCode >= 400) {
      throw ApiException(data['message']?.toString() ?? 'Request failed (${r.statusCode})');
    }
    return data;
  }

  // ---------- Discrepancies & seminar workflow (Phase 1–3) ----------
  Future<Map<String, dynamic>> discrepancySummary(String societyId) async {
    await _loadToken();
    final r = await http.get(
        Uri.parse('$baseUrl/discrepancies/summary?societyId=$societyId'), headers: _headers);
    return _json(r);
  }

  Future<List<dynamic>> listDiscrepancies(String societyId, {String? status}) async {
    await _loadToken();
    final q = status != null ? '&status=$status' : '';
    final r = await http.get(
        Uri.parse('$baseUrl/discrepancies?societyId=$societyId$q'), headers: _headers);
    return _jsonList(r);
  }

  Future<Map<String, dynamic>> runCompare(String societyId) async {
    await _loadToken();
    final r = await http.post(
        Uri.parse('$baseUrl/discrepancies/compare?societyId=$societyId'), headers: _headers);
    return _json(r);
  }

  Future<Map<String, dynamic>> updateDiscrepancy(String id, Map<String, dynamic> body) async {
    await _loadToken();
    final r = await http.patch(Uri.parse('$baseUrl/discrepancies/$id'),
        headers: _headers, body: jsonEncode(body));
    return _json(r);
  }

  Future<Map<String, dynamic>> setOfficeRecord(
      String societyId, String unitId, Map<String, dynamic> body) async {
    await _loadToken();
    final r = await http.post(
        Uri.parse('$baseUrl/discrepancies/office-record?societyId=$societyId&unitId=$unitId'),
        headers: _headers, body: jsonEncode(body));
    return _json(r);
  }

  Future<List<dynamic>> listSubmissions(String societyId, {String? status}) async {
    await _loadToken();
    final q = status != null ? '&status=$status' : '';
    final r = await http.get(
        Uri.parse('$baseUrl/discrepancies/submissions?societyId=$societyId$q'), headers: _headers);
    return _jsonList(r);
  }

  Future<Map<String, dynamic>> submitSeminar(
      String unitId, Map<String, dynamic> body, {String? societyId}) async {
    await _loadToken();
    final q = societyId != null ? '&societyId=$societyId' : '';
    final r = await http.post(
        Uri.parse('$baseUrl/discrepancies/submit?unitId=$unitId$q'),
        headers: _headers, body: jsonEncode(body));
    return _json(r);
  }

  Future<Map<String, dynamic>> decideSubmission(String id, String decision, {String? note}) async {
    await _loadToken();
    final r = await http.post(Uri.parse('$baseUrl/discrepancies/submissions/$id/decision'),
        headers: _headers, body: jsonEncode({'decision': decision, if (note != null) 'note': note}));
    return _json(r);
  }

  Future<List<dynamic>> myDiscrepancies() async {
    await _loadToken();
    final r = await http.get(Uri.parse('$baseUrl/discrepancies/mine'), headers: _headers);
    return _jsonList(r);
  }

  List<dynamic> _jsonList(http.Response r) {
    if (r.statusCode >= 400) {
      throw ApiException('Request failed (${r.statusCode})');
    }
    return (r.body.isEmpty ? [] : jsonDecode(r.body)) as List<dynamic>;
  }
}

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}
