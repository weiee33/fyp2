create or replace function private.queue_customer_push() returns trigger
language plpgsql security definer set search_path='' as $$
declare deadline timestamptz:=now()+interval '6 hours';
begin
 if new.event_key is distinct from 'support.response' and
    (new.booking_id is null or new.title not in (
      'Booking requested','Your slot was accepted','Booking declined','Booking cancelled','Booking Cancelled',
      'Payment verified','FPX payment verified','Payment received; review required','Service Completed',
      'Service In-Progress','Refund update','Booking expired','Payment window ended',
      'Provider did not confirm in time','Provider did not start the service in time','Service completion overdue',
      'Technician dispatched','Technician arrived','Technician on the way')) then return new; end if;
 if not exists(select 1 from public.users where user_id=new.user_id and role='customer' and is_active) then return new; end if;
 if new.title='Your slot was accepted' then
  select least(deadline,reservation_expires_at) into deadline from public.bookings where booking_id=new.booking_id;
 end if;
 if deadline is null or deadline<=now() then return new; end if;
 insert into private.delivery_outbox(kind,dedupe_key,device_id,notification_id,payload,expires_at)
 select 'push',new.notification_id::text||':'||d.id::text,d.id,new.notification_id,
 jsonb_build_object('title',case when new.event_key='support.response' then 'Support response'
   when new.title='Refund update' then case new.message
    when 'Your refund has been confirmed by Stripe. Check Help Centre for the amount and reference. Your bank may take additional time to credit it.' then 'Refund confirmed'
    when 'Your refund could not be completed. Contact support in Help Centre.' then 'Refund failed'
    when 'Your refund was cancelled. Contact support in Help Centre.' then 'Refund cancelled'
    when 'Your refund is being processed. Follow its progress in Help Centre.' then 'Refund processing'
    else 'Refund update' end else new.title end,'language',d.language,'booking_id',new.booking_id),deadline
 from private.push_devices d join auth.sessions s on s.id=d.session_id
 where d.user_id=new.user_id and d.updated_at>now()-interval '60 days'
 and (s.not_after is null or s.not_after>now()) on conflict(dedupe_key) do nothing;
 return new;
end $$;

-- Observe the provider scheduler's final state. Provider transitions are owned by its existing jobs.
create function private.customer_booking_expiry_notice() returns trigger
language plpgsql security definer set search_path='' as $$
declare recipient uuid; heading text; detail text;
begin
 if (new.booking_status = 'Cancelled' and old.booking_status = 'Pending'
     and new.cancellation_reason = 'System auto-cancelled: Provider did not accept in time')
    or (new.booking_status::text = 'Expired' and old.booking_status = 'Pending') then
   heading := 'Provider did not confirm in time';
   detail := 'The appointment time passed before the provider confirmed your request.';
 elsif new.booking_status::text = 'Expired' then
   if old.booking_status = 'In-Progress' or new.started_at is not null then
     heading := 'Service completion overdue';
     detail := 'Your booking expired before completion was recorded.';
   elsif old.booking_status = 'Confirmed' and exists (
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
revoke all on function private.customer_booking_expiry_notice() from public,anon,authenticated;
create trigger customer_booking_expiry_notice after update of booking_status on public.bookings
for each row when (old.booking_status is distinct from new.booking_status and new.booking_status::text in ('Cancelled','Expired'))
execute function private.customer_booking_expiry_notice();

create function private.customer_support_response_notice() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if nullif(trim(new.resolution),'') is not null and exists
    (select 1 from public.users where user_id=new.opened_by and role='customer') then
   insert into public.notifications(user_id,booking_id,notification_type,title,message,deep_link,event_key)
   values(new.opened_by,new.booking_id,'System','Support response',
     'An administrator replied to your support request. Open it to read the response.',
     'support/'||new.dispute_id,'support.response');
 end if;
 return new;
end $$;
revoke all on function private.customer_support_response_notice() from public,anon,authenticated;
create trigger customer_support_response_notice after update of resolution,status on public.booking_disputes
for each row when (old.resolution is distinct from new.resolution or old.status is distinct from new.status)
execute function private.customer_support_response_notice();

-- A deadline can pass without a booking update. The unique event survives repeat scheduler ticks.
create unique index customer_payment_deadline_once on public.notifications(booking_id)
where event_key='payment.window_ended';
create function private.notify_customer_payment_deadlines() returns void
language sql security definer set search_path='' as $$
 insert into public.notifications(user_id,booking_id,notification_type,title,message,deep_link,event_key)
 select c.user_id,b.booking_id,'Payment','Payment window ended',
   'The payment deadline passed without a verified payment. Choose a new appointment to book again.',
   'booking/'||b.booking_id,'payment.window_ended'
 from public.bookings b join public.customer_profiles c using(customer_id)
 where b.booking_status='Confirmed' and b.accepted_at is not null
   and b.reservation_expires_at between now()-interval '6 hours' and now()
   and not exists(select 1 from public.payments p where p.booking_id=b.booking_id and p.payment_status in ('Success','Refunded'))
   and not exists(select 1 from public.notifications n where n.booking_id=b.booking_id and n.event_key='payment.window_ended')
 on conflict (booking_id) where event_key='payment.window_ended' do nothing
$$;
revoke all on function private.notify_customer_payment_deadlines() from public,anon,authenticated;
select cron.schedule('customer-payment-deadline-notices','* * * * *','select private.notify_customer_payment_deadlines()');
