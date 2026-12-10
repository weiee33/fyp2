create or replace function private.customer_booking_expiry_notice() returns trigger
language plpgsql security definer set search_path='' as $$
declare recipient uuid; heading text; detail text;
begin
 if (new.booking_status = 'Cancelled' and old.booking_status = 'Pending'
     and new.cancellation_reason = 'System auto-cancelled: Provider did not accept in time')
    or (new.booking_status::text = 'Expired' and old.booking_status = 'Pending') then
   heading := 'Provider did not confirm in time';
   detail := 'The appointment time passed before the provider confirmed your request.';
 elsif new.booking_status::text = 'Expired' then
   if new.cancellation_reason = 'Payment window ended' then
     -- The deadline worker emits one payment notice, including on retries.
     return new;
   elsif old.booking_status = 'In-Progress' or new.started_at is not null then
     heading := 'Service completion overdue';
     detail := 'Your booking expired before completion was recorded.';
   elsif old.booking_status in ('Confirmed','Cancelled') and exists (
     select 1 from public.payments where booking_id=new.booking_id and payment_status in ('Success','Refunded')) then
     heading := 'Provider did not start the service in time';
     detail := 'Your paid booking expired before the provider recorded a start. Open the booking for details.';
   else
     heading := 'Booking expired';
     detail := 'This appointment is no longer available.';
   end if;
 else return new;
 end if;
 select user_id into recipient from public.customer_profiles where customer_id=new.customer_id;
 if recipient is not null then perform private.customer_event(recipient,new.booking_id,'Booking Update',heading,detail); end if;
 return new;
end $$;

-- Repair the legacy automatic transition only when the payment and history
-- agree. Paid cancellations submitted through the customer RPC open a dispute.
update public.bookings b
set booking_status='Expired', cancelled_at=null
where b.booking_status='Cancelled' and b.started_at is null
  and b.accepted_at is not null and b.cancelled_at >= b.scheduled_datetime
  and b.cancellation_reason='System auto-cancelled: Provider did not start the job in time.'
  and exists (select from public.payments p where p.booking_id=b.booking_id and p.payment_status='Success')
  and not exists (select from public.booking_disputes d where d.booking_id=b.booking_id)
  and not exists (select from public.booking_status_history h where h.booking_id=b.booking_id and h.new_status in ('In-Progress','Completed'));

-- The existing minute job now releases the slot as well as sending its notice.
create or replace function private.notify_customer_payment_deadlines() returns void
language plpgsql security definer set search_path='' as $$
declare due uuid;
begin
 for due in
   select b.booking_id from public.bookings b
   where b.booking_status='Confirmed' and b.accepted_at is not null and b.started_at is null
     and coalesce(b.reservation_expires_at,b.accepted_at + interval '30 minutes') <= now()
     and not exists (select from public.payments p where p.booking_id=b.booking_id and p.payment_status in ('Success','Refunded'))
   order by b.booking_id for update of b skip locked
 loop
   -- Recheck after acquiring the same booking lock used by payment settlement.
   update public.bookings b set booking_status='Expired', cancellation_reason='Payment window ended'
   where b.booking_id=due and not exists (select from public.payments p
     where p.booking_id=due and p.payment_status in ('Success','Refunded'));
   if not found then continue; end if;
   insert into public.notifications(user_id,booking_id,notification_type,title,message,deep_link,event_key)
   select c.user_id,due,'Payment','Payment window ended',
     'The payment deadline passed without a verified payment. Choose a new appointment to book again.',
     'booking/'||due,'payment.window_ended'
   from public.bookings b join public.customer_profiles c using(customer_id) where b.booking_id=due
   on conflict (booking_id) where event_key='payment.window_ended' do nothing;
 end loop;
end $$;
create or replace function private.customer_delete_prepare(p_auth_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare uid uuid; cid uuid; prior private.customer_deletions%rowtype;
begin
 if p_auth_id is null then raise exception 'Sign in again' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_auth_id::text,719));
 select * into prior from private.customer_deletions where auth_user_id=p_auth_id;
 if found then return jsonb_build_object('prepared',true,'completed',prior.completed_at is not null); end if;
 select u.user_id,c.customer_id into uid,cid from public.users u join public.customer_profiles c using(user_id)
 join auth.users a on a.id=u.auth_user_id
 where u.auth_user_id=p_auth_id and u.role='customer' and u.is_active is true and a.email_confirmed_at is not null;
 if uid is null then raise exception 'An active verified customer account is required' using errcode='42501'; end if;
 -- Same customer lock used by booking creation; then lock bookings before examining payment state.
 perform 1 from public.customer_profiles where customer_id=cid for update;
 perform 1 from public.bookings where customer_id=cid order by booking_id for update;
 perform 1 from public.users where user_id=uid for update;
 -- Match the effective expiry shown in the customer app. A paid booking
 -- remains active until completed/cancelled, even after its appointment date.
 if exists(
  select 1 from public.bookings b where b.customer_id=cid and (
   b.booking_status='In-Progress' or
   (b.booking_status in ('Pending','Confirmed') and (
    exists(select 1 from public.payments p where p.booking_id=b.booking_id and p.payment_status in ('Success','Refunded'))
    or ((coalesce(b.reservation_expires_at,b.accepted_at + interval '30 minutes','infinity'::timestamptz)>now())
        and (b.scheduled_datetime is null or b.scheduled_datetime>now()))
   ))
  )
 ) then
  raise exception 'You still have active bookings. Complete or cancel them first. For past paid bookings, contact Help Centre.';
 end if;
 if exists(select 1 from public.booking_disputes d join public.bookings b using(booking_id)
           where b.customer_id=cid and d.status in ('Open','Under Review')
           and not coalesce(
             d.opened_by=uid
             and (b.booking_status::text in ('Cancelled','Expired') or
               (b.booking_status in ('Pending','Confirmed') and
                (coalesce(b.reservation_expires_at,b.accepted_at + interval '30 minutes')<=now() or b.scheduled_datetime<=now())))
             and not exists(select 1 from public.payments p where p.booking_id=b.booking_id
                            and p.payment_status in ('Pending','Success','Refunded'))
             and not exists(select 1 from private.checkout_attempts a where a.booking_id=b.booking_id
                            and a.state in ('Creating','Open','Paid')), false)) then
  raise exception 'A booking dispute is still open. Contact Help Centre to resolve it before deleting your account.';
 end if;
 -- Do not infer a gateway result from an elapsed local deadline: FPX can
 -- settle asynchronously. Only verified gateway outcomes clear this guard.
 if exists(select 1 from private.checkout_attempts a join public.bookings b using(booking_id)
           where b.customer_id=cid and a.state in ('Creating','Open'))
 or exists(select 1 from public.payments p join public.bookings b using(booking_id)
           where b.customer_id=cid and p.payment_status='Pending') then
  raise exception 'A payment is still being verified. Try again later, or contact Help Centre if it remains pending.';
 end if;
 if exists(select 1 from public.refund_requests r join public.payments p using(payment_id)
           join public.bookings b using(booking_id)
           where b.customer_id=cid and r.status in ('Requested','Processing')) then
  raise exception 'A refund is still pending. Wait for it to finish or contact Help Centre before deleting your account.';
 end if;
 insert into private.customer_deletions(auth_user_id,user_id) values(p_auth_id,uid);
 -- Detach before Auth deletion. Old JWTs immediately lose the application's active identity.
 update public.users set auth_user_id=null,email='deleted-'||uid::text||'@deleted.invalid',phone=null,password_hash=null,
 full_name='Deleted customer',profile_photo_url=null,is_active=false,email_verified=false,phone_verified=false,last_login_at=null where user_id=uid;
 update public.customer_profiles set default_address=null,location_coordinates=null,service_preferences='{}',bio=null,gender=null,birthday=null where customer_id=cid;
 delete from public.saved_addresses where customer_id=cid;
 delete from private.notification_outbox where recipient_user_id=uid;
 delete from public.notifications where user_id=uid;
 delete from public.otp_verifications where user_id=uid;
 update public.bookings set customer_address='Deleted customer',customer_coordinates=null,special_instructions=null where customer_id=cid;
 update public.reviews set review_comment=null,review_image_url=null where customer_id=cid;
 update public.chat_messages set body='[Message removed: account deleted]' where sender_id=uid;
 update public.chat_members set hidden=true,blocked=true where user_id=uid;
 return jsonb_build_object('prepared',true,'completed',false);
end $$;
