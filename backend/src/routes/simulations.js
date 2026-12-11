const express = require('express');
const { pool } = require('../config/db');
const authenticateToken = require('../middleware/auth');

const router = express.Router();
router.use(authenticateToken);

function formatSimulationRow(row) {
  const jamDikurangi = Number(row.pengurangan_jam_per_hari);
  const kwhBulan = Number(row.estimasi_kwh_hemat_bulan);
  const biaya = Number(row.estimasi_biaya_hemat);
  const createdAt =
    row.created_at instanceof Date ? row.created_at.toISOString() : row.created_at;

  return {
    id: row.id,
    user_id: row.user_id,
    device_id: row.device_id,
    nama_perangkat: row.nama_perangkat,
    pengurangan_jam_per_hari: jamDikurangi,
    estimasi_kwh_hemat_bulan: kwhBulan,
    estimasi_biaya_hemat: biaya,
    // Alias agar kompatibel penuh dengan model SavingSimulation di Flutter
    jam_dikurangi: jamDikurangi,
    kwh_hemat_bulanan: kwhBulan,
    biaya_hemat: biaya,
    dibuat_pada: createdAt,
    created_at: createdAt,
    updated_at:
      row.updated_at instanceof Date ? row.updated_at.toISOString() : row.updated_at,
  };
}

/**
 * Memastikan referensi `device_id` valid pada tabel MySQL `devices` milik user terkait
 * agar constraint `fk_sim_device` selalu terpenuhi, baik ketika Modul 2 sudah sinkron
 * ke MySQL maupun ketika perangkat Modul 2 masih berada di SQLite lokal HP pengguna.
 */
async function resolveValidDeviceForUser(userId, body) {
  const requestedId = Number(body.device_id);
  const rawName = String(body.nama_perangkat || '').trim();

  if (Number.isInteger(requestedId) && requestedId > 0) {
    const [byId] = await pool.execute(
      'SELECT id, nama FROM devices WHERE id = ? AND user_id = ? LIMIT 1',
      [requestedId, userId]
    );
    if (byId.length > 0) {
      return {
        deviceId: byId[0].id,
        deviceName: rawName || byId[0].nama,
      };
    }
  }

  if (!rawName) {
    return null;
  }

  // Cek apakah perangkat dengan nama yang sama milik user ini sudah ada di MySQL
  const [byName] = await pool.execute(
    'SELECT id, nama FROM devices WHERE user_id = ? AND nama = ? LIMIT 1',
    [userId, rawName]
  );
  if (byName.length > 0) {
    return {
      deviceId: byName[0].id,
      deviceName: byName[0].nama,
    };
  }

  // Jika belum ada di MySQL (misal perangkat Modul 2 baru tersimpan di SQLite lokal),
  // daftarkan cermin perangkatnya milik user ini agar FK `fk_sim_device` terjaga utuh.
  const watt = Math.max(1, Number(body.watt) || 100);
  const jumlah = Math.max(1, Math.round(Number(body.jumlah) || 1));
  const jamDikurangi = Math.max(0.1, Number(body.pengurangan_jam_per_hari ?? body.jam_dikurangi) || 1);
  const jamPerHari = Math.min(24, Math.max(jamDikurangi, Number(body.jam_per_hari) || jamDikurangi));

  const [inserted] = await pool.execute(
    'INSERT INTO devices (user_id, nama, watt, jumlah, jam_per_hari) VALUES (?, ?, ?, ?, ?)',
    [userId, rawName, Number(watt.toFixed(2)), jumlah, Number(jamPerHari.toFixed(2))]
  );

  return {
    deviceId: inserted.insertId,
    deviceName: rawName,
  };
}

/**
 * FR-10: GET /api/simulations
 * Mengambil seluruh daftar hasil simulasi penghematan milik pengguna yang sedang login.
 */
router.get('/', async (req, res, next) => {
  try {
    const [rows] = await pool.execute(
      `SELECT id, user_id, device_id, nama_perangkat,
              pengurangan_jam_per_hari, estimasi_kwh_hemat_bulan, estimasi_biaya_hemat,
              created_at, updated_at
       FROM saving_simulations
       WHERE user_id = ?
       ORDER BY created_at DESC, id DESC`,
      [req.user.id]
    );

    return res.json({
      success: true,
      data: rows.map(formatSimulationRow),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-10: POST /api/simulations
 * Menyimpan skenario simulasi penghematan baru (semua hasil bersifat estimasi).
 */
router.post('/', async (req, res, next) => {
  try {
    const jamDikurangi = Number(
      req.body.pengurangan_jam_per_hari ?? req.body.jam_dikurangi
    );
    const kwhBulan = Number(
      req.body.estimasi_kwh_hemat_bulan ?? req.body.kwh_hemat_bulanan
    );
    const biayaHemat = Number(
      req.body.estimasi_biaya_hemat ?? req.body.biaya_hemat
    );

    if (!Number.isFinite(jamDikurangi) || jamDikurangi <= 0 || jamDikurangi > 24) {
      return res.status(400).json({
        success: false,
        message: 'Pengurangan jam pemakaian per hari wajib lebih dari 0 dan maksimal 24 jam.',
      });
    }

    if (!Number.isFinite(kwhBulan) || kwhBulan < 0) {
      return res.status(400).json({
        success: false,
        message: 'Estimasi penghematan kWh bulanan tidak valid.',
      });
    }

    if (!Number.isFinite(biayaHemat) || biayaHemat < 0) {
      return res.status(400).json({
        success: false,
        message: 'Estimasi penghematan biaya tidak valid.',
      });
    }

    const resolvedDevice = await resolveValidDeviceForUser(req.user.id, req.body);
    if (!resolvedDevice) {
      return res.status(400).json({
        success: false,
        message: 'Perangkat simulasi wajib dipilih.',
      });
    }

    const [result] = await pool.execute(
      `INSERT INTO saving_simulations
        (user_id, device_id, nama_perangkat, pengurangan_jam_per_hari,
         estimasi_kwh_hemat_bulan, estimasi_biaya_hemat)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [
        req.user.id,
        resolvedDevice.deviceId,
        resolvedDevice.deviceName,
        Number(jamDikurangi.toFixed(2)),
        Number(kwhBulan.toFixed(2)),
        Number(biayaHemat.toFixed(2)),
      ]
    );

    const [rows] = await pool.execute(
      `SELECT id, user_id, device_id, nama_perangkat,
              pengurangan_jam_per_hari, estimasi_kwh_hemat_bulan, estimasi_biaya_hemat,
              created_at, updated_at
       FROM saving_simulations
       WHERE id = ? AND user_id = ?
       LIMIT 1`,
      [result.insertId, req.user.id]
    );

    return res.status(201).json({
      success: true,
      data: formatSimulationRow(rows[0]),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-10: PUT /api/simulations/:id
 * Mengubah skenario simulasi penghematan yang sudah tersimpan.
 */
router.put('/:id', async (req, res, next) => {
  try {
    const simId = Number(req.params.id);
    if (!Number.isInteger(simId) || simId <= 0) {
      return res.status(400).json({ success: false, message: 'ID simulasi tidak valid.' });
    }

    const [existingRows] = await pool.execute(
      'SELECT * FROM saving_simulations WHERE id = ? AND user_id = ? LIMIT 1',
      [simId, req.user.id]
    );
    if (existingRows.length === 0) {
      return res.status(404).json({
        success: false,
        message: 'Data simulasi penghematan tidak ditemukan.',
      });
    }

    const existing = existingRows[0];
    const rawJam = req.body.pengurangan_jam_per_hari ?? req.body.jam_dikurangi;
    const jamDikurangi =
      rawJam !== undefined ? Number(rawJam) : Number(existing.pengurangan_jam_per_hari);

    const rawKwh = req.body.estimasi_kwh_hemat_bulan ?? req.body.kwh_hemat_bulanan;
    const kwhBulan =
      rawKwh !== undefined ? Number(rawKwh) : Number(existing.estimasi_kwh_hemat_bulan);

    const rawBiaya = req.body.estimasi_biaya_hemat ?? req.body.biaya_hemat;
    const biayaHemat =
      rawBiaya !== undefined ? Number(rawBiaya) : Number(existing.estimasi_biaya_hemat);

    if (!Number.isFinite(jamDikurangi) || jamDikurangi <= 0 || jamDikurangi > 24) {
      return res.status(400).json({
        success: false,
        message: 'Pengurangan jam pemakaian per hari wajib lebih dari 0 dan maksimal 24 jam.',
      });
    }
    if (!Number.isFinite(kwhBulan) || kwhBulan < 0 || !Number.isFinite(biayaHemat) || biayaHemat < 0) {
      return res.status(400).json({
        success: false,
        message: 'Nilai estimasi penghematan kWh atau biaya tidak valid.',
      });
    }

    let deviceId = existing.device_id;
    let deviceName = existing.nama_perangkat;
    if (req.body.device_id !== undefined || req.body.nama_perangkat !== undefined) {
      const resolved = await resolveValidDeviceForUser(req.user.id, {
        ...req.body,
        device_id: req.body.device_id ?? existing.device_id,
        nama_perangkat: req.body.nama_perangkat ?? existing.nama_perangkat,
      });
      if (resolved) {
        deviceId = resolved.deviceId;
        deviceName = resolved.deviceName;
      }
    }

    await pool.execute(
      `UPDATE saving_simulations
       SET device_id = ?, nama_perangkat = ?, pengurangan_jam_per_hari = ?,
           estimasi_kwh_hemat_bulan = ?, estimasi_biaya_hemat = ?
       WHERE id = ? AND user_id = ?`,
      [
        deviceId,
        deviceName,
        Number(jamDikurangi.toFixed(2)),
        Number(kwhBulan.toFixed(2)),
        Number(biayaHemat.toFixed(2)),
        simId,
        req.user.id,
      ]
    );

    const [rows] = await pool.execute(
      `SELECT id, user_id, device_id, nama_perangkat,
              pengurangan_jam_per_hari, estimasi_kwh_hemat_bulan, estimasi_biaya_hemat,
              created_at, updated_at
       FROM saving_simulations
       WHERE id = ? AND user_id = ?
       LIMIT 1`,
      [simId, req.user.id]
    );

    return res.json({
      success: true,
      data: formatSimulationRow(rows[0]),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-10: DELETE /api/simulations/:id
 * Menghapus skenario simulasi penghematan milik pengguna yang sedang login.
 */
router.delete('/:id', async (req, res, next) => {
  try {
    const simId = Number(req.params.id);
    if (!Number.isInteger(simId) || simId <= 0) {
      return res.status(400).json({ success: false, message: 'ID simulasi tidak valid.' });
    }

    const [existingRows] = await pool.execute(
      'SELECT id FROM saving_simulations WHERE id = ? AND user_id = ? LIMIT 1',
      [simId, req.user.id]
    );
    if (existingRows.length === 0) {
      return res.status(404).json({
        success: false,
        message: 'Data simulasi penghematan tidak ditemukan.',
      });
    }

    await pool.execute('DELETE FROM saving_simulations WHERE id = ? AND user_id = ?', [
      simId,
      req.user.id,
    ]);

    return res.json({
      success: true,
      data: { deleted: true, id: simId },
    });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
