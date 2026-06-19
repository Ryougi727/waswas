/**
 * WASWAS — API Backend Laporan Warga
 * ====================================
 * API sederhana untuk GET dan POST data laporan warga ke PostgreSQL/PostGIS.
 *
 * Install dependency:
 *   npm install express pg cors
 *
 * Jalankan:
 *   node server.js
 *
 * Server akan jalan di http://localhost:3000
 */

const express = require('express');
const cors = require('cors');
const { Pool } = require('pg');

const app = express();
app.use(cors());           // izinkan request dari file HTML manapun
app.use(express.json());   // parse JSON body

// ─── KONFIGURASI DATABASE ────────────────────────────────────────
const pool = new Pool({
  host: 'localhost',
  port: 5432,
  database: 'waswas',
  user: 'waswas_admin',
  password: 'waswas2024!',
});

// Tes koneksi saat startup
pool.query('SELECT NOW()')
  .then(() => console.log('✓ Terkoneksi ke PostgreSQL'))
  .catch(err => console.error('✗ Gagal konek database:', err.message));

// ─── GET — Ambil semua laporan warga ─────────────────────────────
app.get('/api/laporan', async (req, res) => {
  try {
    const result = await pool.query(`
      SELECT id, id_laporan, kategori, alamat, kecamatan,
             waktu_kejadian, jam_perkiraan, deskripsi,
             jumlah_korban, kerugian_rp, nama_pelapor, no_wa,
             lat, lng, status, created_at
      FROM sig_keamanan.v_laporan_warga
      ORDER BY created_at DESC
    `);
    res.json(result.rows);
  } catch (err) {
    console.error('GET /api/laporan error:', err.message);
    res.status(500).json({ error: 'Gagal mengambil data laporan' });
  }
});

// ─── POST — Tambah laporan baru ──────────────────────────────────
app.post('/api/laporan', async (req, res) => {
  const {
    kategori, alamat, kecamatan, waktu, jam,
    deskripsi, korban, kerugian, nama, wa, lat, lng
  } = req.body;

  // Validasi dasar
  if (!kategori || !alamat || !deskripsi) {
    return res.status(400).json({ error: 'Kategori, alamat, dan deskripsi wajib diisi' });
  }
  if (lat == null || lng == null) {
    return res.status(400).json({ error: 'Lokasi di peta belum ditandai' });
  }

  try {
    const result = await pool.query(`
      INSERT INTO sig_keamanan.laporan_warga
        (kategori, alamat, kecamatan, waktu_kejadian, jam_perkiraan,
         deskripsi, jumlah_korban, kerugian_rp, nama_pelapor, no_wa, geom)
      VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,
              ST_SetSRID(ST_MakePoint($11,$12), 4326))
      RETURNING id, 'RPT-' || LPAD(id::TEXT,3,'0') AS id_laporan
    `, [
      kategori, alamat, kecamatan || null,
      waktu || null, jam || null, deskripsi,
      korban || 0, kerugian || 0, nama || 'Anonim', wa || null,
      lng, lat
    ]);

    res.status(201).json(result.rows[0]);
  } catch (err) {
    console.error('POST /api/laporan error:', err.message);
    res.status(500).json({ error: 'Gagal menyimpan laporan' });
  }
});

// ─── PATCH — Update status laporan (untuk admin verifikasi) ─────
app.patch('/api/laporan/:id/status', async (req, res) => {
  const { id } = req.params;
  const { status } = req.body;

  if (!['menunggu', 'terverifikasi', 'ditolak'].includes(status)) {
    return res.status(400).json({ error: 'Status tidak valid' });
  }

  try {
    await pool.query(
      `UPDATE sig_keamanan.laporan_warga SET status = $1 WHERE id = $2`,
      [status, id]
    );
    res.json({ success: true });
  } catch (err) {
    console.error('PATCH error:', err.message);
    res.status(500).json({ error: 'Gagal update status' });
  }
});

// ─── HEALTH CHECK ─────────────────────────────────────────────────
app.get('/api/health', (req, res) => res.json({ status: 'ok' }));

const PORT = 3000;
app.listen(PORT, '0.0.0.0', () => {
  console.log(`✓ API WASWAS jalan di http://localhost:${PORT}`);
  console.log(`  Akses dari Windows: http://<IP_KALI>:${PORT}`);
});
