const express = require('express');
const jwt = require('jsonwebtoken');
const {
  getFcmStatus,
  registerFcmToken,
  sendPushToToken,
  sendPushToTopic,
  sendPushToUser,
} = require('../services/fcmService');

const router = express.Router();

/**
 * Membaca user_id dari header Authorization JWT secara opsional bila disertakan.
 */
function resolveOptionalUserId(req) {
  const authHeader = req.headers['authorization'];
  if (authHeader && authHeader.startsWith('Bearer ') && process.env.JWT_SECRET) {
    try {
      const decoded = jwt.verify(authHeader.split(' ')[1], process.env.JWT_SECRET);
      if (decoded && decoded.id) return Number(decoded.id);
    } catch (_err) {
      // Abaikan jika token tidak tersedia / tidak valid pada mode lokal
    }
  }
  const bodyUid = Number(req.body?.user_id);
  return Number.isInteger(bodyUid) && bodyUid > 0 ? bodyUid : null;
}

/**
 * GET /api/notifications/fcm-status
 * Mengecek kesiapan Firebase Admin SDK pada server Express.
 */
router.get('/fcm-status', (_req, res) => {
  const status = getFcmStatus();
  return res.json({
    success: true,
    data: status,
  });
});

/**
 * POST /api/notifications/register-token
 * Mendaftarkan FCM Registration Token perangkat Android ke database server.
 */
router.post('/register-token', async (req, res) => {
  const fcmToken = (req.body.fcm_token || '').trim();
  const platform = (req.body.platform || 'android').trim();
  const userId = resolveOptionalUserId(req);

  if (!fcmToken) {
    return res.status(400).json({
      success: false,
      message: 'fcm_token wajib disertakan.',
    });
  }

  try {
    await registerFcmToken({ userId, fcmToken, platform });
    return res.json({
      success: true,
      data: {
        registered: true,
        user_id: userId,
        platform,
      },
    });
  } catch (err) {
    return res.status(503).json({
      success: false,
      message: `Gagal menyimpan token FCM ke MySQL: ${err.message}`,
    });
  }
});

/**
 * POST /api/notifications/send-push
 * Mengirimkan Push Notification nyata melalui Firebase Cloud Messaging (FCM)
 * berdasarkan fcm_token perangkat, user_id, atau topik global.
 */
router.post('/send-push', async (req, res) => {
  const title = (req.body.title || '').trim();
  const body = (req.body.body || '').trim();
  const type = (req.body.type || 'fcm_push').trim();
  const fcmToken = (req.body.fcm_token || '').trim();
  const topic = (req.body.topic || '').trim();
  const userId = resolveOptionalUserId(req);
  const extraData = typeof req.body.data === 'object' && req.body.data !== null ? req.body.data : {};

  if (!title || !body) {
    return res.status(400).json({
      success: false,
      message: 'Judul (title) dan isi pesan (body) notifikasi wajib diisi.',
    });
  }

  const payloadData = {
    type,
    ...extraData,
  };

  let result;
  if (fcmToken) {
    result = await sendPushToToken({ fcmToken, title, body, data: payloadData });
  } else if (userId) {
    result = await sendPushToUser({ userId, title, body, data: payloadData });
  } else {
    result = await sendPushToTopic({
      topic: topic || 'hemat_energi_alerts',
      title,
      body,
      data: payloadData,
    });
  }

  return res.json({
    success: true,
    data: {
      delivered_via_fcm: result.delivered === true,
      message_id: result.messageId || null,
      target: result.target || null,
      reason: result.reason || null,
    },
  });
});

/**
 * NTF-02: POST /api/notifications/evaluate-spike
 * Mengevaluasi kenaikan konsumsi harian terhadap rata-rata baseline (ambang PRD >= 30%)
 * dan mengirim push FCM otomatis jika melampaui batas.
 */
router.post('/evaluate-spike', async (req, res) => {
  const todayKwh = Number(req.body.today_kwh);
  const baselineKwh = Number(req.body.baseline_kwh);
  const thresholdPercent = Number(req.body.threshold_percent ?? 30);
  const fcmToken = (req.body.fcm_token || '').trim();
  const userId = resolveOptionalUserId(req);

  if (!Number.isFinite(todayKwh) || !Number.isFinite(baselineKwh) || baselineKwh <= 0 || todayKwh <= 0) {
    return res.status(400).json({
      success: false,
      message: 'today_kwh dan baseline_kwh wajib berupa angka positif.',
    });
  }

  const percentIncrease = ((todayKwh - baselineKwh) / baselineKwh) * 100;
  if (percentIncrease < thresholdPercent) {
    return res.json({
      success: true,
      data: {
        triggered: false,
        percent_increase: Number(percentIncrease.toFixed(2)),
        delivered_via_fcm: false,
      },
    });
  }

  const title = 'Konsumsi Meningkat';
  const body =
    `Konsumsi hari ini ${Math.round(percentIncrease)}% lebih tinggi dari rata-rata harianmu. ` +
    'Periksa peralatan listrik berdaya besar.';
  const data = {
    type: 'consumption_increase',
    today_kwh: todayKwh.toFixed(2),
    baseline_kwh: baselineKwh.toFixed(2),
    percent_increase: Math.round(percentIncrease).toString(),
  };

  let result;
  if (fcmToken) {
    result = await sendPushToToken({ fcmToken, title, body, data });
  } else if (userId) {
    result = await sendPushToUser({ userId, title, body, data });
  } else {
    result = await sendPushToTopic({ topic: 'hemat_energi_alerts', title, body, data });
  }

  return res.json({
    success: true,
    data: {
      triggered: true,
      percent_increase: Number(percentIncrease.toFixed(2)),
      delivered_via_fcm: result.delivered === true,
      message_id: result.messageId || null,
      reason: result.reason || null,
    },
  });
});

module.exports = router;
