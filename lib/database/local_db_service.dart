
import 'database_helper.dart';

class LocalDbService {
  final dbHelper = DatabaseHelper.instance;

  // ---------------- Prescriptions ----------------
  Future<int> addPrescription(Map<String, dynamic> row) async {
    final db = await dbHelper.database;
    return await db.insert('prescriptions', row);
  }

  Future<List<Map<String, dynamic>>> getPrescriptions(String userId) async {
    final db = await dbHelper.database;
    return await db.query('prescriptions', where: 'user_id = ?', whereArgs: [userId]);
  }

  Future<int> updatePrescription(int id, Map<String, dynamic> row) async {
    final db = await dbHelper.database;
    return await db.update('prescriptions', row, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deletePrescription(int id) async {
    final db = await dbHelper.database;
    return await db.delete('prescriptions', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------- History ----------------
  Future<int> addHistory(Map<String, dynamic> row) async {
    final db = await dbHelper.database;
    return await db.insert('history', row);
  }

  Future<List<Map<String, dynamic>>> getHistory(String userId) async {
    final db = await dbHelper.database;
    return await db.query(
      'history',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
    );
  }
}
