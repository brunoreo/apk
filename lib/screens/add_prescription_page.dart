
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart'; 
import '../services/api_service.dart';
import '../database/database_helper.dart';
import '../services/sync_service.dart';

class AddPrescriptionPage extends StatefulWidget {
  final String userId;
  const AddPrescriptionPage({super.key, required this.userId});

  @override
  State<AddPrescriptionPage> createState() => _AddPrescriptionPageState();
}

class _AddPrescriptionPageState extends State<AddPrescriptionPage> {
  final _medNameController = TextEditingController();
  final _conditionController = TextEditingController();
  final _startDateController = TextEditingController();
  final _endDateController = TextEditingController();
  final _timesController = TextEditingController();

  final _recorder = AudioRecorder();
  bool _isRecording = false;
  bool _isProcessing = false;
  String _recognizedText = "";

  @override
  void dispose() {
    _recorder.dispose();
    _medNameController.dispose();
    _conditionController.dispose();
    _startDateController.dispose();
    _endDateController.dispose();
    _timesController.dispose();
    super.dispose();
  }

  // ---------------- VOICE LOGIC (Whisper AI) ----------------

  Future<void> _handleMicPress() async {
    try {
      if (_isRecording) {
        await _stopAndProcess();
      } else {
        await _startRecording();
      }
    } catch (e) {
      _showError("Microphone Error: $e");
    }
  }

  Future<void> _startRecording() async {
    final bool hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      _showError("Permission Denied.");
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/temp_audio_${DateTime.now().millisecondsSinceEpoch}.wav';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.wav), path: path);
    setState(() => _isRecording = true);
  }

  Future<void> _stopAndProcess() async {
    final path = await _recorder.stop();
    setState(() { _isRecording = false; _isProcessing = true; });
    if (path == null) {
      _showError("Audio recording failed.");
      setState(() => _isProcessing = false);
      return;
    }
    try {
      final text = await ApiService.transcribeAudio(File(path));
      if (text.trim().isEmpty) {
        _showError("Whisper couldn't hear anything.");
      } else {
        setState(() => _recognizedText = text);
        _smartParse(text);
      }
    } catch (e) {
      _showError("AI Transcription Error.");
    } finally {
      setState(() => _isProcessing = false);
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }

  void _smartParse(String text) {
    final lower = text.toLowerCase();
    final now = DateTime.now();
    
    final medMatch = RegExp(r'(?:take|using|start)\s+([a-zA-Z0-9]+)').firstMatch(lower);
    if (medMatch != null) _medNameController.text = _capitalize(medMatch.group(1)!);
    
    final condMatch = RegExp(r'(?:for|treat|against)\s+([a-zA-Z\s]+?)(?=\s+from|\s+at|\s+starting|$)').firstMatch(lower);
    if (condMatch != null) _conditionController.text = condMatch.group(1)!.trim();
    
    _startDateController.text = _parseDate(lower, now, isStart: true);
    _endDateController.text = _parseDate(lower, now, isStart: false);
    
    final timeMatches = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*(am|pm|in the morning|in the evening|at night)?').allMatches(lower);
    List<String> validTimes = [];
    for (var m in timeMatches) {
      int hour = int.parse(m.group(1)!);
      int min = int.parse(m.group(2) ?? "00");
      String period = m.group(3) ?? "";
      if (period.contains("pm") || period.contains("evening") || period.contains("night")) {
        if (hour < 12) hour += 12;
      } else if (period.contains("am") || period.contains("morning")) {
        if (hour == 12) hour = 0;
      }
      if (hour >= 0 && hour < 24) {
        validTimes.add("${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}");
      }
    }
    if (validTimes.isNotEmpty) _timesController.text = validTimes.toSet().join(', ');
  }

  String _parseDate(String text, DateTime now, {required bool isStart}) {
    DateTime target = now;
    if (text.contains("tomorrow")) {
      target = now.add(const Duration(days: 1));
    } else if (text.contains("next")) {
      final days = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"];
      for (int i = 0; i < days.length; i++) {
        if (text.contains(days[i])) {
          int diff = (i + 1) - now.weekday;
          if (diff <= 0) diff += 7;
          target = now.add(Duration(days: diff));
          break;
        }
      }
    }
    return DateFormat('yyyy-MM-dd').format(target);
  }

  String _capitalize(String s) => s.isNotEmpty ? s[0].toUpperCase() + s.substring(1) : s;

  // ---------------- FORM SUBMISSION ----------------

  Future<void> _submitForm() async {
    if (_medNameController.text.isEmpty || _startDateController.text.isEmpty || _timesController.text.isEmpty) {
      _showError("Required fields missing.");
      return;
    }
    
    setState(() => _isProcessing = true);
    
    try {
      final db = await DatabaseHelper.instance.database;
      
      // GENERATE A UNIQUE LOCAL ID (The Secret to No Duplicates)
      final String localId = const Uuid().v4();

      await db.insert('prescriptions', {
        "local_id": localId, // Anchor ID
        "user_id": widget.userId,
        "medication_name": _medNameController.text.trim(),
        "condition": _conditionController.text.trim(),
        "start_date": _startDateController.text.trim(),
        "end_date": _endDateController.text.trim(),
        "times": _timesController.text.trim(),
        "updated_at": DateTime.now().toIso8601String(),
        "is_synced": 0, // Mark for background sync
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Saved locally!")));
        Navigator.pop(context, true);
        
        // TRIGGER BACKGROUND SYNC (Quietly)
        SyncService.performManualSync(widget.userId);
      }
    } catch (e) {
      _showError("Storage Error: $e");
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.redAccent));
  }

  // ---------------- UI BUILDER ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        title: const Text("Add Prescription", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildHeader(),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  _buildVoiceFeedback(),
                  const SizedBox(height: 25),
                  _buildTextField(_medNameController, "Medication Name", Icons.medication),
                  _buildTextField(_conditionController, "Condition", Icons.health_and_safety),
                  Row(
                    children: [
                      Expanded(child: _buildTextField(_startDateController, "Start Date", Icons.calendar_today)),
                      const SizedBox(width: 12),
                      Expanded(child: _buildTextField(_endDateController, "End Date", Icons.calendar_month)),
                    ],
                  ),
                  _buildTextField(_timesController, "Times (e.g. 08:00, 20:00)", Icons.access_time),
                  const SizedBox(height: 30),
                  _isProcessing 
                    ? const CircularProgressIndicator() 
                    : _buildMicUI(),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        elevation: 0,
                      ),
                      onPressed: _isProcessing ? null : _submitForm,
                      child: const Text("SAVE PRESCRIPTION", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16)),
                    ),
                  )
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      color: Colors.blue.shade50,
      width: double.infinity,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("New Entry", style: TextStyle(fontSize: 14)),
          Text("Prescription Details", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildVoiceFeedback() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _isRecording ? Colors.red.shade50 : Colors.blue.withOpacity(0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _isRecording ? Colors.red.shade100 : Colors.blue.shade100),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.auto_awesome, size: 18, color: _isRecording ? Colors.red : Colors.blue),
              const SizedBox(width: 8),
              Text(
                _isRecording ? "Listening..." : "Smart Voice Assistant", 
                style: TextStyle(fontWeight: FontWeight.bold, color: _isRecording ? Colors.red : Colors.blue)
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _recognizedText.isEmpty ? "Tap the mic and say: 'Take 10mg Aspirin for heart every day at 8am'" : "\"$_recognizedText\"", 
            textAlign: TextAlign.center, 
            style: TextStyle(fontStyle: FontStyle.italic, color: Colors.blue.shade900, fontSize: 13)
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller, 
        decoration: InputDecoration(
          labelText: label, 
          prefixIcon: Icon(icon, color: Colors.blue), 
          filled: true,
          fillColor: Colors.grey.shade50,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
        )
      ),
    );
  }

  Widget _buildMicUI() {
    return Column(
      children: [
        GestureDetector(
          onTap: _handleMicPress,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _isRecording ? Colors.red : Colors.blue,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (_isRecording ? Colors.red : Colors.blue).withOpacity(0.3),
                  blurRadius: 15,
                  spreadRadius: 5
                )
              ]
            ),
            child: Icon(_isRecording ? Icons.stop : Icons.mic, size: 45, color: Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _isRecording ? "Recording... Tap to stop" : "Tap to use Voice AI",
          style: TextStyle(color: _isRecording ? Colors.red : Colors.grey.shade600, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}