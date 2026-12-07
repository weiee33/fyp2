-- Keep the shared dispatcher’s non-governance branches, including category and payout handling.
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
  if lang='plpgsql' and position('-- Canonical customer governance' in body)=0 then
    routed := regexp_replace(body, '(^|\n)([[:blank:]]*begin)[[:blank:]]*\r?\n',
      E'\\1\\2\n' || $route$
    -- Canonical customer governance uses the application actor, MFA, and optimistic locking.
    if action_name in ('user_status','provider_verify','certificate_verify','review_moderate') then
      return private.admin_mutate(action_name,record_id,expected_version,payload);
    end if;
$route$, 'i');
    if routed=body then raise exception 'Cannot identify administrator dispatcher entry'; end if;
    execute replace(definition, body, routed);
  elsif lang not in ('sql','plpgsql') then
    raise exception 'Unexpected administrator dispatcher language';
  end if;
end
$migration$;
