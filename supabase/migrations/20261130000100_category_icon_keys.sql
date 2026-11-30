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
