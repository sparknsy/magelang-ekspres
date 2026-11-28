-- ============================================================================
-- MAGELANG EKSPRES (PT. Wahana Semesta Magelang - Grup Jawa Pos)
-- Skema Migrasi Database v2: Kategori, Sosial Media Footer, Folder E-Paper,
-- Kompresi PDF Lossless, dan Mode Baca (5 Artikel/PDF + Integrasi Berita)
-- ============================================================================

CREATE TABLE IF NOT EXISTS company_profile (
    id                  SERIAL PRIMARY KEY,
    brand_name          VARCHAR(120) NOT NULL DEFAULT 'MAGELANG EKSPRES',
    slogan              VARCHAR(160) NOT NULL DEFAULT 'Korane Wong Kedu',
    legal_entity        VARCHAR(160) NOT NULL DEFAULT 'PT. Wahana Semesta Magelang',
    parent_group        VARCHAR(120) NOT NULL DEFAULT 'Grup Jawa Pos',
    established_date    DATE         NOT NULL DEFAULT '2010-07-05',
    publication_type    VARCHAR(120) NOT NULL DEFAULT 'Harian Umum Magelang Ekspres',
    publish_time        VARCHAR(60)  NOT NULL DEFAULT 'Pagi hari',
    default_pages       INT          NOT NULL DEFAULT 12,
    publish_frequency   VARCHAR(80)  NOT NULL DEFAULT '5 kali seminggu',
    circulation_daily   INT          NOT NULL DEFAULT 2650,
    paper_spec          VARCHAR(160) NOT NULL DEFAULT 'Lebar 325 mm x Tinggi 560 mm (Junior broadsheet)',
    page_spec           VARCHAR(160) NOT NULL DEFAULT 'Lebar 300 mm x Tinggi 540 mm',
    column_spec_json    JSONB        NOT NULL DEFAULT '{}'::jsonb,
    distribution_json   JSONB        NOT NULL DEFAULT '{"magelang":45.3,"temanggung":13.6,"wonosobo":25.8,"purworejo":15.3}'::jsonb,
    office_address      TEXT         NOT NULL DEFAULT 'Jl. A. Yani No. 348 Kedungsari Kota Magelang',
    phone               VARCHAR(40)  NOT NULL DEFAULT '0293-310846',
    editorial_email     VARCHAR(120) NOT NULL DEFAULT 'magelangekspres@yahoo.co.id',
    advertising_email   VARCHAR(120) NOT NULL DEFAULT 'iklanmglekspres@gmail.com',
    npwp                VARCHAR(60)  NOT NULL DEFAULT '02.840.142.0-524.000',
    updated_at          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS categories (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(100) NOT NULL UNIQUE,
    slug        VARCHAR(120) NOT NULL UNIQUE,
    description TEXT         DEFAULT '',
    is_active   BOOLEAN      NOT NULL DEFAULT TRUE,
    sort_order  INT          NOT NULL DEFAULT 0,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS social_links (
    id          SERIAL PRIMARY KEY,
    platform    VARCHAR(40)  NOT NULL, -- instagram, facebook, youtube, tiktok, x, whatsapp, globe, linkedin, telegram
    label       VARCHAR(80)  NOT NULL,
    icon_class  VARCHAR(80)  NOT NULL,
    url         TEXT         NOT NULL,
    is_active   BOOLEAN      NOT NULL DEFAULT TRUE,
    sort_order  INT          NOT NULL DEFAULT 0,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS publications (
    id                   SERIAL PRIMARY KEY,
    title                VARCHAR(255) NOT NULL,
    publisher            VARCHAR(160) NOT NULL DEFAULT 'PT. Wahana Semesta Magelang',
    category_id          INT          REFERENCES categories(id) ON DELETE SET NULL,
    publication_date     DATE         NOT NULL,
    folder_name          VARCHAR(200) DEFAULT NULL,
    page_count           INT          NOT NULL DEFAULT 12,
    cover_url            TEXT         NOT NULL,
    pdf_url              TEXT         DEFAULT NULL,
    pdf_original_bytes   BIGINT       DEFAULT 0,
    pdf_compressed_bytes BIGINT       DEFAULT 0,
    pages_json           JSONB        NOT NULL DEFAULT '[]'::jsonb,
    is_premium           BOOLEAN      NOT NULL DEFAULT FALSE,
    status               VARCHAR(20)  NOT NULL DEFAULT 'published',
    created_at           TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at           TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS publication_pages (
    id              SERIAL PRIMARY KEY,
    publication_id  INT          NOT NULL REFERENCES publications(id) ON DELETE CASCADE,
    page_number     INT          NOT NULL,
    file_name       VARCHAR(255) NOT NULL,
    file_url        TEXT         NOT NULL,
    media_type      VARCHAR(20)  NOT NULL DEFAULT 'image', -- image | pdf
    UNIQUE (publication_id, page_number)
);

CREATE TABLE IF NOT EXISTS reading_mode_articles (
    id              SERIAL PRIMARY KEY,
    publication_id  INT          NOT NULL REFERENCES publications(id) ON DELETE CASCADE,
    article_id      INT          DEFAULT NULL, -- Terhubung langsung ke tabel articles (Halaman Berita)
    slot_order      SMALLINT     NOT NULL CHECK (slot_order BETWEEN 1 AND 5),
    page_number     INT          NOT NULL DEFAULT 1,
    category_id     INT          REFERENCES categories(id) ON DELETE SET NULL,
    category_name   VARCHAR(100) NOT NULL DEFAULT 'Berita Utama',
    title           VARCHAR(255) NOT NULL,
    share_slug      VARCHAR(180) NOT NULL UNIQUE,
    excerpt         TEXT         NOT NULL DEFAULT '',
    content         TEXT         NOT NULL,
    cover_image     TEXT         NOT NULL, -- Wajib foto/gambar pendukung
    author_name     VARCHAR(120) NOT NULL DEFAULT 'Redaksi Magelang Ekspres',
    sync_to_news    BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (publication_id, slot_order)
);

CREATE INDEX IF NOT EXISTS idx_reading_mode_pub ON reading_mode_articles(publication_id, slot_order);
CREATE INDEX IF NOT EXISTS idx_reading_mode_slug ON reading_mode_articles(share_slug);
CREATE INDEX IF NOT EXISTS idx_social_links_active ON social_links(is_active, sort_order);
