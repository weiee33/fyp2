create or replace function private.provider_booking_progress(p_booking_id uuid,p_status text) returns void language plpgsql security definer set search_path='' as $$
declare pid uuid; b public.bookings%rowtype; recipient uuid;
begin
 select p.provider_id into pid from public.provider_profiles p join public.users u using(user_id)
 where u.auth_user_id=auth.uid() and u.role='provider' and u.is_active is true and p.verification_status='Verified';
 if pid is null then raise exception 'An active verified provider account is required' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(pid::text,0));
 select * into b from public.bookings where booking_id=p_booking_id and provider_id=pid for update;
 if not found then raise exception 'Booking not found' using errcode='42501'; end if;
 if p_status is null or not ((b.booking_status='Confirmed' and p_status='In-Progress') or (b.booking_status='In-Progress' and p_status='Completed')) then raise exception 'Invalid service progress transition'; end if;
 if not exists(select 1 from public.payments where booking_id=p_booking_id and payment_status='Success') then raise exception 'Customer payment must succeed before service starts'; end if;
 if p_status='In-Progress' and b.scheduled_datetime>now()+interval '1 hour' then raise exception 'This service is not scheduled to start yet'; end if;
 perform set_config('app.action_reason','Provider marked the service '||p_status,true);
 update public.bookings set booking_status=p_status::public.booking_status,started_at=case when p_status='In-Progress' then now() else started_at end,
 completed_at=case when p_status='Completed' then now() else completed_at end where booking_id=p_booking_id;
 select user_id into recipient from public.customer_profiles where customer_id=b.customer_id;
 perform private.customer_event(recipient,p_booking_id,'Booking Update','Service '||p_status,case when p_status='Completed' then 'The provider marked your service completed. You can now leave a verified review or raise a dispute.' else 'The provider has started your service.' end);
end $$;
