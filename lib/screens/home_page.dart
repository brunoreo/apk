
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
//import 'package:sqflite/sqflite.dart'; 
import '../database/database_helper.dart';
import '../services/sync_service.dart';
import '../services/session_manager.dart';
import '../services/notification_service.dart';
import 'login_page.dart';
import 'add_prescription_page.dart';
import 'medication_page.dart';
import 'history_page.dart';

class HomePage extends StatefulWidget {
  final String userId;
  const HomePage({super.key, required this.userId});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Map<String, dynamic>> _todayMeds = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _refreshData();
  }

  // --- THE GOOGLE PHOTOS HANDSHAKE ---
  Future<void> _refreshData() async {
    if (!mounted) return;
    
    final db = await DatabaseHelper.instance.database;
    
    // 1. Instant Local Load
    final localData = await db.query('prescriptions', 
        where: 'user_id = ?', whereArgs: [widget.userId]);

    if (mounted) {
      setState(() {
        _todayMeds = List<Map<String, dynamic>>.from(localData);
        _isLoading = false; 
      });
    }

    // 2. Silent Background Sync (Non-blocking)
    SyncService.performManualSync(widget.userId).then((_) async {
      // 3. Update screen only if sync brought new data
      final freshData = await db.query('prescriptions', 
          where: 'user_id = ?', whereArgs: [widget.userId]);
      if (mounted) {
        setState(() {
          _todayMeds = List<Map<String, dynamic>>.from(freshData);
        });
        // ADD THIS LINE HERE TOO:
        await scheduleTodayNotifications(_todayMeds);
      }
    });
  }

  bool _isDue(String scheduledTimes) {
    try {
      final now = DateTime.now();
      final currentTimeStr = DateFormat('HH:mm').format(now);
      List<String> timesList = scheduledTimes.split(',').map((e) => e.trim()).toList();
      return timesList.any((time) => time.compareTo(currentTimeStr) <= 0);
    } catch (e) { return false; }
  }

  Future<void> _markAsTaken(Map<String, dynamic> med) async {
    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);
    final timeStr = DateFormat('HH:mm').format(now);

    final db = await DatabaseHelper.instance.database;
    
    // Update local prescription
    await db.update('prescriptions',
      {'last_taken_date': todayStr, 'is_synced': 0},
      where: 'local_id = ?', whereArgs: [med['local_id']],
    );

    // Insert into local history with a NEW local_id
    await db.insert('history', {
      'local_id': const Uuid().v4(),
      'user_id': widget.userId,
      'medication_name': med['medication_name'],
      'condition': med['condition'],
      'date': todayStr,
      'time': timeStr,
      'created_at': now.toIso8601String(),
      'is_synced': 0 
    });

    _refreshData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("MediGuide", style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.sync), onPressed: _refreshData),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            onPressed: () async {
              await SessionManager.logout();
              if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginPage()));
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refreshData,
              child: Column(
                children: [
                  _buildHeader(),
                  Expanded(child: _todayMeds.isEmpty ? _buildEmpty() : _buildList()),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.add),
        onPressed: () async {
          final result = await Navigator.push(context, MaterialPageRoute(builder: (_) => AddPrescriptionPage(userId: widget.userId)));
          if (result == true) _refreshData();
        },
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      color: Colors.blue.shade50,
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Today, ${DateFormat('MMM dd').format(DateTime.now())}", style: const TextStyle(fontSize: 14)),
          const Text("Medication Plan", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildList() {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    return ListView.builder(
      padding: const EdgeInsets.all(15),
      itemCount: _todayMeds.length,
      itemBuilder: (context, index) {
        final med = _todayMeds[index];
        bool alreadyTaken = med['last_taken_date'] == today;
        bool isDue = _isDue(med['times'] ?? "");

        return Card(
          key: ValueKey("today_${med['local_id']}"), 
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: alreadyTaken ? Colors.green.shade100 : Colors.blue.shade100,
              child: Icon(Icons.medication, color: alreadyTaken ? Colors.green : Colors.blue),
            ),
            title: Text(med['medication_name'], style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text("Times: ${med['times']}"),
            trailing: alreadyTaken 
              ? const Icon(Icons.check_circle, color: Colors.green)
              : (isDue 
                  ? ElevatedButton(onPressed: () => _markAsTaken(med), child: const Text("TAKE"))
                  : const Text("Upcoming", style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic))),
          ),
        );
      },
    );
  }

  Widget _buildEmpty() {
    return ListView(children: [
      SizedBox(height: MediaQuery.of(context).size.height * 0.2),
      const Center(child: Text("No medications scheduled for today.")),
    ]);
  }

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: 0,
      onTap: (index) {
        if (index == 1) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MedicationPage(userId: widget.userId)));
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