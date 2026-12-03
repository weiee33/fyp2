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

