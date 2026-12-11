-- Oturum 6 | Ödev: bir hafta önceyle karşılaştırma
-- Bu dosyayı siz dolduruyorsunuz. Çalıştırma, terminalde depo kökünden:
--   bash oturumlar/06/spark.sh -f spark/kopru_haftalik.sql
-- Dosya kendi başına çalışır: ikinci kez çalıştığında aynı tabloyu verir.

-- Adım 1. lake.gold.kopru_haftalik tablosu
-- Kaynak: lake.gold.kopru_saatlik. Her köprü, gün ve saat için bir satır. Kolonlar:
--   kopru, tarih, saat, ort_arac  kaynak tablodaki gibi
--   gecen_hafta                   aynı köprüde, 7 gün önce, aynı saatteki ort_arac
--   fark                          ort_arac - gecen_hafta, bir ondalıkla
-- 7 gün önceki satırı olmayan satırlar tabloya girmez.


-- Adım 2. Bakım ekibinin sorusu: gece 03.00'te trafiği haftadan haftaya en çok oynayan köprü
-- Her köprü için saat 3 satırlarında fark'ın mutlak değerinin ortalaması (abs), büyükten küçüğe.


-- Performans notu. Her sorunun altındaki Cevap satırını doldurun; satırlar -- ile başlar.
-- 1. Spark Adım 1'deki join için hangi stratejiyi seçti? Planın hangi satırında gördünüz, neden bu stratejiyi seçti?
-- Cevap: SortMergeJoin. Physical Plan içinde SortMergeJoin satırında görüldü. İki tarafta da benzer büyüklükte veri olduğu için Spark bu stratejiyi seçti.

-- 2. lake.gold.kopru_haftalik kaç dosyadan oluşuyor? Bu tabloya partition ekler miydiniz? Neden?
-- Cevap: 1 dosyadan oluşuyor. Partition eklemezdim çünkü tablo küçük ve tek dosyada tutuluyor.bash oturumlar/06/spark.sh -f spark/kopru_haftalik.sql
-- 3. Adım 2'nin sonucuna göre bakım ekibi geçen haftanın gece trafiğine hangi köprüde en az güvenebilir?
-- Cevap:
CREATE OR REPLACE TABLE lake.gold.kopru_haftalik AS
SELECT
    k1.kopru,
    k1.tarih,
    k1.saat,
    k1.ort_arac,
    k2.ort_arac AS gecen_hafta,
    ROUND(k1.ort_arac - k2.ort_arac, 1) AS fark
FROM lake.gold.kopru_saatlik k1
JOIN lake.gold.kopru_saatlik k2
    ON k1.kopru = k2.kopru
   AND k1.saat = k2.saat
   AND k2.tarih = date_sub(k1.tarih, 7);
   
   SELECT
    kopru,
    ROUND(AVG(ABS(fark)), 1) AS ort_mutlak_fark
FROM lake.gold.kopru_haftalik
WHERE saat = 3
GROUP BY kopru
ORDER BY ort_mutlak_fark DESC;

