-- ============================================================
--  WASWAS — Kurangi Data Insiden dari 100 → 50 baris
-- ============================================================
-- Jalankan ini SEBELUM geocoding, supaya tidak geocode data
-- yang nanti dihapus (hemat waktu & tidak kena rate limit sia-sia)

SET search_path TO sig_keamanan, public;

-- ─── CEK JUMLAH DATA SAAT INI ──────────────────────────────────
SELECT COUNT(*) AS total_sebelum FROM insiden;

-- ─── HAPUS 50 BARIS TERAKHIR (berdasarkan nomor_kasus) ─────────
-- Menyisakan 50 baris pertama (KRM-2024-0001 s/d KRM-2024-0050)
DELETE FROM insiden
WHERE id IN (
    SELECT id FROM insiden
    ORDER BY nomor_kasus DESC
    LIMIT (SELECT COUNT(*) - 50 FROM insiden)
);

-- ─── VERIFIKASI HASIL ───────────────────────────────────────────
SELECT COUNT(*) AS total_sesudah FROM insiden;

-- Lihat sample data yang tersisa
SELECT nomor_kasus, alamat_lengkap, kecamatan, waktu_kejadian
FROM insiden
ORDER BY nomor_kasus
LIMIT 10;

-- ============================================================
--  ALTERNATIF: Kalau ingin pilih 50 baris SECARA RANDOM
--  (bukan berdasarkan nomor_kasus terkecil)
-- ============================================================
-- Uncomment baris di bawah ini jika ingin random:
--
-- DELETE FROM insiden
-- WHERE id NOT IN (
--     SELECT id FROM insiden
--     ORDER BY RANDOM()
--     LIMIT 50
-- );
