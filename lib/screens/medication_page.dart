
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../database/database_helper.dart';
import '../services/sync_service.dart';
import 'home_page.dart';
import 'history_page.dart';

class MedicationPage extends StatefulWidget {
  final String userId;
  const MedicationPage({super.key, required this.userId});

  @override
  State<MedicationPage> createState() => _MedicationPageState();
}

class _MedicationPageState extends State<MedicationPage> {
  bool isLoading = true;
  List<Map<String, dynamic>> medications = [];

  @override
  void initState() {
    super.initState();
    _loadAndSync();
  }

  // --- RECONCILIATION LOGIC ---
  Future<void> _loadAndSync() async {
    if (!mounted) return;
    final db = await DatabaseHelper.instance.database;

    // 1. Instant Load from SQLite
    final localData = await db.query('prescriptions', where: 'user_id = ?', whereArgs: [widget.userId]);
    if (mounted) {
      setState(() {
        medications = List<Map<String, dynamic>>.from(localData);
        isLoading = false;
      });
    }

    // 2. Perform Silent Background Sync
    SyncService.performManualSync(widget.userId).then((_) async {
      final freshData = await db.query('prescriptions', where: 'user_id = ?', whereArgs: [widget.userId]);
      if (mounted) {
        setState(() {
          medications = List<Map<String, dynamic>>.from(freshData);
        });
      }
    });
  }

  // --- EDIT LOGIC ---
  Future<void> _showEditDialog(Map<String, dynamic> med) async {
    final nameController = TextEditingController(text: med["medication_name"]);
    final conditionController = TextEditingController(text: med["condition"]);
    final timesController = TextEditingController(text: med["times"]);

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Edit Prescription"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameController, decoration: const InputDecoration(labelText: "Medication Name")),
              TextField(controller: conditionController, decoration: const InputDecoration(labelText: "Condition")),
              TextField(controller: timesController, decoration: const InputDecoration(labelText: "Times (HH:mm, HH:mm)")),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () async {
              final db = await DatabaseHelper.instance.database;
              await db.update(
                'prescriptions',
                {
                  'medication_name': nameController.text.trim(),
                  'condition': conditionController.text.trim(),
                  'times': timesController.text.trim(),
                  'is_synced': 0, // Mark for update in background
                  'updated_at': DateTime.now().toIso8601String(),
                },
                where: 'local_id = ?',
                whereArgs: [med["local_id"]],
              );
              if (mounted) Navigator.pop(context);
              _loadAndSync();
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  // --- DELETE LOGIC ---
  Future<void> _deleteMedication(String localId, String? serverId) async {
    final confirmed = await _confirmDialog("Delete", "Delete this medication permanently?");
    if (!confirmed) return;

    final db = await DatabaseHelper.instance.database;
    
    // 1. Local Delete
    await db.delete('prescriptions', where: 'local_id = ?', whereArgs: [localId]);

    // 2. Queue for Cloud Delete if it exists on server
    if (serverId != null) {
      await db.insert('sync_delete_queue', {
        'server_id': serverId,
        'table_name': 'prescriptions',
        'queued_at': DateTime.now().toIso8601String(),
      });
      // Try a fast delete but don't wait for it
      ApiService.deletePrescription(serverId).catchError((e) => false);
    }
    
    _loadAndSync();
  }

  Future<bool> _confirmDialog(String title, String content) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text("Delete", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text("MediGuide", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.sync, color: Colors.blue), onPressed: _loadAndSync),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAndSync,
              child: Column(
                children: [
                  _buildHeader(),
                  Expanded(
                    child: medications.isEmpty
                        ? _buildEmptyState()
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: medications.length,
                            itemBuilder: (context, index) => _buildMedCard(medications[index]),
                          ),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: _buildBottomNav(),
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
          Text("Manage your meds", style: TextStyle(fontSize: 14)),
          Text("Medication List", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.2),
        const Center(child: Icon(Icons.medical_services_outlined, size: 80, color: Colors.grey)),
        const SizedBox(height: 16),
        const Center(child: Text("No medications found.", style: TextStyle(color: Colors.grey, fontSize: 16))),
      ],
    );
  }

  Widget _buildMedCard(Map<String, dynamic> med) {
    bool isSynced = med["is_synced"] == 1;
    return Card(
      key: ValueKey("med_${med['local_id']}"), // Using local_id for stability
      elevation: 0,
      color: Colors.blue.withOpacity(0.05),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        title: Row(
          children: [
            Expanded(child: Text(med["medication_name"], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
            Icon(isSynced ? Icons.cloud_done : Icons.cloud_upload, size: 18, color: isSynced ? Colors.green : Colors.orange),
          ],
        ),
        subtitle: Text("${med["condition"]}\nSchedule: ${med["times"]}"),
        trailing: Wrap(
          children: [
            IconButton(icon: const Icon(Icons.edit_outlined, color: Colors.blue), onPressed: () => _showEditDialog(med)),
            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () => _deleteMedication(med["local_id"], med["server_id"])),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: 1,
      onTap: (index) {
        if (index == 0) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => HomePage(userId: widget.userId)));
        if (index == 2) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => HistoryPage(userId: widget.userId)));
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.today), label: "Today"),
        BottomNavigationBarItem(icon: Icon(Icons.list_alt), label: "Meds"),
        BottomNavigationBarItem(icon: Icon(Icons.history), label: "History"),
      ],
    );
  }
}