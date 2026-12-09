const express = require('express');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const { pool } = require('../config/db');
const authenticateToken = require('../middleware/auth');

const router = express.Router();
const BCRYPT_ROUNDS = 10;

function createJwtToken(user) {
  return jwt.sign(
    { id: user.id, username: user.username, email: user.email },
    process.env.JWT_SECRET,
    { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
  );
}

function isValidEmail(value) {
  if (!value) return false;
  return /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/.test(value.trim());
}

function isValidUsername(value) {
  if (!value) return false;
  return /^[a-zA-Z0-9._]{3,30}$/.test(value.trim());
}

/**
 * AUTH-01: POST /api/auth/register
 * Mendaftarkan 1 akun baru dengan Username unik DAN Email unik yang saling terhubung.
 */
router.post('/register', async (req, res, next) => {
  try {
    const nama = (req.body.nama || '').trim();
    const username = (req.body.username || '').trim().toLowerCase();
    const email = (req.body.email || '').trim().toLowerCase();
    const password = req.body.password || '';

    if (!nama) {
      return res.status(400).json({ success: false, message: 'Nama lengkap wajib diisi.' });
    }
    if (!username || !isValidUsername(username)) {
      return res.status(400).json({
        success: false,
        message: 'Username minimal 3 karakter (huruf, angka, titik, atau garis bawah tanpa spasi).',
      });
    }
    if (!email || !isValidEmail(email)) {
      return res.status(400).json({
        success: false,
        message: 'Format email tidak valid (contoh: nama@email.com).',
      });
    }
    if (password.length < 8) {
      return res.status(400).json({
        success: false,
        message: 'Password minimal 8 karakter.',
      });
    }

    const [existingUsername] = await pool.execute(
      'SELECT id FROM users WHERE username = ? LIMIT 1',
      [username]
    );
    if (existingUsername.length > 0) {
      return res.status(400).json({
        success: false,
        message: `Username "${username}" sudah digunakan akun lain.`,
      });
    }

    const [existingEmail] = await pool.execute(
      'SELECT id FROM users WHERE email = ? LIMIT 1',
      [email]
    );
    if (existingEmail.length > 0) {
      return res.status(400).json({
        success: false,
        message: `Email "${email}" sudah terdaftar.`,
      });
    }

    const passwordHash = await bcrypt.hash(password, BCRYPT_ROUNDS);
    const [result] = await pool.execute(
      'INSERT INTO users (nama, username, email, password_hash) VALUES (?, ?, ?, ?)',
      [nama, username, email, passwordHash]
    );

    const newUser = {
      id: result.insertId,
      nama,
      username,
      email,
    };
    const token = createJwtToken(newUser);

    return res.status(201).json({
      success: true,
      data: {
        token,
        user: newUser,
      },
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * AUTH-02: POST /api/auth/login
 * Pengguna dapat login memakai Email ATAU Username menuju 1 akun yang sama.
 */
router.post('/login', async (req, res, next) => {
  try {
    const rawIdentifier =
      req.body.identifier || req.body.email_username || req.body.email || req.body.username || '';
    const identifier = rawIdentifier.trim().toLowerCase();
    const password = req.body.password || '';

    if (!identifier || !password) {
      return res.status(400).json({
        success: false,
        message: 'Email/username dan password wajib diisi.',
      });
    }

    const [rows] = await pool.execute(
      'SELECT id, nama, username, email, password_hash FROM users WHERE email = ? OR username = ? LIMIT 1',
      [identifier, identifier]
    );
    if (rows.length === 0) {
      return res.status(401).json({
        success: false,
        message: 'Email/username atau password salah.',
      });
    }

    const userRow = rows[0];
    const isMatch = await bcrypt.compare(password, userRow.password_hash);
    if (!isMatch) {
      return res.status(401).json({
        success: false,
        message: 'Email/username atau password salah.',
      });
    }

    const user = {
      id: userRow.id,
      nama: userRow.nama,
      username: userRow.username,
      email: userRow.email,
    };
    const token = createJwtToken(user);

    return res.json({
      success: true,
      data: {
        token,
        user,
      },
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * AUTH-04: GET /api/auth/me
 * Mengambil profil akun pengguna berdasarkan token JWT aktif.
 */
router.get('/me', authenticateToken, async (req, res, next) => {
  try {
    const [rows] = await pool.execute(
      'SELECT id, nama, username, email, created_at, updated_at FROM users WHERE id = ? LIMIT 1',
      [req.user.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({
        success: false,
        message: 'Pengguna tidak ditemukan.',
      });
    }

    return res.json({
      success: true,
      data: rows[0],
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * AUTH-04: PUT /api/auth/me
 * Mengubah nama profil pengguna yang sedang login.
 */
router.put('/me', authenticateToken, async (req, res, next) => {
  try {
    const nama = (req.body.nama || '').trim();
    if (!nama) {
      return res.status(400).json({
        success: false,
        message: 'Nama profil tidak boleh kosong.',
      });
    }

    await pool.execute('UPDATE users SET nama = ? WHERE id = ?', [nama, req.user.id]);
    const [rows] = await pool.execute(
      'SELECT id, nama, username, email, created_at, updated_at FROM users WHERE id = ? LIMIT 1',
      [req.user.id]
    );

    return res.json({
      success: true,
      data: rows[0],
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FCM: PUT /api/auth/fcm-token
 * Menyimpan atau memperbarui FCM device token HP pengguna yang sedang login ke MySQL.
 */
router.put('/fcm-token', authenticateToken, async (req, res, next) => {
  try {
    const fcmToken = req.body.fcm_token ? String(req.body.fcm_token).trim() : null;
    await pool.execute('UPDATE users SET fcm_token = ? WHERE id = ?', [
      fcmToken,
      req.user.id,
    ]);
    return res.json({
      success: true,
      data: { updated: true },
    });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
