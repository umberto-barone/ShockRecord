/// SCOPO: Gestire la persistenza dei dati dell'applicazione tramite un database SQLite.
/// COSA FA: Inizializza il database, crea le tabelle per i setup della bici e fornisce metodi CRUD (Create, Read, Update, Delete) per i record BikeSetup.
/// COLLEGATO A: BikeSetup, sqflite package.
import 'package:path/path.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('bike_setup.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 3,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE bike_setups (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bikeSetupName TEXT NOT NULL UNIQUE,
        forkName TEXT NOT NULL,
        maxForkTravel REAL NOT NULL,
        shockName TEXT NOT NULL,
        maxShockTravel REAL NOT NULL,
        wheelTravel REAL NOT NULL,
        averageLeverageRatio REAL NOT NULL DEFAULT 0,
        forkHsc TEXT,
        forkHsr TEXT,
        forkLsc TEXT,
        forkLsr TEXT,
        forkTokens TEXT,
        forkPsi TEXT,
        shockHsc TEXT,
        shockHsr TEXT,
        shockLsc TEXT,
        shockLsr TEXT,
        shockTokens TEXT,
        shockPsi TEXT,
        lrStart REAL,
        lrSag REAL,
        lrEnd REAL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await db.execute('DROP TABLE IF EXISTS bike_setups');
      await _createDB(db, newVersion);
    }
  }

  Future<bool> bikeSetupNameExists(String name, {int? excludeId}) async {
    final db = await database;

    final result = await db.query(
      'bike_setups',
      columns: ['id'],
      where: excludeId != null
          ? 'bikeSetupName = ? AND id != ?'
          : 'bikeSetupName = ?',
      whereArgs: excludeId != null ? [name.trim(), excludeId] : [name.trim()],
      limit: 1,
    );

    return result.isNotEmpty;
  }

  Future<int> saveBikeSetup(BikeSetup setup) async {
    final db = await database;
    final data = setup.toMap();

    if (setup.id == null) {
      return await db.insert(
        'bike_setups',
        data,
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    }

    final updatedRows = await db.update(
      'bike_setups',
      data,
      where: 'id = ?',
      whereArgs: [setup.id],
      conflictAlgorithm: ConflictAlgorithm.abort,
    );

    if (updatedRows == 0) {
      throw Exception('Update fallito: nessun record trovato con id=${setup.id}');
    }

    return setup.id!;
  }

  Future<BikeSetup?> getBikeSetupByName(String name) async {
    final db = await database;

    final maps = await db.query(
      'bike_setups',
      where: 'bikeSetupName = ?',
      whereArgs: [name.trim()],
      limit: 1,
    );

    if (maps.isEmpty) return null;
    return BikeSetup.fromMap(maps.first);
  }

  Future<List<BikeSetup>> readAllBikeSetups() async {
    final db = await database;

    final result = await db.query(
      'bike_setups',
      orderBy: 'bikeSetupName ASC',
    );

    return result.map((json) => BikeSetup.fromMap(json)).toList();
  }

  Future<int> deleteBikeSetup(String name) async {
    final db = await database;

    return await db.delete(
      'bike_setups',
      where: 'bikeSetupName = ?',
      whereArgs: [name.trim()],
    );
  }

  Future<void> close() async {
    final db = await database;
    await db.close();
  }
}