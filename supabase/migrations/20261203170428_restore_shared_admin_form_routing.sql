-- The installed category writer stores its brand colour alongside the icon.
alter table public.service_categories add column if not exists color_code text default '#ea580c';

-- Preserve all installed governance decisions and extend only the icon guard.
do $$
declare
 body text := pg_get_functiondef('private.admin_mutate(text,uuid,text,jsonb)'::regprocedure);
 guard text := 'if payload ? ''icon_url'' and payload->>''icon_url'' not like';
begin
 if strpos(body,guard)=0 then raise exception 'Category icon validation guard missing'; end if;
 execute replace(body,guard,
   'if payload ? ''icon_url'' and coalesce(payload->>''icon_url'','''') <> ''''
    and payload->>''icon_url'' !~ ''^Icons[.][a-z][a-z0-9_]{0,60}$''
    and payload->>''icon_url'' not like');
end $$;

-- The public PHP form also uses these versioned operations. Retain the installed payout branches.
do $migration$
declare
  target regprocedure := 'public.admin_mutate(text,uuid,text,jsonb)'::regprocedure;
  definition text := pg_get_functiondef(target);
  body text;
  lang text;
  guard text := 'if action_name in (''user_status'',''provider_verify'',''certificate_verify'',''review_moderate'') then';
begin
  select p.prosrc,l.lanname into strict body,lang from pg_proc p join pg_language l on l.oid=p.prolang where p.oid=target;
  if lang='plpgsql' then
    if position(guard in body)=0 then raise exception 'Expected governance dispatcher before expanding routing'; end if;
    execute replace(definition,guard,
      'if action_name in (''user_status'',''provider_verify'',''certificate_verify'',''review_moderate'',''category_save'',''category_delete'',''booking_status'',''dispute_open'',''dispute_resolve'',''refund_request'') then');
  elsif lang<>'sql' then
    raise exception 'Unexpected administrator dispatcher language';
  end if;
end
$migration$;
