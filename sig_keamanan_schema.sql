-- ============================================================
--  SIG KEAMANAN — Skema Database PostgreSQL + PostGIS
--  Sistem Informasi Geografis Kriminalitas
--  Kota Bandar Lampung
-- ============================================================

-- ─── EKSTENSI ────────────────────────────────────────────────
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS postgis_topology;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pg_trgm;       -- untuk pencarian full-text

-- ─── SCHEMA ──────────────────────────────────────────────────
CREATE SCHEMA IF NOT EXISTS sig_keamanan;
SET search_path TO sig_keamanan, public;

-- ============================================================
--  TABEL REFERENSI
-- ============================================================

-- 1. Kategori Kejahatan
CREATE TABLE kategori_kejahatan (
    id            SERIAL PRIMARY KEY,
    kode          VARCHAR(20)  NOT NULL UNIQUE,
    nama          VARCHAR(100) NOT NULL,
    deskripsi     TEXT,
    tingkat_parah VARCHAR(10)  NOT NULL CHECK (tingkat_parah IN ('rendah','sedang','tinggi')),
    warna_hex     CHAR(7)      NOT NULL DEFAULT '#888888',
    ikon          VARCHAR(50),
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

INSERT INTO kategori_kejahatan (kode, nama, tingkat_parah, warna_hex, ikon) VALUES
    ('BUNUH',  'Pembunuhan',   'tinggi', '#FF4757', 'skull'),
    ('CURI',   'Pencurian',    'sedang', '#FF7F50', 'bag'),
    ('TIPU',   'Penipuan',     'sedang', '#FFD700', 'alert-triangle'),
    ('ANIAYA', 'Penganiayaan', 'sedang', '#A55EEA', 'fist'),
    ('NARKOB', 'Narkoba',      'rendah', '#2ED573', 'pill'),
    ('RAMPOK', 'Perampokan',   'tinggi', '#1E90FF', 'knife');

-- 2. Wilayah Administratif
CREATE TABLE wilayah (
    id            SERIAL PRIMARY KEY,
    kode_wilayah  VARCHAR(20)  NOT NULL UNIQUE,
    nama          VARCHAR(100) NOT NULL,
    tipe          VARCHAR(20)  NOT NULL CHECK (tipe IN ('kota','kecamatan','kelurahan')),
    parent_id     INT REFERENCES wilayah(id),
    geom          GEOMETRY(MultiPolygon, 4326),
    luas_km2      NUMERIC(10,4),
    jumlah_penduduk INT,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_wilayah_geom   ON wilayah USING GIST (geom);
CREATE INDEX idx_wilayah_parent ON wilayah (parent_id);

-- Kecamatan Bandar Lampung (geometri diisi via QGIS import)
INSERT INTO wilayah (kode_wilayah, nama, tipe) VALUES
    ('BDL',      'Kota Bandar Lampung',      'kota'),
    ('BDL-TBS',  'Teluk Betung Selatan',     'kecamatan'),
    ('BDL-TBU',  'Teluk Betung Utara',       'kecamatan'),
    ('BDL-RJS',  'Rajabasa',                 'kecamatan'),
    ('BDL-KDT',  'Kedaton',                  'kecamatan'),
    ('BDL-TKP',  'Tanjung Karang Pusat',     'kecamatan'),
    ('BDL-TKT',  'Tanjung Karang Timur',     'kecamatan'),
    ('BDL-TKB',  'Tanjung Karang Barat',     'kecamatan'),
    ('BDL-PNJ',  'Panjang',                  'kecamatan'),
    ('BDL-SKR',  'Sukarame',                 'kecamatan'),
    ('BDL-WHM',  'Way Halim',                'kecamatan'),
    ('BDL-KML',  'Kemiling',                 'kecamatan'),
    ('BDL-LBR',  'Labuhan Ratu',             'kecamatan'),
    ('BDL-LKP',  'Langkapura',               'kecamatan'),
    ('BDL-BKH',  'Bumi Waras',               'kecamatan'),
    ('BDL-ENG',  'Enggal',                   'kecamatan'),
    ('BDL-SBR',  'Sukabumi',                 'kecamatan'),
    ('BDL-TLK',  'Teluk Betung Barat',       'kecamatan'),
    ('BDL-WYL',  'Way Laga',                 'kecamatan'),
    ('BDL-LBK',  'Labuhan Ratu',             'kecamatan');

-- 3. Status Kasus
CREATE TABLE status_kasus (
    id    SERIAL PRIMARY KEY,
    kode  VARCHAR(20) NOT NULL UNIQUE,
    label VARCHAR(50) NOT NULL,
    urutan INT NOT NULL DEFAULT 0
);
INSERT INTO status_kasus (kode, label, urutan) VALUES
    ('BARU',    'Baru Dilaporkan', 1),
    ('PROSES',  'Dalam Proses',    2),
    ('SIDANG',  'Persidangan',     3),
    ('SELESAI', 'Selesai',         4),
    ('ARSIP',   'Diarsipkan',      5);

-- ============================================================
--  TABEL UTAMA
-- ============================================================

-- 4. Insiden / Titik Kriminalitas
CREATE TABLE insiden (
    id              UUID         PRIMARY KEY DEFAULT uuid_generate_v4(),
    nomor_kasus     VARCHAR(30)  NOT NULL UNIQUE,   -- KRM-2024-0001
    kategori_id     INT          NOT NULL REFERENCES kategori_kejahatan(id),
    wilayah_id      INT          REFERENCES wilayah(id),
    status_id       INT          NOT NULL REFERENCES status_kasus(id),

    -- Lokasi (PostGIS)
    geom            GEOMETRY(Point, 4326) NOT NULL,
    alamat_lengkap  TEXT,
    kelurahan       VARCHAR(100),
    kecamatan       VARCHAR(100),
    rt_rw           VARCHAR(20),

    -- Waktu
    waktu_kejadian  TIMESTAMPTZ  NOT NULL,
    waktu_laporan   TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    waktu_selesai   TIMESTAMPTZ,

    -- Detail
    deskripsi       TEXT,
    jumlah_korban   SMALLINT     DEFAULT 0,
    jumlah_pelaku   SMALLINT     DEFAULT 0,
    kerugian_rp     BIGINT       DEFAULT 0,         -- kerugian materi (Rupiah)

    -- Petugas & Referensi
    petugas_id      INT,
    referensi_media TEXT[],       -- link berita / dokumen
    foto_urls       TEXT[],       -- URL foto TKP

    -- Metadata
    sumber_data     VARCHAR(50)  DEFAULT 'manual',  -- manual/qgis/api
    verified        BOOLEAN      DEFAULT FALSE,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Indeks spasial & atribut
CREATE INDEX idx_insiden_geom        ON insiden USING GIST (geom);
CREATE INDEX idx_insiden_waktu       ON insiden (waktu_kejadian DESC);
CREATE INDEX idx_insiden_kategori    ON insiden (kategori_id);
CREATE INDEX idx_insiden_wilayah     ON insiden (wilayah_id);
CREATE INDEX idx_insiden_status      ON insiden (status_id);
CREATE INDEX idx_insiden_nomor       ON insiden (nomor_kasus);
CREATE INDEX idx_insiden_bulan       ON insiden (DATE_TRUNC('month', waktu_kejadian));

-- Auto-update updated_at
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN NEW.updated_at = NOW(); RETURN NEW; END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_insiden_updated
    BEFORE UPDATE ON insiden
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- 5. Zona Daerah Rawan
CREATE TABLE zona_rawan (
    id            SERIAL PRIMARY KEY,
    nama          VARCHAR(100) NOT NULL,
    wilayah_id    INT          REFERENCES wilayah(id),
    tingkat       VARCHAR(10)  NOT NULL CHECK (tingkat IN ('rendah','sedang','tinggi','kritis')),
    geom          GEOMETRY(Polygon, 4326) NOT NULL,
    radius_meter  INT          DEFAULT 500,
    indeks_skor   NUMERIC(5,2) DEFAULT 0,    -- skor kerawanan 0–100
    keterangan    TEXT,
    aktif         BOOLEAN      DEFAULT TRUE,
    berlaku_dari  DATE,
    berlaku_sampai DATE,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_zona_rawan_geom ON zona_rawan USING GIST (geom);

-- ============================================================
--  TABEL PENDUKUNG
-- ============================================================

-- 6. Pos Polisi / Kantor Polsek
CREATE TABLE pos_polisi (
    id          SERIAL PRIMARY KEY,
    nama        VARCHAR(100) NOT NULL,
    tipe        VARCHAR(30)  NOT NULL CHECK (tipe IN ('Polda','Polres','Polsek','Pos Polisi','Bhabinkamtibmas')),
    wilayah_id  INT          REFERENCES wilayah(id),
    geom        GEOMETRY(Point, 4326) NOT NULL,
    alamat      TEXT,
    telepon     VARCHAR(30),
    aktif       BOOLEAN      DEFAULT TRUE
);
CREATE INDEX idx_pos_polisi_geom ON pos_polisi USING GIST (geom);

INSERT INTO pos_polisi (nama, tipe, geom, alamat) VALUES
    ('Polresta Bandar Lampung', 'Polres',
     ST_SetSRID(ST_MakePoint(105.2642, -5.4293), 4326),
     'Jl. Wolter Monginsidi No.1, Bandar Lampung'),
    ('Polsek Teluk Betung',     'Polsek',
     ST_SetSRID(ST_MakePoint(105.2736, -5.4478), 4326),
     'Jl. Laksamana Malahayati, Teluk Betung'),
    ('Polsek Tanjung Karang',   'Polsek',
     ST_SetSRID(ST_MakePoint(105.2604, -5.4245), 4326),
     'Jl. Ahmad Yani, Tanjung Karang Pusat'),
    ('Polsek Rajabasa',         'Polsek',
     ST_SetSRID(ST_MakePoint(105.2488, -5.3741), 4326),
     'Jl. Rajabasa Raya, Rajabasa'),
    ('Polsek Panjang',          'Polsek',
     ST_SetSRID(ST_MakePoint(105.3020, -5.4703), 4326),
     'Jl. Yos Sudarso, Panjang');

-- 7. Laporan Harian (ringkasan otomatis)
CREATE TABLE laporan_harian (
    id              SERIAL PRIMARY KEY,
    tanggal         DATE        NOT NULL UNIQUE,
    total_insiden   INT         DEFAULT 0,
    insiden_baru    INT         DEFAULT 0,
    insiden_selesai INT         DEFAULT 0,
    kategori_json   JSONB,       -- {"CURI":12,"TIPU":5,...}
    wilayah_json    JSONB,       -- {"BDL-TBS":8,"BDL-TKP":6,...}
    jam_json        JSONB,       -- {"00":2,"01":0,...,"23":1}
    generated_at    TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
--  VIEW UNTUK GEOSERVER / API
-- ============================================================

-- View: insiden lengkap dengan join
CREATE OR REPLACE VIEW v_insiden_lengkap AS
SELECT
    i.id,
    i.nomor_kasus,
    i.geom,
    ST_X(i.geom)           AS longitude,
    ST_Y(i.geom)           AS latitude,
    k.kode                 AS kategori_kode,
    k.nama                 AS kategori_nama,
    k.tingkat_parah,
    k.warna_hex,
    w.nama                 AS kecamatan_nama,
    sk.label               AS status_label,
    i.alamat_lengkap,
    i.waktu_kejadian,
    EXTRACT(YEAR  FROM i.waktu_kejadian) AS tahun,
    EXTRACT(MONTH FROM i.waktu_kejadian) AS bulan,
    EXTRACT(DOW   FROM i.waktu_kejadian) AS hari_minggu,
    EXTRACT(HOUR  FROM i.waktu_kejadian) AS jam,
    i.jumlah_korban,
    i.jumlah_pelaku,
    i.kerugian_rp,
    i.deskripsi,
    i.verified
FROM insiden i
JOIN kategori_kejahatan k  ON k.id = i.kategori_id
LEFT JOIN wilayah w        ON w.id = i.wilayah_id
JOIN status_kasus sk       ON sk.id = i.status_id;

-- View: statistik per kecamatan
CREATE OR REPLACE VIEW v_statistik_kecamatan AS
SELECT
    w.id,
    w.nama                          AS kecamatan,
    COUNT(i.id)                     AS total_insiden,
    COUNT(i.id) FILTER (WHERE k.tingkat_parah = 'tinggi') AS insiden_tinggi,
    COUNT(i.id) FILTER (WHERE k.tingkat_parah = 'sedang') AS insiden_sedang,
    COUNT(i.id) FILTER (WHERE k.tingkat_parah = 'rendah') AS insiden_rendah,
    ROUND(AVG(i.kerugian_rp))       AS rata_kerugian,
    MAX(i.waktu_kejadian)           AS insiden_terakhir,
    w.geom
FROM wilayah w
LEFT JOIN insiden i    ON i.wilayah_id = w.id
LEFT JOIN kategori_kejahatan k ON k.id = i.kategori_id
WHERE w.tipe = 'kecamatan'
GROUP BY w.id, w.nama, w.geom;

-- View: heatmap titik (untuk Leaflet.heat)
CREATE OR REPLACE VIEW v_heatmap AS
SELECT
    i.id,
    ST_Y(i.geom)           AS lat,
    ST_X(i.geom)           AS lng,
    CASE k.tingkat_parah
        WHEN 'tinggi' THEN 1.0
        WHEN 'sedang' THEN 0.6
        ELSE 0.3
    END                    AS intensity,
    k.kode                 AS kategori
FROM insiden i
JOIN kategori_kejahatan k ON k.id = i.kategori_id
WHERE i.verified = TRUE
   OR i.created_at > NOW() - INTERVAL '30 days';

-- ============================================================
--  FUNGSI ANALISIS SPASIAL
-- ============================================================

-- Insiden dalam radius tertentu dari suatu titik
CREATE OR REPLACE FUNCTION fn_insiden_dalam_radius(
    p_lon    FLOAT,
    p_lat    FLOAT,
    p_meter  INT DEFAULT 1000
)
RETURNS TABLE (
    id           UUID,
    nomor_kasus  VARCHAR,
    kategori     VARCHAR,
    jarak_meter  FLOAT,
    waktu        TIMESTAMPTZ
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        i.id,
        i.nomor_kasus,
        k.nama,
        ROUND(ST_Distance(
            i.geom::GEOGRAPHY,
            ST_SetSRID(ST_MakePoint(p_lon, p_lat), 4326)::GEOGRAPHY
        ))::FLOAT AS jarak_meter,
        i.waktu_kejadian
    FROM insiden i
    JOIN kategori_kejahatan k ON k.id = i.kategori_id
    WHERE ST_DWithin(
        i.geom::GEOGRAPHY,
        ST_SetSRID(ST_MakePoint(p_lon, p_lat), 4326)::GEOGRAPHY,
        p_meter
    )
    ORDER BY jarak_meter;
END;
$$ LANGUAGE plpgsql;

-- Hitung indeks kerawanan per zona (refresh otomatis)
CREATE OR REPLACE FUNCTION fn_hitung_indeks_rawan()
RETURNS VOID AS $$
BEGIN
    UPDATE zona_rawan z
    SET indeks_skor = sub.skor
    FROM (
        SELECT
            zr.id,
            LEAST(100, COUNT(i.id) * 5.0 +
                  COUNT(i.id) FILTER (WHERE k.tingkat_parah='tinggi') * 10.0
            ) AS skor
        FROM zona_rawan zr
        LEFT JOIN insiden i ON ST_Within(i.geom, zr.geom)
            AND i.waktu_kejadian > NOW() - INTERVAL '90 days'
        LEFT JOIN kategori_kejahatan k ON k.id = i.kategori_id
        WHERE zr.aktif = TRUE
        GROUP BY zr.id
    ) sub
    WHERE z.id = sub.id;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
--  CONTOH DATA INSIDEN
-- ============================================================
DO $$
DECLARE
    v_cat_id  INT;
    v_wil_id  INT;
    v_stat_id INT;
    i         INT;
    cats      INT[];
    stats     INT[];
    wils      INT[];
    base_lons FLOAT[] := ARRAY[105.273, 105.260, 105.249, 105.255, 105.302, 105.270, 105.277, 105.228, 105.287, 105.234];
    base_lats FLOAT[] := ARRAY[-5.448, -5.424, -5.374, -5.397, -5.470, -5.352, -5.395, -5.393, -5.370, -5.405];
BEGIN
    SELECT ARRAY_AGG(id) INTO cats  FROM kategori_kejahatan;
    SELECT ARRAY_AGG(id) INTO stats FROM status_kasus;
    SELECT ARRAY_AGG(id) INTO wils  FROM wilayah WHERE tipe='kecamatan' LIMIT 10;

    FOR i IN 1..100 LOOP
        INSERT INTO insiden (
            nomor_kasus, kategori_id, wilayah_id, status_id,
            geom, alamat_lengkap, kecamatan,
            waktu_kejadian, jumlah_korban, kerugian_rp
        ) VALUES (
            'KRM-2024-' || LPAD(i::TEXT, 4, '0'),
            cats[1 + MOD(i-1, array_length(cats,1))],
            wils[1 + MOD(i-1, array_length(wils,1))],
            stats[1 + MOD(i-1, array_length(stats,1))],
            ST_SetSRID(ST_MakePoint(
                base_lons[1 + MOD(i-1, 10)] + (RANDOM()-0.5)*0.03,
                base_lats[1 + MOD(i-1, 10)] + (RANDOM()-0.5)*0.03
            ), 4326),
            'Jl. Contoh No.' || i || ', Bandar Lampung',
            'Kecamatan ' || (i % 10 + 1),
            NOW() - (RANDOM() * 365 || ' days')::INTERVAL,
            (RANDOM()*3)::INT,
            (RANDOM() * 50000000)::BIGINT
        );
    END LOOP;
END $$;

-- ============================================================
--  AKSES & ROLE UNTUK GEOSERVER
-- ============================================================
CREATE ROLE geoserver_ro LOGIN PASSWORD 'geoserver_pass_2024!';
GRANT USAGE ON SCHEMA sig_keamanan TO geoserver_ro;
GRANT SELECT ON ALL TABLES  IN SCHEMA sig_keamanan TO geoserver_ro;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA sig_keamanan TO geoserver_ro;

CREATE ROLE sig_app LOGIN PASSWORD 'sig_app_pass_2024!';
GRANT USAGE ON SCHEMA sig_keamanan TO sig_app;
GRANT SELECT, INSERT, UPDATE ON insiden, laporan_harian TO sig_app;
GRANT SELECT ON ALL TABLES IN SCHEMA sig_keamanan TO sig_app;

-- ============================================================
--  QUERY CONTOH
-- ============================================================
-- Titik insiden sebagai GeoJSON (untuk Leaflet):
--   SELECT json_build_object(
--     'type','FeatureCollection',
--     'features', json_agg(ST_AsGeoJSON(v.*)::json)
--   ) FROM v_insiden_lengkap v
--   WHERE v.tahun = 2024 AND v.kategori_kode = 'CURI';
--
-- Insiden dalam radius 1 km dari POLRESTA:
--   SELECT * FROM fn_insiden_dalam_radius(105.2642, -5.4293, 1000);
--
-- Recalculate indeks rawan:
--   SELECT fn_hitung_indeks_rawan();
