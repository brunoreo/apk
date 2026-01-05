


import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart'; 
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

  bool _isProcessing = false;

  @override
  void dispose() {
    _medNameController.dispose();
    _conditionController.dispose();
    _startDateController.dispose();
    _endDateController.dispose();
    _timesController.dispose();
    super.dispose();
  }

  // ---------------- DATE & TIME PICKERS ----------------

  Future<void> _selectDate(TextEditingController controller) async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null) {
      setState(() {
        controller.text = DateFormat('dd/MM/yyyy').format(picked);
      });
    }
  }

  Future<void> _selectTime() async {
    TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null) {
      final now = DateTime.now();
      final dt = DateTime(now.year, now.month, now.day, picked.hour, picked.minute);
      final formattedTime = DateFormat('HH:mm').format(dt);
      
      setState(() {
        if (_timesController.text.isEmpty) {
          _timesController.text = formattedTime;
        } else {
          List<String> currentTimes = _timesController.text.split(', ').map((e) => e.trim()).toList();
          if (!currentTimes.contains(formattedTime)) {
            currentTimes.add(formattedTime);
            currentTimes.sort();
            _timesController.text = currentTimes.join(', ');
          }
        }
      });
    }
  }

  // ---------------- FORM SUBMISSION ----------------

  Future<void> _submitForm() async {
    if (_medNameController.text.isEmpty || _startDateController.text.isEmpty || _timesController.text.isEmpty) {
      _showError("Required fields missing.");
      return;
    }
    
    setState(() => _isProcessing = true);
    
    try {
      final db = await DatabaseHelper.instance.database;
      final String localId = const Uuid().v4();

      await db.insert('prescriptions', {
        "local_id": localId,
        "user_id": widget.userId,
        "medication_name": _medNameController.text.trim(),
        "condition": _conditionController.text.trim(),
        "start_date": _startDateController.text.trim(),
        "end_date": _endDateController.text.trim(),
        "times": _timesController.text.trim(),
        "updated_at": DateTime.now().toIso8601String(),
        "is_synced": 0,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Added Successfully")));
        Navigator.pop(context, true);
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
                  const SizedBox(height: 10),
                  _buildTextField(_medNameController, "Medication Name", Icons.medication),
                  _buildTextField(_conditionController, "Condition", Icons.health_and_safety),
                  Row(
                    children: [
                      Expanded(
                        child: _buildTextField(
                          _startDateController, 
                          "Start Date", 
                          Icons.calendar_today, 
                          onTap: () => _selectDate(_startDateController),
                          readOnly: true
                        )
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTextField(
                          _endDateController, 
                          "End Date", 
                          Icons.calendar_month, 
                          onTap: () => _selectDate(_endDateController),
                          readOnly: true
                        )
                      ),
                    ],
                  ),
                  _buildTextField(
                    _timesController, 
                    "Times (Tap clock to add)", 
                    Icons.access_time, 
                    onTap: _selectTime,
                    readOnly: true
                  ),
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
                      child: _isProcessing 
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text("SAVE PRESCRIPTION", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16)),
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

  Widget _buildTextField(TextEditingController controller, String label, IconData icon, {VoidCallback? onTap, bool readOnly = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller, 
        readOnly: readOnly,
        onTap: onTap,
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
}