const express = require('express');
const { pool } = require('../config/db');
const authenticateToken = require('../middleware/auth');
const { sendPushToUser } = require('../services/fcmService');

const router = express.Router();
router.use(authenticateToken);

// Pencegahan duplikasi otomatis di memori server (maksimal 1 push otomatis per hari per target+status)
const sentFcmCache = new Map();

function toMysqlDate(dateInput) {
  if (!dateInput) return null;
  // Jika sudah berformat YYYY-MM-DD, pakai langsung agar tidak bergeser zona waktu UTC
  const str = String(dateInput).trim();
  const isoDateMatch = str.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (isoDateMatch) {
    return `${isoDateMatch[1]}-${isoDateMatch[2]}-${isoDateMatch[3]}`;
  }
  const parsed = new Date(str);
  if (Number.isNaN(parsed.getTime())) return null;
  const pad = (n) => String(n).padStart(2, '0');
  return `${parsed.getFullYear()}-${pad(parsed.getMonth() + 1)}-${pad(parsed.getDate())}`;
}

function parseDateOnlyLocal(dateVal) {
  if (dateVal instanceof Date) {
    return new Date(dateVal.getFullYear(), dateVal.getMonth(), dateVal.getDate());
  }
  const str = String(dateVal).trim();
  const m = str.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (m) {
    return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
  }
  const d = new Date(str);
  return new Date(d.getFullYear(), d.getMonth(), d.getDate());
}

function formatDateOnly(dateVal) {
  const d = parseDateOnlyLocal(dateVal);
  const pad = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

function formatTargetRow(row) {
  const baseline = Number(row.konsumsi_baseline_kwh);
  const persen = Number(row.target_persen);
  const targetKwh = Number(row.target_konsumsi_kwh);
  const mulai = formatDateOnly(row.periode_mulai);
  const selesai = formatDateOnly(row.periode_selesai);

  return {
    id: row.id,
    user_id: row.user_id,
    periode_mulai: mulai,
    periode_selesai: selesai,
    konsumsi_baseline_kwh: baseline,
    target_persen: persen,
    target_konsumsi_kwh: targetKwh,
    // Alias agar kompatibel penuh dengan model SavingTarget di Flutter
    konsumsi_sebelumnya: baseline,
    persen_hemat: persen,
    target_konsumsi: targetKwh,
    created_at: row.created_at instanceof Date ? row.created_at.toISOString() : row.created_at,
    updated_at: row.updated_at instanceof Date ? row.updated_at.toISOString() : row.updated_at,
  };
}

/**
 * Menghitung konsumsi aktual pengguna dalam rentang tanggal target [periodeMulai .. periodeSelesai]
 * berdasarkan catatan meter & pembelian token di MySQL (sesuai rumus PRD Bagian 2.8).
 */
async function calculateActualConsumptionInPeriod(userId, startDate, endDate) {
  const [readings] = await pool.execute(
    'SELECT tanggal, saldo_kwh FROM meter_readings WHERE user_id = ? ORDER BY tanggal ASC',
    [userId]
  );
  if (readings.length < 2) return null;

  const [tokens] = await pool.execute(
    'SELECT tanggal, kwh_token FROM token_purchases WHERE user_id = ? ORDER BY tanggal ASC',
    [userId]
  );

  const periodStartMs = new Date(
    startDate.getFullYear(),
    startDate.getMonth(),
    startDate.getDate(),
    0,
    0,
    0
  ).getTime();
  const periodEndMs = new Date(
    endDate.getFullYear(),
    endDate.getMonth(),
    endDate.getDate(),
    23,
    59,
    59,
    999
  ).getTime();

  let totalInPeriod = 0;
  let hasValidPeriod = false;

  for (let i = 0; i < readings.length - 1; i++) {
    const prevTime = new Date(readings[i].tanggal).getTime();
    const currTime = new Date(readings[i + 1].tanggal).getTime();
    const prevSaldo = Number(readings[i].saldo_kwh);
    const currSaldo = Number(readings[i + 1].saldo_kwh);

    const addedKwh = tokens
      .filter((t) => {
        const tt = new Date(t.tanggal).getTime();
        return tt > prevTime && tt <= currTime;
      })
      .reduce((sum, t) => sum + Number(t.kwh_token), 0);

    const used = prevSaldo + addedKwh - currSaldo;
    if (used < 0) continue; // Abaikan periode negatif sesuai aturan penjaga data PRD 2.8
    hasValidPeriod = true;

    if (currTime < periodStartMs || prevTime > periodEndMs) continue;

    const totalMs = currTime - prevTime;
    if (totalMs <= 0) {
      totalInPeriod += used;
    } else {
      const overlapStart = Math.max(prevTime, periodStartMs);
      const overlapEnd = Math.min(currTime, periodEndMs);
      const overlapMs = overlapEnd - overlapStart;
      if (overlapMs > 0) {
        totalInPeriod += used * (overlapMs / totalMs);
      }
    }
  }

  return hasValidPeriod ? totalInPeriod : null;
}

/**
 * NTF-03 (via FCM): Mengevaluasi status target penghematan pengguna
 * ('berisiko', 'hampir_tercapai', atau 'tercapai') sesuai PRD Bagian 2.8 & NFR-06,
 * lalu mengirimkan Push Notification FCM ke topik `user_<userId>`.
 */
async function evaluateSavingTargetFcm({ userId, targetRow, overrideActualKwh = null, force = false }) {
  try {
    const mulai = parseDateOnlyLocal(targetRow.periode_mulai);
    const selesai = parseDateOnlyLocal(targetRow.periode_selesai);
    const now = new Date();
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());

    const msPerDay = 1000 * 60 * 60 * 24;
    const jumlahHari = Math.round((selesai.getTime() - mulai.getTime()) / msPerDay) + 1;
    if (jumlahHari <= 0) {
      return { status: 'belum_mulai', sent: false };
    }

    const rawBerjalan = Math.round((today.getTime() - mulai.getTime()) / msPerDay) + 1;
    const hariBerjalan = Math.max(0, Math.min(jumlahHari, rawBerjalan));
    const sisaHari = jumlahHari - hariBerjalan;

    if (hariBerjalan <= 0) {
      return { status: 'belum_mulai', sent: false };
    }

    let konsumsiAktual = null;
    if (overrideActualKwh !== null && Number.isFinite(Number(overrideActualKwh))) {
      konsumsiAktual = Math.max(0, Number(overrideActualKwh));
    } else {
      konsumsiAktual = await calculateActualConsumptionInPeriod(userId, mulai, selesai);
    }

    // Jika belum ada minimal 2 catatan meter (belum ada konsumsi aktual yang valid), tunda notifikasi
    if (konsumsiAktual === null) {
      return { status: 'belum_cukup_data', sent: false };
    }

    const targetKonsumsi = Number(targetRow.target_konsumsi_kwh);
    const proyeksi = (konsumsiAktual / hariBerjalan) * jumlahHari;

    let status = 'aman';
    let title = null;
    let body = null;

    if (sisaHari <= 0) {
      if (konsumsiAktual <= targetKonsumsi) {
        status = 'tercapai';
        title = 'Target Penghematan Tercapai!';
        body = `Selamat! Konsumsi periode ini (${konsumsiAktual.toFixed(1)} kWh) berada di bawah target ${targetKonsumsi.toFixed(1)} kWh.`;
      } else {
        status = 'tidak_tercapai';
      }
    } else if (proyeksi > targetKonsumsi) {
      status = 'berisiko';
      title = 'Target Hemat Berisiko Tidak Tercapai';
      body = `Proyeksi akhir periode (${proyeksi.toFixed(1)} kWh) melebihi target ${targetKonsumsi.toFixed(1)} kWh. Kurangi pemakaian perangkat berdaya besar.`;
    } else if (sisaHari <= 3) {
      status = 'hampir_tercapai';
      title = 'Target Hemat Hampir Tercapai';
      body = `Sisa ${sisaHari} hari lagi dengan proyeksi ${proyeksi.toFixed(1)} kWh (target ${targetKonsumsi.toFixed(1)} kWh). Pertahankan pemakaianmu!`;
    }

    if (!title || !body) {
      return {
        status,
        konsumsi_aktual_kwh: Number(konsumsiAktual.toFixed(2)),
        proyeksi_kwh: Number(proyeksi.toFixed(2)),
        sisa_hari: sisaHari,
        sent: false,
      };
    }

    const pad = (n) => String(n).padStart(2, '0');
    const todayKey = `${today.getFullYear()}-${pad(today.getMonth() + 1)}-${pad(today.getDate())}`;
    const dedupKey = `${userId}_${targetRow.id}_${status}`;

    if (!force && sentFcmCache.get(dedupKey) === todayKey) {
      return {
        status,
        konsumsi_aktual_kwh: Number(konsumsiAktual.toFixed(2)),
        proyeksi_kwh: Number(proyeksi.toFixed(2)),
        sisa_hari: sisaHari,
        sent: false,
        reason: 'Sudah dikirim hari ini',
      };
    }

    const pushResult = await sendPushToUser({
      userId,
      title,
      body,
      data: {
        type: 'saving_target',
        targetId: String(targetRow.id),
        status,
        konsumsiAktualKwh: konsumsiAktual.toFixed(2),
        proyeksiKwh: proyeksi.toFixed(2),
        targetKonsumsiKwh: targetKonsumsi.toFixed(2),
        sisaHari: String(sisaHari),
        channel_id: 'hemat_energi_module_3',
      },
    });

    if (pushResult.sent) {
      sentFcmCache.set(dedupKey, todayKey);
    }

    return {
      status,
      konsumsi_aktual_kwh: Number(konsumsiAktual.toFixed(2)),
      proyeksi_kwh: Number(proyeksi.toFixed(2)),
      sisa_hari: sisaHari,
      ...pushResult,
    };
  } catch (err) {
    console.warn(`[NTF-03 FCM] Gagal evaluasi target penghematan: ${err.message}`);
    return { status: 'error', sent: false, reason: err.message };
  }
}

/**
 * FR-09: GET /api/targets
 * Mengambil seluruh daftar target penghematan milik pengguna yang sedang login.
 */
router.get('/', async (req, res, next) => {
  try {
    const [rows] = await pool.execute(
      `SELECT id, user_id, periode_mulai, periode_selesai,
              konsumsi_baseline_kwh, target_persen, target_konsumsi_kwh,
              created_at, updated_at
       FROM saving_targets
       WHERE user_id = ?
       ORDER BY periode_mulai DESC, id DESC`,
      [req.user.id]
    );

    return res.json({
      success: true,
      data: rows.map(formatTargetRow),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-09: POST /api/targets
 * Membuat target penghematan baru untuk pengguna yang sedang login.
 */
router.post('/', async (req, res, next) => {
  try {
    const periodeMulai = toMysqlDate(req.body.periode_mulai);
    const periodeSelesai = toMysqlDate(req.body.periode_selesai);
    const baseline = Number(
      req.body.konsumsi_baseline_kwh ?? req.body.konsumsi_sebelumnya
    );
    const persen = Number(req.body.target_persen ?? req.body.persen_hemat);

    if (!periodeMulai || !periodeSelesai) {
      return res.status(400).json({
        success: false,
        message: 'Tanggal periode mulai dan periode selesai wajib diisi dengan format yang benar.',
      });
    }

    if (periodeSelesai < periodeMulai) {
      return res.status(400).json({
        success: false,
        message: 'Tanggal periode selesai tidak boleh lebih awal dari periode mulai.',
      });
    }

    if (!Number.isFinite(baseline) || baseline <= 0) {
      return res.status(400).json({
        success: false,
        message: 'Konsumsi baseline (periode sebelumnya) wajib berupa angka lebih dari 0 kWh.',
      });
    }

    if (!Number.isFinite(persen) || persen <= 0 || persen >= 100) {
      return res.status(400).json({
        success: false,
        message: 'Persentase target penghematan wajib berada di antara 1% sampai 99%.',
      });
    }

    // Rumus PRD 2.8: Target konsumsi = Konsumsi sebelumnya × (1 − % target hemat)
    const rawTarget =
      req.body.target_konsumsi_kwh ?? req.body.target_konsumsi;
    const targetKwh =
      rawTarget !== undefined && Number.isFinite(Number(rawTarget)) && Number(rawTarget) > 0
        ? Number(rawTarget)
        : baseline * (1 - persen / 100);

    const [result] = await pool.execute(
      `INSERT INTO saving_targets
        (user_id, periode_mulai, periode_selesai, konsumsi_baseline_kwh, target_persen, target_konsumsi_kwh)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [
        req.user.id,
        periodeMulai,
        periodeSelesai,
        Number(baseline.toFixed(2)),
        Number(persen.toFixed(2)),
        Number(targetKwh.toFixed(2)),
      ]
    );

    const [rows] = await pool.execute(
      `SELECT id, user_id, periode_mulai, periode_selesai,
              konsumsi_baseline_kwh, target_persen, target_konsumsi_kwh,
              created_at, updated_at
       FROM saving_targets
       WHERE id = ? AND user_id = ?
       LIMIT 1`,
      [result.insertId, req.user.id]
    );

    // Evaluasi pengiriman Push Notification FCM (NTF-03) secara non-blocking
    evaluateSavingTargetFcm({ userId: req.user.id, targetRow: rows[0] });

    return res.status(201).json({
      success: true,
      data: formatTargetRow(rows[0]),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-09: PUT /api/targets/:id
 * Mengubah target penghematan milik pengguna yang sedang login.
 */
router.put('/:id', async (req, res, next) => {
  try {
    const targetId = Number(req.params.id);
    if (!Number.isInteger(targetId) || targetId <= 0) {
      return res.status(400).json({ success: false, message: 'ID target tidak valid.' });
    }

    const [existingRows] = await pool.execute(
      'SELECT * FROM saving_targets WHERE id = ? AND user_id = ? LIMIT 1',
      [targetId, req.user.id]
    );
    if (existingRows.length === 0) {
      return res.status(404).json({
        success: false,
        message: 'Target penghematan tidak ditemukan.',
      });
    }

    const existing = existingRows[0];
    const periodeMulai =
      req.body.periode_mulai !== undefined
        ? toMysqlDate(req.body.periode_mulai)
        : formatDateOnly(existing.periode_mulai);
    const periodeSelesai =
      req.body.periode_selesai !== undefined
        ? toMysqlDate(req.body.periode_selesai)
        : formatDateOnly(existing.periode_selesai);

    const rawBaseline =
      req.body.konsumsi_baseline_kwh ?? req.body.konsumsi_sebelumnya;
    const baseline =
      rawBaseline !== undefined ? Number(rawBaseline) : Number(existing.konsumsi_baseline_kwh);

    const rawPersen = req.body.target_persen ?? req.body.persen_hemat;
    const persen =
      rawPersen !== undefined ? Number(rawPersen) : Number(existing.target_persen);

    if (!periodeMulai || !periodeSelesai || periodeSelesai < periodeMulai) {
      return res.status(400).json({
        success: false,
        message: 'Rentang tanggal periode target tidak valid.',
      });
    }

    if (!Number.isFinite(baseline) || baseline <= 0) {
      return res.status(400).json({
        success: false,
        message: 'Konsumsi baseline wajib berupa angka lebih dari 0 kWh.',
      });
    }

    if (!Number.isFinite(persen) || persen <= 0 || persen >= 100) {
      return res.status(400).json({
        success: false,
        message: 'Persentase target penghematan wajib berada di antara 1% sampai 99%.',
      });
    }

    const targetKwh = baseline * (1 - persen / 100);

    await pool.execute(
      `UPDATE saving_targets
       SET periode_mulai = ?, periode_selesai = ?, konsumsi_baseline_kwh = ?,
           target_persen = ?, target_konsumsi_kwh = ?
       WHERE id = ? AND user_id = ?`,
      [
        periodeMulai,
        periodeSelesai,
        Number(baseline.toFixed(2)),
        Number(persen.toFixed(2)),
        Number(targetKwh.toFixed(2)),
        targetId,
        req.user.id,
      ]
    );

    const [rows] = await pool.execute(
      `SELECT id, user_id, periode_mulai, periode_selesai,
              konsumsi_baseline_kwh, target_persen, target_konsumsi_kwh,
              created_at, updated_at
       FROM saving_targets
       WHERE id = ? AND user_id = ?
       LIMIT 1`,
      [targetId, req.user.id]
    );

    // Evaluasi pengiriman Push Notification FCM (NTF-03) secara non-blocking
    evaluateSavingTargetFcm({ userId: req.user.id, targetRow: rows[0] });

    return res.json({
      success: true,
      data: formatTargetRow(rows[0]),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * FR-09: DELETE /api/targets/:id
 * Menghapus target penghematan milik pengguna yang sedang login.
 */
router.delete('/:id', async (req, res, next) => {
  try {
    const targetId = Number(req.params.id);
    if (!Number.isInteger(targetId) || targetId <= 0) {
      return res.status(400).json({ success: false, message: 'ID target tidak valid.' });
    }

    const [existingRows] = await pool.execute(
      'SELECT id FROM saving_targets WHERE id = ? AND user_id = ? LIMIT 1',
      [targetId, req.user.id]
    );
    if (existingRows.length === 0) {
      return res.status(404).json({
        success: false,
        message: 'Target penghematan tidak ditemukan.',
      });
    }

    await pool.execute('DELETE FROM saving_targets WHERE id = ? AND user_id = ?', [
      targetId,
      req.user.id,
    ]);

    return res.json({
      success: true,
      data: { deleted: true, id: targetId },
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * NTF-03 (FCM): POST /api/targets/:id/notify
 * Mengevaluasi status target penghematan terhadap konsumsi aktual dan memicu
 * pengiriman Push Notification FCM dari server Express apabila berstatus
 * 'berisiko', 'hampir_tercapai', atau 'tercapai'.
 */
router.post('/:id/notify', async (req, res, next) => {
  try {
    const targetId = Number(req.params.id);
    if (!Number.isInteger(targetId) || targetId <= 0) {
      return res.status(400).json({ success: false, message: 'ID target tidak valid.' });
    }

    const [rows] = await pool.execute(
      'SELECT * FROM saving_targets WHERE id = ? AND user_id = ? LIMIT 1',
      [targetId, req.user.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({
        success: false,
        message: 'Target penghematan tidak ditemukan.',
      });
    }

    const overrideActual =
      req.body && req.body.konsumsi_aktual_kwh !== undefined
        ? Number(req.body.konsumsi_aktual_kwh)
        : null;
    const force = Boolean(req.body && req.body.force === true);

    const result = await evaluateSavingTargetFcm({
      userId: req.user.id,
      targetRow: rows[0],
      overrideActualKwh: overrideActual,
      force,
    });

    return res.json({
      success: true,
      data: result,
    });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
