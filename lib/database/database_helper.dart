
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('mediguide.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  Future _createDB(Database db, int version) async {
    const textType = 'TEXT';
    const boolType = 'INTEGER'; // SQLite uses 0/1 for booleans
    const idType = 'TEXT PRIMARY KEY'; // UUIDs are stored as strings

    // 1. PRESCRIPTIONS TABLE
    await db.execute('''
      CREATE TABLE prescriptions (
        local_id $idType,
        server_id $textType,
        user_id $textType NOT NULL,
        medication_name $textType NOT NULL,
        condition $textType,
        start_date $textType,
        end_date $textType,
        times $textType,
        last_taken_date $textType,
        is_synced $boolType DEFAULT 0,
        updated_at $textType
      )
    ''');

    // 2. HISTORY TABLE
    await db.execute('''
      CREATE TABLE history (
        local_id $idType,
        server_id $textType,
        user_id $textType NOT NULL,
        medication_name $textType NOT NULL,
        condition $textType,
        date $textType NOT NULL,
        time $textType NOT NULL,
        is_synced $boolType DEFAULT 0,
        created_at $textType
      )
    ''');

    // 3. DELETE QUEUE (For Offline Deletions)
    await db.execute('''
      CREATE TABLE sync_delete_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        server_id $textType NOT NULL,
        table_name $textType NOT NULL,
        queued_at $textType
      )
    ''');
  }

  // --- HELPER: CLEAR DATABASE ON LOGOUT ---
  Future<void> clearAllData() async {
    final db = await instance.database;
    await db.delete('prescriptions');
    await db.delete('history');
    await db.delete('sync_delete_queue');
  }

  Future close() async {
    final db = await instance.database;
    db.close();
  }
}