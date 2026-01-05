
import 'dart:convert';
// import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl = "https://mdguide.onrender.com/api";

  // ---------------- AUTHENTICATION ----------------
  static Future<Map<String, dynamic>?> register(String email, String password) async {
    try {
      final response = await http.post(
        Uri.parse("$baseUrl/register"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"email": email, "password": password}),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {"success": false, "message": "Connection error"};
    }
  }

  // NEW: Method to verify the 6-digit code
  static Future<Map<String, dynamic>?> verifyEmail(String email, String code) async {
    try {
      final response = await http.post(
        Uri.parse("$baseUrl/verify-email"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"email": email, "code": code}),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {"success": false, "message": "Connection error"};
    }
  }

  static Future<Map<String, dynamic>?> login(String email, String password) async {
    try {
      final response = await http.post(
        Uri.parse("$baseUrl/login"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"email": email, "password": password}),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {"success": false, "message": "Connection error"};
    }
  }

  static Future<Map<String, dynamic>> forgotPassword(String email) async {
    try {
      final response = await http.post(
        Uri.parse("$baseUrl/forgot-password"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"email": email}),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {"success": false, "message": "Server unreachable"};
    }
  }

  // ... (Keep your existing Data Fetching and Sync methods below) ...
  static Future<List<dynamic>> getPrescriptions(String userId) async {
    try {
      final response = await http.get(Uri.parse("$baseUrl/prescriptions/$userId")).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
    } catch (e) { debugPrint("Fetch Meds error: $e"); }
    return [];
  }

  static Future<List<dynamic>> getHistory(String userId) async {
    try {
      final response = await http.get(Uri.parse("$baseUrl/history/$userId")).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
    } catch (e) { debugPrint("Fetch History error: $e"); }
    return [];
  }

  static Future<Map<String, dynamic>?> addBatchPrescriptions(List<Map<String, dynamic>> prescriptions) async {
    try {
      final response = await http.post(Uri.parse("$baseUrl/prescriptions/batch"), headers: {"Content-Type": "application/json"}, body: jsonEncode(prescriptions)).timeout(const Duration(seconds: 15));
      return jsonDecode(response.body);
    } catch (e) { return null; }
  }

  static Future<Map<String, dynamic>?> addBatchHistory(List<Map<String, dynamic>> logs) async {
    try {
      final response = await http.post(Uri.parse("$baseUrl/history/batch"), headers: {"Content-Type": "application/json"}, body: jsonEncode(logs)).timeout(const Duration(seconds: 15));
      return jsonDecode(response.body);
    } catch (e) { return null; }
  }
/*
  static Future<String> transcribeAudio(File audioFile) async {
    try {
      var request = http.MultipartRequest('POST', Uri.parse("$baseUrl/transcribe"));
      request.files.add(await http.MultipartFile.fromPath('file', audioFile.path));
      var res = await request.send();
      var response = await http.Response.fromStream(res);
      if (response.statusCode == 200) return jsonDecode(response.body)['text'] ?? "";
    } catch (e) { debugPrint("Transcription error: $e"); }
    return "";
  }
*/
  static Future<bool> deletePrescription(String serverId) async {
    try {
      final res = await http.delete(Uri.parse("$baseUrl/prescriptions/$serverId"));
      return res.statusCode == 200;
    } catch (e) { return false; }
  }

  static Future<bool> deleteAllHistory(String userId) async {
    try {
      final res = await http.delete(Uri.parse("$baseUrl/history/all/$userId"));
      return res.statusCode == 200;
    } catch (e) { return false; }
  }
}