const fs = require('fs');
const path = require('path');

let firebaseAdmin = null;
let isFcmReady = false;

/**
 * Inisialisasi Firebase Admin SDK khusus untuk pengiriman Push Notification FCM
 * (100% sesuai aturan proyek & Modul Praktikum 3: Firebase HANYA dipakai untuk kurir
 * notifikasi FCM, sedangkan seluruh data aplikasi disimpan di database MySQL).
 */
function initFcmIfConfigured() {
  if (isFcmReady) return true;

  try {
    // Cek apakah package firebase-admin sudah terpasang dan file kunci tersedia
    firebaseAdmin = require('firebase-admin');
    const relPath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH || './serviceAccountKey.json';
    const keyPath = path.resolve(__dirname, '..', '..', relPath);

    if (!fs.existsSync(keyPath)) {
      return false;
    }

    if (firebaseAdmin.apps.length === 0) {
      const serviceAccount = JSON.parse(fs.readFileSync(keyPath, 'utf8'));
      firebaseAdmin.initializeApp({
        credential: firebaseAdmin.credential.cert(serviceAccount),
      });
    }

    isFcmReady = true;
    console.log('[FCM] Firebase Cloud Messaging siap mengirim push notification.');
    return true;
  } catch (err) {
    console.warn(`[FCM] Belum aktif (${err.message}). Server tetap berjalan normal.`);
    return false;
  }
}

/**
 * Mengirimkan Push Notification FCM ke perangkat milik userId tertentu
 * menggunakan topik `user_<userId>` (selaras dengan Modul Praktikum 3
 * firebase_messaging 17.1.0 yang memakai FID onRegistered + register(), tanpa getToken()).
 */
async function sendPushToUser({ userId, title, body, data = {} }) {
  try {
    if (!initFcmIfConfigured() || !firebaseAdmin) {
      return { sent: false, reason: 'FCM service account belum dikonfigurasi' };
    }

    // Semua nilai pada payload `data` FCM wajib bertipe string
    const stringData = {};
    for (const [k, v] of Object.entries(data)) {
      stringData[k] = String(v);
    }

    const topicName = `user_${userId}`;
    const messageId = await firebaseAdmin.messaging().send({
      topic: topicName,
      notification: { title, body },
      data: stringData,
      android: {
        priority: 'high',
        notification: {
          sound: 'default',
        },
      },
    });

    return { sent: true, messageId, topic: topicName };
  } catch (err) {
    console.warn(`[FCM] Gagal mengirim push notification ke user ${userId}: ${err.message}`);
    return { sent: false, reason: err.message };
  }
}

module.exports = {
  initFcmIfConfigured,
  sendPushToUser,
};
