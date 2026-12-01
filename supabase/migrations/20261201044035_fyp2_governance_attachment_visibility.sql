-- The SQL dispatcher in a clean install already delegates to private.admin_mutate.
-- Some installations also dispatch shared payout actions from a PL/pgSQL body.
-- Retain those branches and delegate only the governance actions covered here.
do $migration$
declare
  target regprocedure := 'public.admin_mutate(text,uuid,text,jsonb)'::regprocedure;
  definition text := pg_get_functiondef(target);
  body text;
  lang text;
  routed text;
begin
  select p.prosrc, l.lanname into strict body, lang
    from pg_proc p join pg_language l on l.oid=p.prolang where p.oid=target;
  if lang='plpgsql' and position('-- Repository governance decisions' in body)=0 then
    routed := regexp_replace(body, '(^|\n)([[:blank:]]*begin)[[:blank:]]*\r?\n',
      E'\\1\\2\n' || $route$
    -- Repository governance decisions use the canonical actor and audit identity.
    if action_name in ('user_status','provider_verify','certificate_verify','review_moderate',
      'category_save','category_delete','dispute_open','dispute_resolve','booking_status','refund_request') then
      return private.admin_mutate(action_name,record_id,expected_version,payload);
    end if;
$route$, 'i');
    if routed=body then raise exception 'Cannot locate the administrator dispatcher body'; end if;
    execute replace(definition,body,routed);
  elsif lang not in ('sql','plpgsql') then
    raise exception 'Unexpected administrator dispatcher language';
  end if;
end
$migration$;

-- Only the authenticated RPC surface may dispatch administrative commands.
revoke execute on function public.admin_mutate(text,uuid,text,jsonb) from public,anon;
grant execute on function public.admin_mutate(text,uuid,text,jsonb) to authenticated;
revoke execute on function private.admin_actor(boolean),
  private.admin_notify(uuid,text,text,uuid) from public,anon,authenticated;

-- Restrictive policies also apply when an unrelated permissive read rule is broad.
create policy private_attachment_read_boundary on storage.objects as restrictive
for select to authenticated using (
  case bucket_id
    when 'chat-photos' then private.chat_photo_access(name,false)
    when 'support-photos' then private.support_photo_access(name,false)
      or private.provider_support_photo_access(name,false)
    else true
  end
);
create policy private_attachment_anonymous_boundary on storage.objects as restrictive
for select to anon using (bucket_id not in ('chat-photos','support-photos'));
