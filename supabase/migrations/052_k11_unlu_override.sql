-- 052: K11 Beşiktaş ve Trabzonspor golcülerinden 9 oyuncu elle ünlü (kademe_override)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz. Tekrar çalıştırılabilir.
--
-- Neden: K11 ("Süper Lig tarihinde {Kulüp} formasıyla en çok gol atan 10 oyuncu") listelerinde her listede en az 5 ünlü
-- olsun. Ortalama Türk futbolseverin tanıdığı ama skoru düşük kalan kulüp efsaneleri ünlüye çıkarılır.
--   Beşiktaş (114)   : Feyyaz Uçar, Ertuğrul Sağlam, Oktay Derelioğlu, Bobô
--   Trabzonspor (449): Hami Mandıralı, Fatih Tekke, Umut Bulut, Gökdeniz Karadeniz, Shota Arveladze
-- Oyuncular isimle değil, top10_kaynak_listeleri'ndeki K11 satırlarının cevap_id'siyle bulunur. Her kimlik kendi
-- listesinde tam olarak bir satıra ve oyuncular'da bir kayda denk gelmezse dosya hata verip durur.
-- Uygulama ve gece işi coalesce(kademe_override, kademe) kullanır; kademeler.py kademe_override'a dokunmaz.
--
-- Erişim değişmez: kademe_override 017'den beri var, yeni kolon yok.
--
-- Kontrol: dosyanın sonundaki sorgu iki K11 listesini son kademeleriyle gösterir (her listede en az 5 'unlu').

begin;

drop table if exists pg_temp.k11_unlu;
create temp table k11_unlu (
    anahtar text not null,
    oyuncu_id uuid primary key,
    isim text not null  -- sadece okunabilirlik için; eşleştirmede kullanılmaz
);

insert into k11_unlu (anahtar, oyuncu_id, isim) values
    ('114', '4c088770-f7f4-4260-9bc1-1d90f4982412', 'Feyyaz Uçar'),
    ('114', 'f172f5ee-2697-444a-a41a-c0e8e3b9080a', 'Ertuğrul Sağlam'),
    ('114', '4ee81641-2670-48b1-8bfd-7776ac135d8d', 'Oktay Derelioğlu'),
    ('114', '6d8eac0a-e319-4429-96bf-8237068aa611', 'Bobô'),
    ('449', 'ef97d68a-321a-4a81-bd45-f1dc7f6f854a', 'Hami Mandıralı'),
    ('449', '15754bfa-4f9e-4575-88f5-3a36f360cdfe', 'Fatih Tekke'),
    ('449', '83bf6b2d-0413-4e73-be0e-23860437b2b4', 'Umut Bulut'),
    ('449', '3a8a3636-9509-4dcd-9e54-f906c73cf02a', 'Gökdeniz Karadeniz'),
    ('449', '9f43cf38-ac04-404b-8b36-8c8c80326beb', 'Shota Arveladze');

-- Her kimlik: kendi K11 listesinde tam 1 satır ve oyuncular'da 1 kayıt. Değilse dur.
do $$
declare
    hatali text;
begin
    select string_agg(k.isim || ' (' || k.anahtar || '): listede ' || coalesce(l.adet, 0) || ' satır, oyuncular''da '
                      || coalesce(o.adet, 0) || ' kayıt', '; ')
    into hatali
    from k11_unlu k
    left join lateral (
        select count(*) as adet
        from public.top10_kaynak_listeleri t
        cross join lateral jsonb_array_elements(t.satirlar) s
        where t.kod = 'K11' and t.anahtar = k.anahtar and s ->> 'cevap_id' = k.oyuncu_id::text
    ) l on true
    left join lateral (
        select count(*) as adet from public.oyuncular x where x.id = k.oyuncu_id
    ) o on true
    where coalesce(l.adet, 0) <> 1 or coalesce(o.adet, 0) <> 1;

    if hatali is not null then
        raise exception '052 durdu, eşleşmeyen oyuncu: %', hatali;
    end if;
    if (select count(*) from k11_unlu) <> 9 then
        raise exception '052 durdu: 9 oyuncu bekleniyordu';
    end if;
end $$;

update public.oyuncular o
set kademe_override = 'unlu'
from k11_unlu k
where o.id = k.oyuncu_id
  and o.kademe_override is distinct from 'unlu';

commit;

-- İki K11 listesi son kademeleriyle (SQL Editor bu sonucu gösterir)
select t.baslik_degiskeni as liste,
       (s ->> 'sira')::int as sira,
       s ->> 'kaynak_isim' as oyuncu,
       (s ->> 'deger')::int as gol,
       coalesce(o.kademe_override, o.kademe) as kademe,
       count(*) filter (where coalesce(o.kademe_override, o.kademe) = 'unlu' and (s ->> 'sira')::int <= 10)
           over (partition by t.anahtar) as ilk10_unlu_sayisi
from public.top10_kaynak_listeleri t
cross join lateral jsonb_array_elements(t.satirlar) with ordinality as e(s, n)
left join public.oyuncular o on o.id = (s ->> 'cevap_id')::uuid
where t.kod = 'K11'
order by t.anahtar, e.n;
