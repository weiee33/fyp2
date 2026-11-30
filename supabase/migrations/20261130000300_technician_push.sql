create or replace function private.queue_customer_push() returns trigger
language plpgsql security definer set search_path='' as $$
declare deadline timestamptz:=now()+interval '6 hours';
begin
 if new.booking_id is null or new.title not in ('Booking requested','Your slot was accepted','Booking declined','Booking cancelled','Payment verified','FPX payment verified','Payment received; review required','Service Completed','Technician dispatched','Technician arrived') then return new; end if;
 if not exists(select 1 from public.users where user_id=new.user_id and role='customer' and is_active) then return new; end if;
 if new.title='Your slot was accepted' then
  select least(deadline,reservation_expires_at) into deadline from public.bookings where booking_id=new.booking_id;
 end if;
 if deadline is null or deadline<=now() then return new; end if;
 insert into private.delivery_outbox(kind,dedupe_key,device_id,notification_id,payload,expires_at)
 select 'push',new.notification_id::text||':'||d.id::text,d.id,new.notification_id,
 jsonb_build_object('title',new.title,'language',d.language,'booking_id',new.booking_id),deadline
 from private.push_devices d join auth.sessions s on s.id=d.session_id
 where d.user_id=new.user_id and d.updated_at>now()-interval '60 days'
 and (s.not_after is null or s.not_after>now()) on conflict(dedupe_key) do nothing;
 return new;
end $$;

