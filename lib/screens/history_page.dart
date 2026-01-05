
import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import '../services/api_service.dart';
import '../services/sync_service.dart';
import 'home_page.dart';
import 'medication_page.dart';

class HistoryPage extends StatefulWidget {
  final String userId;
  const HistoryPage({super.key, required this.userId});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Map<String, dynamic>> _historyList = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAndSyncHistory();
  }

  Future<void> _loadAndSyncHistory() async {
    if (!mounted) return;
    final db = await DatabaseHelper.instance.database;

    // 1. FAST LOAD from SQLite
    final localData = await db.query('history', where: 'user_id = ?', whereArgs: [widget.userId], orderBy: 'date DESC, time DESC');
    if (mounted) {
      setState(() {
        _historyList = List<Map<String, dynamic>>.from(localData);
        _isLoading = false;
      });
    }

    // 2. BACKGROUND SYNC
    SyncService.performManualSync(widget.userId).then((_) async {
      final freshData = await db.query('history', where: 'user_id = ?', whereArgs: [widget.userId], orderBy: 'date DESC, time DESC');
      if (mounted) {
        setState(() { _historyList = List<Map<String, dynamic>>.from(freshData); });
      }
    });
  }

  Future<void> _clearHistory() async {
    if (_historyList.isEmpty) return;
    final confirm = await _confirmDeleteDialog();
    if (confirm != true) return;

    setState(() => _isLoading = true);
    await ApiService.deleteAllHistory(widget.userId);
    final db = await DatabaseHelper.instance.database;
    await db.delete('history', where: 'user_id = ?', whereArgs: [widget.userId]);
    _loadAndSyncHistory();
  }

  Future<bool?> _confirmDeleteDialog() => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text("Clear History?"),
      content: const Text("This removes all logs from the device and cloud."),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("Cancel")),
        ElevatedButton(onPressed: () => Navigator.pop(context, true), style: ElevatedButton.styleFrom(backgroundColor: Colors.red), child: const Text("Clear All")),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text("Adherence History", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.sync, color: Colors.blue), onPressed: _loadAndSyncHistory),
          IconButton(icon: const Icon(Icons.delete_sweep, color: Colors.redAccent), onPressed: _clearHistory),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAndSyncHistory,
              child: Column(
                children: [
                  _buildHeader(),
                  Expanded(
                    child: _historyList.isEmpty
                        ? _buildEmptyState()
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _historyList.length,
                            itemBuilder: (context, index) => _buildHistoryCard(_historyList[index]),
                          ),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildHeader() => Container(
    padding: const EdgeInsets.all(20),
    color: Colors.blue.shade50,
    width: double.infinity,
    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text("Your track record", style: TextStyle(fontSize: 14)),
      Text("Adherence Logs", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
    ]),
  );

  Widget _buildEmptyState() => ListView(children: [
    SizedBox(height: MediaQuery.of(context).size.height * 0.2),
    const Icon(Icons.history_toggle_off, size: 80, color: Colors.grey),
    const Center(child: Text("No records yet.")),
  ]);

  Widget _buildHistoryCard(Map<String, dynamic> item) {
    bool isSynced = item["is_synced"] == 1;
    return Card(
      key: ValueKey("hist_${item['local_id']}"),
      elevation: 0,
      color: Colors.blue.withOpacity(0.05),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isSynced ? Colors.green.shade400 : Colors.orange.shade300,
          child: Icon(isSynced ? Icons.check : Icons.cloud_upload, color: Colors.white, size: 20),
        ),
        title: Text(item["medication_name"], style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text("Taken: ${item["date"]} at ${item["time"]}"),
      ),
    );
  }

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: 2,
      onTap: (index) {
        if (index == 0) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => HomePage(userId: widget.userId)));
        if (index == 1) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MedicationPage(userId: widget.userId)));
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.today), label: "Today"),
        BottomNavigationBarItem(icon: Icon(Icons.list_alt), label: "Meds"),
        BottomNavigationBarItem(icon: Icon(Icons.history), label: "History"),
      ],
    );
  }
}
