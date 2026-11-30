create or replace function private.customer_provider_directory()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare uid uuid := private.customer_viewer_user_id(); preferences text[];
 today date := (now() at time zone 'Asia/Kuala_Lumpur')::date;
 can_book boolean;
begin
 if uid is null then
   raise exception 'A verified customer account is required' using errcode='42501';
 end if;
 select is_active into can_book from public.users where user_id=uid;
 select coalesce(array_agg(name order by first_position),'{}') into preferences
 from (
   select lower(btrim(pref.name)) as name, min(pref.position) as first_position
   from public.customer_profiles cp,
        unnest(cp.service_preferences) with ordinality as pref(name,position)
   where cp.user_id=uid and exists (
     select 1 from public.service_categories sc
     where sc.is_active is true and lower(btrim(sc.category_name))=lower(btrim(pref.name))
   ) group by lower(btrim(pref.name))
 ) active_preferences;
 return coalesce((select jsonb_agg(to_jsonb(entry) - 'preference_rank' order by
   entry.has_slots desc,entry.overall_rating desc nulls last,
   entry.preference_rank,entry.provider_id) from (
   select p.provider_id,p.business_name,p.overall_rating,p.total_reviews,
     u.profile_photo_url as image_url,true as is_verified,
     s.service_name,s.base_price,s.pricing_type,s.category_name,s.preference_rank,s.has_slots,
     'Verified provider'::text as match_tag,
     (select count(*) from public.bookings b where b.provider_id=p.provider_id
       and b.booking_status='Completed') as total_jobs
   from public.provider_profiles p join public.users u using(user_id)
   join lateral (
     select sv.service_name,sv.base_price,sv.pricing_type,sc.category_name,
       case when can_book then exists (
         select 1 from generate_series(0,6) as day_offset
         where jsonb_array_length(private.customer_booking_slots(sv.service_id,today+day_offset))>0
       ) else false end as has_slots,
       coalesce(array_position(preferences,lower(btrim(sc.category_name))),1) as preference_rank
     from public.services sv join public.service_categories sc using(category_id)
     where sv.provider_id=p.provider_id and sv.is_active is true
       and sv.availability_status is true and sc.is_active is true
       and (cardinality(preferences)=0 or lower(btrim(sc.category_name))=any(preferences))
     order by has_slots desc,preference_rank,sv.base_price,sv.service_id limit 1
   ) s on true
   where p.verification_status='Verified' and u.is_active is true
   order by s.has_slots desc,p.overall_rating desc nulls last,
     s.preference_rank,p.provider_id limit 5
 ) entry),'[]'::jsonb);
end $$;
-- Replacing functions preserves the existing invoker wrappers and grants.
notify pgrst,'reload schema';
