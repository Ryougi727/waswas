-- ============================================================
--  WASWAS — Tabel Laporan Warga
-- ============================================================
-- Tabel terpisah dari `insiden` (data resmi/terverifikasi).
-- Laporan warga masuk ke sini dulu dengan status 'menunggu',
-- baru dipindah/diverifikasi ke tabel `insiden` oleh admin.

SET search_path TO sig_keamanan, public;

CREATE TABLE IF NOT EXISTS laporan_warga (
    id              SERIAL PRIMARY KEY,
    kategori        VARCHAR(20)  NOT NULL,
    alamat          TEXT         NOT NULL,
    kecamatan       VARCHAR(100),
    waktu_kejadian  TIMESTAMP,
    jam_perkiraan   VARCHAR(20),
    deskripsi       TEXT,
    jumlah_korban   INT          DEFAULT 0,
    kerugian_rp     BIGINT       DEFAULT 0,
    nama_pelapor    VARCHAR(100) DEFAULT 'Anonim',
    no_wa           VARCHAR(30),
    geom            GEOMETRY(Point, 4326),
    status          VARCHAR(20)  DEFAULT 'menunggu'
                    CHECK (status IN ('menunggu','terverifikasi','ditolak')),
    created_at      TIMESTAMPTZ  DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_laporan_warga_geom
    ON laporan_warga USING GIST (geom);

CREATE INDEX IF NOT EXISTS idx_laporan_warga_status
    ON laporan_warga (status);

CREATE INDEX IF NOT EXISTS idx_laporan_warga_created
    ON laporan_warga (created_at DESC);

-- ─── VIEW untuk ditampilkan di frontend (sudah include lat/lng) ─
CREATE OR REPLACE VIEW v_laporan_warga AS
SELECT
    id,
    'RPT-' || LPAD(id::TEXT, 3, '0') AS id_laporan,
    kategori,
    alamat,
    kecamatan,
    waktu_kejadian,
    jam_perkiraan,
    deskripsi,
    jumlah_korban,
    kerugian_rp,
    nama_pelapor,
    no_wa,
    ST_Y(geom) AS lat,
    ST_X(geom) AS lng,
    status,
    created_at
FROM laporan_warga
ORDER BY created_at DESC;

-- ─── Grant akses untuk role aplikasi ─────────────────────────────
GRANT SELECT, INSERT ON laporan_warga TO waswas_admin;
GRANT USAGE, SELECT ON SEQUENCE laporan_warga_id_seq TO waswas_admin;
GRANT SELECT ON v_laporan_warga TO waswas_admin;

-- Cek tabel sudah dibuat
SELECT COUNT(*) AS total_laporan FROM laporan_warga;
