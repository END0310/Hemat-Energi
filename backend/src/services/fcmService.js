const fs = require('fs');
const path = require('path');
const { pool } = require('../config/db');

let firebaseAdmin = null;
let isFcmReady = false;
let activeKeyPath = null;

function resolveServiceAccountPath() {
  const backendRoot = path.resolve(__dirname, '..', '..');
  const relPath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH || './serviceAccountKey.json';
  const configuredPath = path.resolve(backendRoot, relPath);
  if (fs.existsSync(configuredPath)) {
    return configuredPath;
  }

  // Fallback otomatis bila file hasil unduhan Firebase Console belum diganti namanya
  try {
    const candidate = fs
      .readdirSync(backendRoot)
      .find((f) => f.includes('firebase-adminsdk') && f.endsWith('.json'));
    if (candidate) {
      return path.join(backendRoot, candidate);
    }
  } catch (_) {}

  return null;
}

/**
 * Inisialisasi Firebase Admin SDK khusus untuk pengiriman Push Notification FCM
 * (100% sesuai aturan proyek: Firebase HANYA dipakai untuk kurir notifikasi FCM,
 * sedangkan seluruh data aplikasi disimpan di database MySQL).
 */
function initFcmIfConfigured() {
  if (isFcmReady) return true;

  try {
    firebaseAdmin = require('firebase-admin');
    const keyPath = resolveServiceAccountPath();

    if (!keyPath) {
      return false;
    }

    if (firebaseAdmin.apps.length === 0) {
      const serviceAccount = JSON.parse(fs.readFileSync(keyPath, 'utf8'));
      firebaseAdmin.initializeApp({
        credential: firebaseAdmin.credential.cert(serviceAccount),
      });
    }

    activeKeyPath = keyPath;
    isFcmReady = true;
    console.log('[FCM] Firebase Cloud Messaging siap mengirim push notification.');
    return true;
  } catch (err) {
    console.warn(`[FCM] Belum aktif (${err.message}). Server tetap berjalan normal.`);
    return false;
  }
}

function stringifyDataPayload(data = {}) {
  const stringData = {};
  for (const [k, v] of Object.entries(data)) {
    if (v !== undefined && v !== null) {
      stringData[k] = String(v);
    }
  }
  return stringData;
}

function getFcmStatus() {
  const ready = initFcmIfConfigured();
  return {
    ready,
    configured_key_found: Boolean(activeKeyPath || resolveServiceAccountPath()),
  };
}

async function registerFcmToken({ userId, fcmToken }) {
  if (!userId || !fcmToken) return { updated: false };
  await pool.execute('UPDATE users SET fcm_token = ? WHERE id = ?', [
    String(fcmToken).trim(),
    userId,
  ]);
  return { updated: true };
}

async function sendPushToToken({ fcmToken, title, body, data = {} }) {
  try {
    if (!initFcmIfConfigured() || !firebaseAdmin) {
      return {
        sent: false,
        delivered: false,
        reason: 'FCM service account belum dikonfigurasi',
      };
    }

    const stringData = stringifyDataPayload(data);
    const messageId = await firebaseAdmin.messaging().send({
      token: fcmToken,
      notification: { title, body },
      data: stringData,
      android: {
        priority: 'high',
        notification: {
          sound: 'default',
          ...(stringData.channel_id ? { channelId: stringData.channel_id } : {}),
        },
      },
    });

    return { sent: true, delivered: true, messageId, target: 'token' };
  } catch (err) {
    console.warn(`[FCM] Gagal mengirim push ke token: ${err.message}`);
    return { sent: false, delivered: false, reason: err.message };
  }
}

async function sendPushToTopic({ topic, title, body, data = {} }) {
  try {
    if (!initFcmIfConfigured() || !firebaseAdmin) {
      return {
        sent: false,
        delivered: false,
        reason: 'FCM service account belum dikonfigurasi',
      };
    }

    const stringData = stringifyDataPayload(data);
    const messageId = await firebaseAdmin.messaging().send({
      topic,
      notification: { title, body },
      data: stringData,
      android: {
        priority: 'high',
        notification: {
          sound: 'default',
          ...(stringData.channel_id ? { channelId: stringData.channel_id } : {}),
        },
      },
    });

    return {
      sent: true,
      delivered: true,
      messageId,
      topic,
      target: `topic:${topic}`,
    };
  } catch (err) {
    console.warn(`[FCM] Gagal mengirim push ke topik ${topic}: ${err.message}`);
    return { sent: false, delivered: false, reason: err.message };
  }
}

/**
 * Mengirimkan Push Notification FCM ke perangkat milik userId tertentu
 * menggunakan topik `user_<userId>` (selaras dengan Modul Praktikum 3
 * firebase_messaging 17.1.0 yang memakai FID onRegistered + register()).
 */
async function sendPushToUser({ userId, title, body, data = {} }) {
  const topicName = `user_${userId}`;
  return sendPushToTopic({
    topic: topicName,
    title,
    body,
    data,
  });
}

module.exports = {
  initFcmIfConfigured,
  getFcmStatus,
  registerFcmToken,
  sendPushToToken,
  sendPushToTopic,
  sendPushToUser,
};
