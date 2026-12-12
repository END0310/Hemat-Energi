import 'package:sqflite/sqflite.dart';
import '../../domain/models/user.dart';
import '../services/database_helper.dart';

/// Repository untuk operasi tabel 'users' di SQLite
class UserRepository {
  final DatabaseHelper _dbHelper;

  UserRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  /// Tambah user baru ke database
  Future<int> insertUser(User user) async {
    try {
      final db = await _dbHelper.database;
      return await db.insert('users', user.toMap());
    } catch (e) {
      throw Exception('Gagal menyimpan data pengguna: $e');
    }
  }

  /// Ambil user berdasarkan email unik (lowercase)
  Future<User?> getUserByEmail(String email) async {
    try {
      final db = await _dbHelper.database;
      final results = await db.query(
        'users',
        where: 'email = ?',
        whereArgs: [email.toLowerCase().trim()],
        limit: 1,
      );

      if (results.isNotEmpty) {
        return User.fromMap(results.first);
      }
      return null;
    } catch (e) {
      throw Exception('Gagal mencari akun pengguna: $e');
    }
  }

  /// Ambil user berdasarkan username unik (lowercase)
  Future<User?> getUserByUsername(String username) async {
    try {
      final db = await _dbHelper.database;
      final results = await db.query(
        'users',
        where: 'username = ?',
        whereArgs: [username.toLowerCase().trim()],
        limit: 1,
      );

      if (results.isNotEmpty) {
        return User.fromMap(results.first);
      }
      return null;
    } catch (e) {
      throw Exception('Gagal mencari username pengguna: $e');
    }
  }

  /// Ambil 1 akun yang sama baik ketika pengguna mengetik Email maupun Username saat Login
  Future<User?> getUserByEmailOrUsername(String identifier) async {
    try {
      final db = await _dbHelper.database;
      final clean = identifier.toLowerCase().trim();
      final results = await db.query(
        'users',
        where: 'email = ? OR username = ?',
        whereArgs: [clean, clean],
        limit: 1,
      );

      if (results.isNotEmpty) {
        return User.fromMap(results.first);
      }
      return null;
    } catch (e) {
      throw Exception('Gagal mencari akun pengguna: $e');
    }
  }

  /// Ambil user berdasarkan ID
  Future<User?> getUserById(int id) async {
    try {
      final db = await _dbHelper.database;
      final results = await db.query(
        'users',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );

      if (results.isNotEmpty) {
        return User.fromMap(results.first);
      }
      return null;
    } catch (e) {
      throw Exception('Gagal memuat profil pengguna: $e');
    }
  }

  /// Simpan / sinkronkan data user dari server MySQL ke dalam cache SQLite lokal
  /// tanpa bentrok constraint UNIQUE pada id, email, ataupun username.
  Future<void> cacheServerUser(User user) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.delete(
        'users',
        where: 'id = ? OR email = ? OR username = ?',
        whereArgs: [
          user.id ?? -1,
          user.email.toLowerCase().trim(),
          user.username.toLowerCase().trim(),
        ],
      );
      await txn.insert(
        'users',
        user.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  /// Ubah nama profil pengguna berdasarkan ID (AUTH-04)
  Future<int> updateUserName(int id, String nama) async {
    try {
      final db = await _dbHelper.database;
      return await db.update(
        'users',
        {'nama': nama.trim()},
        where: 'id = ?',
        whereArgs: [id],
      );
    } catch (e) {
      throw Exception('Gagal memperbarui nama pengguna: $e');
    }
  }
}
