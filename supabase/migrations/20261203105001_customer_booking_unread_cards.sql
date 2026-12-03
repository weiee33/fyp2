create or replace function private.customer_bookings(p_limit integer default 20, p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  cid uuid := private.customer_viewer_id();
  uid uuid;
begin
  if p_limit is null or p_limit not between 1 and 50 or p_offset is null or p_offset not between 0 and 10000 then
    raise exception 'Invalid booking page';
  end if;
  select user_id into strict uid from public.customer_profiles where customer_id = cid;
  return coalesce((
    select jsonb_agg(private.customer_booking_json(b.booking_id, cid) ||
      jsonb_build_object('has_unread_update', exists (
        select 1 from public.notifications n
        where n.user_id = uid and n.booking_id = b.booking_id
          and not n.is_read and n.dismissed_at is null
      )) order by b.created_at desc, b.booking_id)
    from (
      select booking_id, created_at from public.bookings where customer_id = cid
      order by created_at desc, booking_id limit p_limit offset p_offset
    ) b
  ), '[]'::jsonb);
end;
$$;
