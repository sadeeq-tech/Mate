alter table items drop constraint items_kind_check;
alter table items add constraint items_kind_check check(kind in('post','story','rating','hostel','roommate','material','question','room','reply','news'));
alter table items add constraint rating_ok check(kind<>'rating' or (price between 1 and 5 and price is not null));
create unique index one_rating on items(user_id,place) where kind='rating';
update storage.buckets set allowed_mime_types=array['image/jpeg','image/png','image/webp','application/pdf','audio/mpeg','audio/mp4','audio/webm','audio/ogg','audio/aac','audio/amr','audio/3gpp','audio/wav','audio/x-m4a'] where id='media';
