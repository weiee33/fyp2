-- Governance decisions call these helpers inside their owner-executed functions.
revoke execute on function private.admin_actor(boolean),
  private.admin_notify(uuid,text,text,uuid) from public, anon, authenticated;
