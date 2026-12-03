-- 051: Elle kademe düzeltmeleri: ünlü listesi önerileri (kademe_override)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz. Tekrar çalıştırılabilir.
--
-- SIRA: 1) PR #72 main'e birleşir  2) data_miner'da python kademeler.py çalışır  3) bu dosya çalışır.
-- Koşullar o anki kademeye bakar: kademeler.py'den önce çalıştırılırsa eski kademeye göre uygulanır.
--
-- Neden: kademe sıra sınırıyla belirlenir (ilk 500 ünlü, sonraki 1500 bilinen). Ortalama Türk futbolseverin tanıdığı
-- ama skoru düşük kalan oyuncular ünlüye çıkarılır, tanımadığı ama skoru yüksek kalanlar bilinene indirilir.
-- Uygulama ve gece işi coalesce(kademe_override, kademe) kullanır; kademeler.py kademe_override'a dokunmaz.
--
-- 1) unlu_liste_onerileri.csv'deki 113 öneri (YUKSELT: bilinen -> unlu, DUSUR: unlu -> bilinen). Öneriler eski
--    sıralamaya göre hazırlandığı için bir öneri sadece oyuncunun şu anki kademesi CSV'deki mevcut_kademe ile aynıysa
--    uygulanır. Değilse atlanır (ör. Pelé: kademeler.py'deki efsane kuralıyla zaten ünlü). Atlananlar en sonda listelenir.
-- 2) Her durumda ünlü (13): Michael Olise, Bebeto, Mario Kempes, Lefter Küçükandonyadis, Metin Oktay; efsane kuralıyla
--    sınırın altına düşen Johan Cruyff, Lamine Yamal, Rivaldo; K4 Galatasaray'dan Tanju Çolak, Arif Erdem, Ümit Karan;
--    K4 Fenerbahçe'den Aykut Kocaman, Semih Şentürk.
--
-- Erişim değişmez: kademe_override 017'den beri var, yeni kolon yok.
--
-- Kontrol (çalıştırdıktan sonra):
--   select kademe_override, count(*) from public.oyuncular group by kademe_override;   -> unlu / bilinen sayıları

begin;

drop table if exists pg_temp.kademe_onerileri;
create temp table kademe_onerileri (
    oyuncu_id uuid primary key,
    isim text not null,
    mevcut_kademe text not null,
    yeni_kademe text not null
);

insert into kademe_onerileri (oyuncu_id, isim, mevcut_kademe, yeni_kademe) values
    ('6c441ca0-e843-423b-aa5d-671a1a17db23', 'Pelé', 'bilinen', 'unlu'),
    ('f0170edb-3f1b-4ece-8d2c-c906a4b2d195', 'Eusébio', 'bilinen', 'unlu'),
    ('051e8d90-5fee-477f-aa88-d6aa90b89e6f', 'Lev Yashin', 'bilinen', 'unlu'),
    ('adae5f56-0c45-4dcb-8311-79a82d30f88d', 'George Best', 'bilinen', 'unlu'),
    ('7232a2b7-d75f-4a05-9741-7f754aeba1ca', 'Sir Bobby Charlton', 'bilinen', 'unlu'),
    ('8cc51792-c668-41be-b3c6-e0c1400f832a', 'Mané Garrincha', 'bilinen', 'unlu'),
    ('317d10e4-0eca-480b-88fc-07b1d9652619', 'Romário', 'bilinen', 'unlu'),
    ('e7bc91d0-ac8e-461c-b414-32f4e17bbf14', 'Zico', 'bilinen', 'unlu'),
    ('ca882928-17a6-4544-b31b-dafeefcc2c51', 'Dennis Bergkamp', 'bilinen', 'unlu'),
    ('63d97fa0-efb8-4a7e-b848-014a2473f31c', 'Cafu', 'bilinen', 'unlu'),
    ('ede7259e-1d44-4dab-9431-98079f87f66f', 'Gabriel Batistuta', 'bilinen', 'unlu'),
    ('d04634c9-6b22-4a72-899c-796e07dce598', 'Gheorghe Hagi', 'bilinen', 'unlu'),
    ('595ca8dd-f7ec-47a9-8b8d-e9ebee5d616a', 'Alex', 'bilinen', 'unlu'),
    ('d79b034c-6a38-4770-8e73-e0a3a8403ad7', 'Henrik Larsson', 'bilinen', 'unlu'),
    ('58f11f34-451e-4b49-8c25-f50f257d7253', 'Juan Román Riquelme', 'bilinen', 'unlu'),
    ('da60f944-3217-4149-a03d-76bc041b2147', 'Marcel Desailly', 'bilinen', 'unlu'),
    ('8a29b8f1-8a61-46cb-82b5-72dafa9f93b7', 'Gianfranco Zola', 'bilinen', 'unlu'),
    ('94090ccd-5df9-40ed-8a52-5f41a86eb56f', 'Kenny Dalglish', 'bilinen', 'unlu'),
    ('e38dab28-20c0-4a91-8f4d-bc694cf11b41', 'Kevin Keegan', 'bilinen', 'unlu'),
    ('ea3f16b2-ab89-4d31-bb5a-dbcefe375360', 'Bobby Moore', 'bilinen', 'unlu'),
    ('9b1c33cb-7d34-4a27-bfc0-56d7f59659d8', 'Gordon Banks', 'bilinen', 'unlu'),
    ('4fde395a-5ff1-48b2-ad59-87b8e13451c8', 'Sócrates', 'bilinen', 'unlu'),
    ('650620bb-d191-4250-b570-ada22a16ad70', 'Víctor Valdés', 'bilinen', 'unlu'),
    ('ebb051e7-f115-492a-b61d-2b388bfa15de', 'Dida', 'bilinen', 'unlu'),
    ('30f88d73-512c-4fc8-a858-3222c8a9e503', 'Nwankwo Kanu', 'bilinen', 'unlu'),
    ('85083a75-0f20-44a0-b46d-72f6f57615af', 'Ji-sung Park', 'bilinen', 'unlu'),
    ('1bb3b800-93bd-47e4-95a1-d8ff3494a94d', 'Andrey Arshavin', 'bilinen', 'unlu'),
    ('7566f449-0adc-48d1-a6fd-439f8d26e7f7', 'Marco Materazzi', 'bilinen', 'unlu'),
    ('2c401ba7-bd41-4d2c-a0da-abda601f6faf', 'Ole Gunnar Solskjaer', 'bilinen', 'unlu'),
    ('9c362fb4-7d66-4d6b-9924-7835f5f726ab', 'Juninho Pernambucano', 'bilinen', 'unlu'),
    ('0635b120-e1ba-4252-9169-934b7620f37d', 'Diego Milito', 'bilinen', 'unlu'),
    ('084b4769-b13d-4db7-9f94-50c0fd081097', 'Alexandre Pato', 'bilinen', 'unlu'),
    ('5be7fc41-c621-4371-99bf-25e5b0b48e1c', 'Hulk', 'bilinen', 'unlu'),
    ('bd2109be-036e-4090-8ea7-fec6977c399c', 'Pep Guardiola', 'bilinen', 'unlu'),
    ('ea801888-d38d-4a49-b54a-5bd2f21d4c94', 'Cole Palmer', 'bilinen', 'unlu'),
    ('ada02c83-45d1-44f9-b469-d5fd4828f417', 'Arda Güler', 'bilinen', 'unlu'),
    ('0c17ee32-0ae5-4a2e-b605-11767c6801f6', 'Kenan Yıldız', 'bilinen', 'unlu'),
    ('fdbe6ace-4837-43cc-a68f-fd0cd5c10e13', 'Gavi', 'bilinen', 'unlu'),
    ('174e8b79-250d-4f0f-8299-6db60808dcd8', 'William Saliba', 'bilinen', 'unlu'),
    ('a4936eb2-f494-40cc-b050-cad5560213e0', 'Josko Gvardiol', 'bilinen', 'unlu'),
    ('b3a7f04d-8214-4791-8bb5-b7fe1895e2c1', 'Nico Williams', 'bilinen', 'unlu'),
    ('c43daaf1-9872-42af-971b-681064e8d4ff', 'Viktor Gyökeres', 'bilinen', 'unlu'),
    ('8a58407c-8a54-408f-b13e-9c0f94a65ee2', 'Alphonso Davies', 'bilinen', 'unlu'),
    ('38a470fc-bb2f-42e2-9574-69dfc33fd4ba', 'Cristian Romero', 'bilinen', 'unlu'),
    ('5f940d3c-c035-4d1f-afe2-810ea2d354ef', 'Ibrahima Konaté', 'bilinen', 'unlu'),
    ('f1340d70-69fb-429f-beff-6aa3741baa17', 'Alexandre Lacazette', 'bilinen', 'unlu'),
    ('b3b83e5d-072a-4c06-b090-1e8217c13ba3', 'Fred', 'bilinen', 'unlu'),
    ('e5ee70c2-7258-4ab1-8181-dc70a62f3ce4', 'Tuncay Şanlı', 'bilinen', 'unlu'),
    ('15af0e25-e665-4936-bba4-074c13ed4be6', 'Selçuk İnan', 'bilinen', 'unlu'),
    ('8b1b34c2-6a20-4e35-b5db-d1c8a6c9d546', 'Alpay Özalan', 'bilinen', 'unlu'),
    ('3e8b2ddf-2c5c-4399-a9c2-845bc81fa4ca', 'Tugay Kerimoğlu', 'bilinen', 'unlu'),
    ('1082f037-bb6f-4808-9e6c-0baa669afcee', 'Sergen Yalçın', 'bilinen', 'unlu'),
    ('a97ba320-428e-432d-b796-140773cb243c', 'Hasan Şaş', 'bilinen', 'unlu'),
    ('b22b3529-85b1-4ad4-9a76-e4e6c0f12489', 'Kerem Aktürkoğlu', 'bilinen', 'unlu'),
    ('011d99b1-5295-4544-b71e-7417830682d8', 'Barış Alper Yılmaz', 'bilinen', 'unlu'),
    ('a578e239-082d-436d-8a7e-a347719acd7a', 'Uğurcan Çakır', 'bilinen', 'unlu'),
    ('51a4049f-c41b-458f-8fcf-a3791ca0d0a2', 'Ferdi Kadıoğlu', 'bilinen', 'unlu'),
    ('c42f2b5a-ad7a-43ad-875f-305ad4bc46a0', 'Merih Demiral', 'bilinen', 'unlu'),
    ('bf520748-bca1-43f5-89ef-83daf4b17f39', 'Mario Lemina', 'unlu', 'bilinen'),
    ('38774ddb-cf52-46e5-866b-5c5bc7eae800', 'Lorik Cana', 'unlu', 'bilinen'),
    ('6da6db7a-df12-4006-9586-ca472391570d', 'Wout Weghorst', 'unlu', 'bilinen'),
    ('9c95af79-bd31-4f83-8d34-97e63a55e15f', 'Eljif Elmas', 'unlu', 'bilinen'),
    ('043a40a3-3605-4283-bf13-2de02165988c', 'Younès Belhanda', 'unlu', 'bilinen'),
    ('0200b660-279b-4fa4-beb4-eba605ba9184', 'Stefan Savić', 'unlu', 'bilinen'),
    ('8d5e8bca-5c6a-40c1-aa51-85922cf3934f', 'Davinson Sánchez', 'unlu', 'bilinen'),
    ('360a41dd-5a5a-499e-a22a-eccb9b948a08', 'Wilfred Ndidi', 'unlu', 'bilinen'),
    ('8239a697-bd25-4bbb-b43a-040943d49a17', 'Kelechi Iheanacho', 'unlu', 'bilinen'),
    ('48664a48-3be4-40df-a4b3-d27259d289da', 'Joseph Yobo', 'unlu', 'bilinen'),
    ('69f86f92-3efb-4eb6-b09a-161d273ba01c', 'Filip Kostic', 'unlu', 'bilinen'),
    ('9a2f5737-b05b-410f-9820-74877051dcba', 'Ademola Lookman', 'unlu', 'bilinen'),
    ('94f825b0-ffbb-48de-9e2c-dc37d3788e3c', 'Jonathan David', 'unlu', 'bilinen'),
    ('ffd3888f-fea2-4674-8a35-74ea17e61666', 'Sofiane Feghouli', 'unlu', 'bilinen'),
    ('6b28063f-c47e-411f-a528-4a90589ad27e', 'Gary Medel', 'unlu', 'bilinen'),
    ('46547d05-49c2-4663-b608-66e501af2e64', 'Alex Iwobi', 'unlu', 'bilinen'),
    ('eda0b293-bcbd-4fbc-83a3-eeee6251b1b1', 'Eric Dier', 'unlu', 'bilinen'),
    ('eabfb615-0c69-4201-ab22-9a77d904062b', 'Ismaïla Sarr', 'unlu', 'bilinen'),
    ('8bf04e7e-6b72-433f-9643-4e024e615550', 'Idrissa Gueye', 'unlu', 'bilinen'),
    ('d44fff29-e9a5-4994-8530-3c2d09caab63', 'Seydou Keita', 'unlu', 'bilinen'),
    ('58592abd-6157-4d09-b10c-5aad7e090365', 'Gylfi Sigurdsson', 'unlu', 'bilinen'),
    ('34959f72-9c48-4df1-ae7a-a30bcb747850', 'Marcel Sabitzer', 'unlu', 'bilinen'),
    ('f9159572-9b73-4ef7-824f-90b6e550f015', 'Ricardo Rodríguez', 'unlu', 'bilinen'),
    ('8201e438-6ac9-423f-83b0-83d4d251f529', 'Manuel Akanji', 'unlu', 'bilinen'),
    ('c9bbb59c-9473-4fa2-b774-dc2696f6c085', 'Nathan Aké', 'unlu', 'bilinen'),
    ('391757e7-28a2-40f2-923b-1fb37c7d69eb', 'Denzel Dumfries', 'unlu', 'bilinen'),
    ('952cde2d-d914-47df-8d02-8d285733695f', 'Thomas Meunier', 'unlu', 'bilinen'),
    ('ee4d23dd-2bb7-4a28-9ec2-7f9066455304', 'Piotr Zieliński', 'unlu', 'bilinen'),
    ('90616973-41a3-43b8-8318-501364df68db', 'Nicolas Pépé', 'unlu', 'bilinen'),
    ('601de07b-6c70-4d12-aded-8f5c620a16c6', 'Mikel Merino', 'unlu', 'bilinen'),
    ('f3f27bc2-6bb4-4128-a4aa-4f22e1d34602', 'Fabián Ruiz', 'unlu', 'bilinen'),
    ('b207e3a9-f102-4dc4-896e-c967d34f6065', 'Unai Simón', 'unlu', 'bilinen'),
    ('146dd2a7-d5d9-4d00-9030-d157d26b2e1d', 'Mikel Oyarzabal', 'unlu', 'bilinen'),
    ('fb6fc9b6-7afd-412d-adea-e741b011c8e9', 'Nélson Semedo', 'unlu', 'bilinen'),
    ('23e4796c-e103-450a-8519-c15cbc269a37', 'André Ayew', 'unlu', 'bilinen'),
    ('019a3a47-da4d-48e1-a5cf-ac19c6dc1d73', 'Eric-Maxim Choupo-Moting', 'unlu', 'bilinen'),
    ('c6ec622f-8c17-402f-8daa-04cb74cc99f1', 'Jonathan Tah', 'unlu', 'bilinen'),
    ('a84b8b7d-486d-4890-b120-4b34179af3e1', 'Victor Lindelöf', 'unlu', 'bilinen'),
    ('d3374e7c-5284-4a3d-97ad-cbc7c67776a0', 'Franck Kessié', 'unlu', 'bilinen'),
    ('59ad47e8-3feb-40d1-ada6-82a58331e90d', 'Raphaël Guerreiro', 'unlu', 'bilinen'),
    ('ece68402-c33c-4994-a62a-e5c56e4a33f1', 'Bruno Alves', 'unlu', 'bilinen'),
    ('1064bf3a-4396-4141-986a-1f232671c506', 'Lucas Digne', 'unlu', 'bilinen'),
    ('ee50732e-b2d1-4d58-bee4-405201f374c6', 'Pierre-Emile Højbjerg', 'unlu', 'bilinen'),
    ('145434c5-35f1-4261-8d97-973cb9eb0ed5', 'Leandro Trossard', 'unlu', 'bilinen'),
    ('2d418796-dbf5-45cd-b576-bca490e5613c', 'Alexander Sørloth', 'unlu', 'bilinen'),
    ('777624f3-23a7-4798-b102-76b1648d2b3f', 'Andrej Kramaric', 'unlu', 'bilinen'),
    ('ed76825c-5c67-4706-ad15-707d605e5526', 'Simon Kjaer', 'unlu', 'bilinen'),
    ('c340c378-bd62-491f-9aa7-c7f51e4f218f', 'Gökhan Inler', 'unlu', 'bilinen'),
    ('376dc9dc-203c-4beb-9d3e-b27a0458afe0', 'Antonio Valencia', 'unlu', 'bilinen'),
    ('e23f4a63-5afd-472d-b39f-cd6a54cfce9d', 'Salomon Kalou', 'unlu', 'bilinen'),
    ('6d1ae4aa-5d4c-4dc5-9653-a970814142ce', 'Damien Duff', 'unlu', 'bilinen'),
    ('5a5eb1a9-b035-4b05-9583-34625975bdf7', 'Raúl Albiol', 'unlu', 'bilinen'),
    ('da4bdae3-8561-4cd0-81ca-29df15ef311f', 'Tim Howard', 'unlu', 'bilinen'),
    ('49b38dae-abb3-447a-af44-95f4aa91f79d', 'Marko Arnautovic', 'unlu', 'bilinen'),
    ('8ff85612-dd16-4c70-bca0-93a1151939c9', 'Marcelo Brozovic', 'unlu', 'bilinen');

-- 1) Öneriler: şu anki kademe CSV'deki gibiyse
update public.oyuncular o
set kademe_override = k.yeni_kademe
from kademe_onerileri k
where o.id = k.oyuncu_id
  and o.kademe = k.mevcut_kademe;

-- 2) Her durumda ünlü (Transfermarkt kimliğiyle)
update public.oyuncular
set kademe_override = 'unlu'
where transfermarkt_id in (
    '566723',   -- Michael Olise
    '26541',    -- Bebeto
    '37264',    -- Mario Kempes
    '137057',   -- Lefter Küçükandonyadis
    '91924',    -- Metin Oktay
    -- Efsane kuralıyla ünlü sınırının altına düşenler
    '8021',     -- Johan Cruyff
    '937958',   -- Lamine Yamal
    '3372',     -- Rivaldo
    -- K4 Galatasaray (kulüp tarihinin golcüleri)
    '90976',    -- Tanju Çolak
    '3377',     -- Arif Erdem
    '3378',     -- Ümit Karan
    -- K4 Fenerbahçe (Alex CSV'den yükseliyor)
    '92225',    -- Aykut Kocaman
    '7043'      -- Semih Şentürk
);

commit;

-- Atlanan öneriler: kademesi CSV'deki mevcut_kademe'den farklı olanlar (SQL Editor bu sonucu gösterir)
select k.isim, k.mevcut_kademe as csv_kademe, o.kademe as simdiki_kademe, k.yeni_kademe as oneri
from kademe_onerileri k
left join public.oyuncular o on o.id = k.oyuncu_id
where o.kademe is distinct from k.mevcut_kademe
order by k.isim;
