.pager off
-- Oturum 4 ödevi | Trafik silver tablosu: Ocak'ın backfill'i ve API'nin iki günü
-- Çalıştırma: DuckDB'de .read sql/silver/trafik.sql
-- Dosya kendi başına çalışır: kullandığı görünümü ve tabloyu kendisi tanımlar.
-- Dosya ikinci kez çalıştığında tablo değişmez: satır sayısı, araç toplamı ve snapshot sayısı aynı kalır.
-- Dosya lake.silver.trafik tablosunu silmez; tablo yoksa kurar.
-- Ödevin adımları ödev belgesinde ve oturumlar/04/OKU-BENI.md dosyasının "Ödev" bölümündedir.

-- Adım 1: API yanıtlarının tipli görünümü. veri/api/trafik_1_subat ve veri/api/trafik_2_subat klasörlerinin
-- bütün dosyalarını okur.
CREATE OR REPLACE VIEW trafik_api AS
SELECT
    rec.DATE_TIME::TIMESTAMP AS DATE_TIME,
    rec.LATITUDE::DOUBLE AS LATITUDE,
    rec.LONGITUDE::DOUBLE AS LONGITUDE,
    rec.GEOHASH,
    rec.MINIMUM_SPEED::BIGINT AS MINIMUM_SPEED,
    rec.MAXIMUM_SPEED::BIGINT AS MAXIMUM_SPEED,
    rec.AVERAGE_SPEED::BIGINT AS AVERAGE_SPEED,
    rec.NUMBER_OF_VEHICLES::BIGINT AS NUMBER_OF_VEHICLES,

    strptime(
        regexp_extract(
            filename,
            '([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2})'
        ),
        '%Y-%m-%dT%H-%M'
    ) AS _cekim_zamani,

    filename AS _kaynak_dosya
FROM (
    SELECT
        unnest(result.records) AS rec,
        filename
    FROM read_json_auto(
        [
            'veri/api/trafik_1_subat/*',
            'veri/api/trafik_2_subat/*'
        ],
        filename = true
    )
);
-- Adım 2: silver trafik tablosu. Yoksa kurulur.
CREATE TABLE IF NOT EXISTS lake.silver.trafik (
    DATE_TIME TIMESTAMP,
    LATITUDE DOUBLE,
    LONGITUDE DOUBLE,
    GEOHASH VARCHAR,
    MINIMUM_SPEED BIGINT,
    MAXIMUM_SPEED BIGINT,
    AVERAGE_SPEED BIGINT,
    NUMBER_OF_VEHICLES BIGINT,
    _cekim_zamani TIMESTAMP
);
-- Adım 3: Ocak'ın backfill'i. lake.bronze.trafik tablosunun Ocak satırları MERGE ile gelir.

MERGE INTO lake.silver.trafik t
USING (
    SELECT
        DATE_TIME,
        LATITUDE,
        LONGITUDE,
        GEOHASH,
        MINIMUM_SPEED,
        MAXIMUM_SPEED,
        AVERAGE_SPEED,
        NUMBER_OF_VEHICLES,
        _yukleme_zamani::TIMESTAMP AS _cekim_zamani
    FROM (
        SELECT *,
               row_number() OVER (
                   PARTITION BY DATE_TIME, GEOHASH
                   ORDER BY _yukleme_zamani DESC
               ) AS rn
        FROM lake.bronze.trafik
        WHERE _kaynak_dosya = 'trafik_2024_01.csv.gz'
    )
    WHERE rn = 1
) s
ON t.DATE_TIME = s.DATE_TIME
AND t.GEOHASH = s.GEOHASH
WHEN MATCHED
AND s._cekim_zamani > t._cekim_zamani
THEN UPDATE BY NAME
WHEN NOT MATCHED
THEN INSERT BY NAME;
-- Adım 4: API kayıtları MERGE ile gelir.

-- Adım 4: API kayıtları MERGE ile gelir.
MERGE INTO lake.silver.trafik t
USING (
    SELECT
        DATE_TIME,
        LATITUDE,
        LONGITUDE,
        GEOHASH,
        MINIMUM_SPEED,
        MAXIMUM_SPEED,
        AVERAGE_SPEED,
        NUMBER_OF_VEHICLES,
        _cekim_zamani
    FROM (
        SELECT *,
               row_number() OVER (
                   PARTITION BY DATE_TIME, GEOHASH
                   ORDER BY _cekim_zamani DESC
               ) AS rn
        FROM trafik_api
    )
    WHERE rn = 1
) s
ON t.DATE_TIME = s.DATE_TIME
AND t.GEOHASH = s.GEOHASH
WHEN MATCHED
AND s._cekim_zamani > t._cekim_zamani
THEN UPDATE BY NAME
WHEN NOT MATCHED
THEN INSERT BY NAME;


-- Adım 5: kontrol. Güne göre satır ve araç sayısı.

SELECT
    CASE
        WHEN DATE_TIME < TIMESTAMP '2024-02-01'
            THEN 'Ocak'
        ELSE day(DATE_TIME) || ' Şubat'
    END AS donem,
    count(*) AS satir_sayisi,
    sum(NUMBER_OF_VEHICLES) AS arac_toplami
FROM lake.silver.trafik
GROUP BY 1
ORDER BY 1;
SELECT count(*) AS snapshot_sayisi
FROM iceberg_snapshots('lake.silver.trafik');