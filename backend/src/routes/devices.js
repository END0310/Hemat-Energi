const express = require('express');
const { pool } = require('../config/db');
const authenticateToken = require('../middleware/auth');

const router = express.Router();

/**
 * Mengonversi baris tabel MySQL `devices` menjadi objek JSON bersih sesuai PRD Lampiran B & C.
 */
function formatDeviceRow(row) {
  const watt = Number(row.watt);
  const jumlah = Number(row.jumlah);
  const jamPerHari = Number(row.jam_per_hari);
  const estimasiKwhHarian = Number(((watt * jumlah * jamPerHari) / 1000).toFixed(4));

  return {
    id: row.id,
    user_id: row.user_id,
    nama: row.nama,
    watt,
    jumlah,
    jam_per_hari: jamPerHari,
    estimasi_kwh_harian: estimasiKwhHarian,
    estimasi_kwh_bulanan: Number((estimasiKwhHarian * 30).toFixed(4)),
    created_at: row.created_at instanceof Date ? row.created_at.toISOString() : row.created_at,
    updated_at: row.updated_at instanceof Date ? row.updated_at.toISOString() : row.updated_at,
  };
}

/**
 * Validasi payload perangkat (mendukung nama field MySQL `nama, watt, jumlah, jam_per_hari`
 * maupun alias Flutter `name, power_watt, quantity, daily_hours`).
 */
function parseAndValidateDeviceBody(body = {}) {
  const rawNama = body.nama ?? body.name ?? '';
  const nama = String(rawNama).trim();
  const watt = Number(body.watt ?? body.power_watt);
  const jumlahRaw = Number(body.jumlah ?? body.quantity ?? 1);
  const jumlah = Number.isInteger(jumlahRaw) ? jumlahRaw : Math.trunc(jumlahRaw);
  const jamPerHari = Number(body.jam_per_hari ?? body.daily_hours);

  if (!nama || nama.length < 2) {
    return { error: 'Nama perangkat wajib diisi minimal 2 karakter.' };
  }
  if (nama.length > 100) {
    return { error: 'Nama perangkat maksimal 100 karakter.' };
  }
  if (!Number.isFinite(watt) || watt <= 0) {
    return { error: 'Daya perangkat (Watt) wajib berupa angka lebih dari 0.' };
  }
  if (!Number.isFinite(jumlahRaw) || !Number.isInteger(jumlahRaw) || jumlah < 1) {
    return { error: 'Jumlah unit perangkat wajib berupa bilangan bulat minimal 1.' };
  }
  if (!Number.isFinite(jamPerHari) || jamPerHari <= 0 || jamPerHari > 24) {
    return { error: 'Durasi pemakaian harian wajib di antara 0.1 hingga 24 jam.' };
  }

  return {
    value: {
      nama,
      watt: Number(watt.toFixed(2)),
      jumlah,
      jamPerHari: Number(jamPerHari.toFixed(2)),
    },
  };
}

// Seluruh endpoint /api/devices wajib membawa JWT Bearer Token
router.use(authenticateToken);

/**
 * FR-05: GET /api/devices
 * Mengambil seluruh daftar perangkat elektronik milik pengguna yang sedang login.
 */
router.get('/', async (req, res, next) => {
  try {
    const [rows] = await pool.execute(
      `SELECT id, user_id, nama, watt, jumlah, jam_per_hari, created_at, updated_at
       FROM devices
       WHERE user_id = ?
       ORDER BY id DESC`,
      [req.user.id]
    );

    return res.json({
      success: true,
      data: rows.map(formatDeviceRow),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-05: POST /api/devices
 * Menambahkan perangkat elektronik baru milik pengguna yang sedang login.
 */
router.post('/', async (req, res, next) => {
  try {
    const parsed = parseAndValidateDeviceBody(req.body);
    if (parsed.error) {
      return res.status(400).json({
        success: false,
        message: parsed.error,
      });
    }

    const { nama, watt, jumlah, jamPerHari } = parsed.value;
    const [result] = await pool.execute(
      `INSERT INTO devices (user_id, nama, watt, jumlah, jam_per_hari)
       VALUES (?, ?, ?, ?, ?)`,
      [req.user.id, nama, watt, jumlah, jamPerHari]
    );

    const [rows] = await pool.execute(
      `SELECT id, user_id, nama, watt, jumlah, jam_per_hari, created_at, updated_at
       FROM devices
       WHERE id = ? AND user_id = ?
       LIMIT 1`,
      [result.insertId, req.user.id]
    );

    return res.status(201).json({
      success: true,
      data: formatDeviceRow(rows[0]),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-05: PUT /api/devices/:id
 * Memperbarui spesifikasi perangkat elektronik milik pengguna yang sedang login.
 */
router.put('/:id', async (req, res, next) => {
  try {
    const deviceId = Number(req.params.id);
    if (!Number.isInteger(deviceId) || deviceId <= 0) {
      return res.status(400).json({
        success: false,
        message: 'ID perangkat tidak valid.',
      });
    }

    const parsed = parseAndValidateDeviceBody(req.body);
    if (parsed.error) {
      return res.status(400).json({
        success: false,
        message: parsed.error,
      });
    }

    const { nama, watt, jumlah, jamPerHari } = parsed.value;
    const [result] = await pool.execute(
      `UPDATE devices
       SET nama = ?, watt = ?, jumlah = ?, jam_per_hari = ?
       WHERE id = ? AND user_id = ?`,
      [nama, watt, jumlah, jamPerHari, deviceId, req.user.id]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({
        success: false,
        message: 'Perangkat tidak ditemukan.',
      });
    }

    const [rows] = await pool.execute(
      `SELECT id, user_id, nama, watt, jumlah, jam_per_hari, created_at, updated_at
       FROM devices
       WHERE id = ? AND user_id = ?
       LIMIT 1`,
      [deviceId, req.user.id]
    );

    return res.json({
      success: true,
      data: formatDeviceRow(rows[0]),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-05: DELETE /api/devices/:id
 * Menghapus perangkat elektronik milik pengguna yang sedang login.
 */
router.delete('/:id', async (req, res, next) => {
  try {
    const deviceId = Number(req.params.id);
    if (!Number.isInteger(deviceId) || deviceId <= 0) {
      return res.status(400).json({
        success: false,
        message: 'ID perangkat tidak valid.',
      });
    }

    const [result] = await pool.execute(
      'DELETE FROM devices WHERE id = ? AND user_id = ?',
      [deviceId, req.user.id]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({
        success: false,
        message: 'Perangkat tidak ditemukan.',
      });
    }

    return res.json({
      success: true,
      data: { deleted: true, id: deviceId },
    });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
