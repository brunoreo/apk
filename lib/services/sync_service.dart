
import 'package:uuid/uuid.dart';
import 'api_service.dart';
import '../database/database_helper.dart';
import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';

class SyncService {
  static bool _isSyncing = false;

  static Future<void> performManualSync(String userId) async {
    if (_isSyncing) {
      debugPrint("Sync already in progress... skipping.");
      return;
    }

    _isSyncing = true;
    final db = await DatabaseHelper.instance.database;

    try {
      // 1. UPLOAD DELETIONS (Clear the queue)
final deleteQueue = await db.query('sync_delete_queue');
for (var item in deleteQueue) {
  final serverId = item['server_id'] as String;
  
  // Attempt the delete
  bool success = await ApiService.deletePrescription(serverId);
  
  
  if (success) { 
    await db.delete('sync_delete_queue', where: 'id = ?', whereArgs: [item['id']]);
    debugPrint("Successfully cleared $serverId from delete queue.");
  } else {
    
    debugPrint("Failed to delete $serverId, will try again next time.");
  }
}
      /*
      // 1. UPLOAD DELETIONS (Clear the queue)
      final deleteQueue = await db.query('sync_delete_queue');
      for (var item in deleteQueue) {
        bool success = await ApiService.deletePrescription(item['server_id'] as String);
        if (success) {
          await db.delete('sync_delete_queue', where: 'id = ?', whereArgs: [item['id']]);
        }
      }*/

      // 2. PUSH NEW/UPDATED MEDS (Prescriptions)
      final unsyncedMeds = await db.query('prescriptions', 
          where: 'is_synced = 0 AND user_id = ?', whereArgs: [userId]);
      
      if (unsyncedMeds.isNotEmpty) {
        final batchMeds = unsyncedMeds.map((m) {
          var map = Map<String, dynamic>.from(m);
          // MongoDB expects an array for times
          map['times'] = m['times'].toString().split(',').map((e) => e.trim()).toList();
          return map;
        }).toList();

        final response = await ApiService.addBatchPrescriptions(batchMeds);
        if (response != null && response['success'] == true) {
          await db.update('prescriptions', {'is_synced': 1}, 
              where: 'user_id = ? AND is_synced = 0', whereArgs: [userId]);
        }
      }

      // 3. PUSH NEW HISTORY (Logs)
      final unsyncedHistory = await db.query('history', 
          where: 'is_synced = 0 AND user_id = ?', whereArgs: [userId]);
      
      if (unsyncedHistory.isNotEmpty) {
        final response = await ApiService.addBatchHistory(List<Map<String, dynamic>>.from(unsyncedHistory));
        if (response != null && response['success'] == true) {
          await db.update('history', {'is_synced': 1}, 
              where: 'user_id = ? AND is_synced = 0', whereArgs: [userId]);
        }
      }

      // 4. PULL & RECONCILE (Download from Cloud)
      // This ensures if you login on a new phone, all your data comes back.
      final List<dynamic> remoteMeds = await ApiService.getPrescriptions(userId);
      for (var med in remoteMeds) {
        await db.insert(
          'prescriptions',
          {
            'local_id': med['local_id'] ?? const Uuid().v4(),
            'server_id': med['_id'].toString(),
            'user_id': userId,
            'medication_name': med['medication_name'],
            'condition': med['condition'],
            'times': (med['times'] as List).join(', '),
            'start_date': med['start_date'],
            'end_date': med['end_date'],
            'last_taken_date': med['last_taken_date'],
            'is_synced': 1,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      final List<dynamic> remoteHistory = await ApiService.getHistory(userId);
      for (var h in remoteHistory) {
        await db.insert(
          'history',
          {
            'local_id': h['local_id'] ?? const Uuid().v4(),
            'server_id': h['_id'].toString(),
            'user_id': userId,
            'medication_name': h['medication_name'],
            'condition': h['condition'],
            'date': h['date'],
            'time': h['time'],
            'is_synced': 1,
            'created_at': h['created_at'],
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      debugPrint("Sync Complete");
    } catch (e) {
      debugPrint("Sync Error: $e");
    } finally {
      _isSyncing = false;
    }
  }
}