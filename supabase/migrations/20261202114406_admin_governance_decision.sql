-- Keep the customer-governance forms on the versioned, audited decision path.
-- The shared admin_mutate endpoint also serves independently managed workflows.
create function public.admin_governance_decision(
  action_name text, record_id uuid, expected_version text, payload jsonb
) returns jsonb
language plpgsql security invoker set search_path = ''
as $$
begin
  if action_name is null or action_name not in (
    'user_status', 'provider_verify', 'certificate_verify', 'review_moderate'
  ) then
    raise exception 'Unknown governance decision' using errcode = '22023';
  end if;
  return private.admin_mutate(action_name, record_id, expected_version, payload);
end;
$$;

revoke all on function public.admin_governance_decision(text,uuid,text,jsonb) from public, anon;
grant execute on function public.admin_governance_decision(text,uuid,text,jsonb) to authenticated;
