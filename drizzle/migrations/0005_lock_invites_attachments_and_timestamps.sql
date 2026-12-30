CREATE TABLE public.server_invite_codes (
  server_id uuid PRIMARY KEY REFERENCES public.servers(id) ON DELETE CASCADE,
  invite_code text NOT NULL UNIQUE DEFAULT encode(extensions.gen_random_bytes(6), 'hex'),
  created_at timestamp with time zone NOT NULL DEFAULT now()
);

GRANT SELECT ON public.server_invite_codes TO authenticated;
GRANT ALL ON public.server_invite_codes TO service_role;

ALTER TABLE public.server_invite_codes ENABLE ROW LEVEL SECURITY;

CREATE POLICY "owners read invite codes"
ON public.server_invite_codes
FOR SELECT
TO authenticated
USING (private.is_owner(server_id, (select auth.uid())));

INSERT INTO public.server_invite_codes (server_id, invite_code)
SELECT id, invite_code
FROM public.servers
ON CONFLICT (server_id) DO NOTHING;

-- The old column remains for backwards compatibility, but its values are no
-- longer usable invite codes. Existing links keep working through the new table.
UPDATE public.servers
SET invite_code = encode(extensions.gen_random_bytes(12), 'hex');

COMMENT ON COLUMN public.servers.invite_code IS
  'DEPRECATED: usable invite codes are stored in server_invite_codes and are owner-only.';

CREATE OR REPLACE FUNCTION private.create_server(_name text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
declare _id uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  insert into public.servers (name, owner_id) values (_name, auth.uid()) returning id into _id;
  insert into public.server_invite_codes (server_id) values (_id);
  insert into public.server_members (server_id, user_id, role) values (_id, auth.uid(), 'owner');
  insert into public.channels (server_id, name) values (_id, 'general');
  return _id;
end;
$function$;

CREATE OR REPLACE FUNCTION private.join_server_by_code(_code text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
declare _server uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  select server_id into _server from public.server_invite_codes where invite_code = _code;
  if _server is null then raise exception 'Invalid invite code'; end if;
  if private.is_banned(_server, auth.uid()) then raise exception 'You are banned from this server'; end if;
  insert into public.server_members (server_id, user_id, role)
  values (_server, auth.uid(), 'member')
  on conflict (server_id, user_id) do nothing;
  update public.server_invites set status = 'accepted' where server_id = _server and invitee_id = auth.uid();
  return _server;
end;
$function$;

CREATE OR REPLACE FUNCTION private.server_name_by_code(_code text)
RETURNS text
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  select s.name
  from public.servers s
  join public.server_invite_codes ic on ic.server_id = s.id
  where ic.invite_code = _code;
$function$;

CREATE OR REPLACE FUNCTION private.accept_server_invite(_invite_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
declare _server uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  select server_id into _server
  from public.server_invites
  where id = _invite_id
    and invitee_id = auth.uid()
    and status = 'pending';
  if _server is null then raise exception 'This invitation is not available'; end if;
  if private.is_banned(_server, auth.uid()) then raise exception 'You are banned from this server'; end if;
  insert into public.server_members (server_id, user_id, role)
  values (_server, auth.uid(), 'member')
  on conflict (server_id, user_id) do nothing;
  update public.server_invites
  set status = 'accepted'
  where id = _invite_id and invitee_id = auth.uid() and status = 'pending';
  return _server;
end;
$function$;

CREATE OR REPLACE FUNCTION public.accept_server_invite(_invite_id uuid)
RETURNS uuid
LANGUAGE sql
SET search_path TO 'public'
AS $function$
  select private.accept_server_invite(_invite_id);
$function$;

REVOKE EXECUTE ON FUNCTION public.accept_server_invite(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_server_invite(uuid) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION private.accept_server_invite(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.accept_server_invite(uuid) TO authenticated, service_role;

DROP POLICY "see own invites" ON public.server_invites;
CREATE POLICY "see own invites"
ON public.server_invites
FOR SELECT
TO authenticated
USING (invitee_id = (select auth.uid()));

-- Membership is created only by the checked invite/join functions above.
DROP POLICY "join self" ON public.server_members;

CREATE OR REPLACE FUNCTION private.stamp_created_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'public'
AS $function$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.created_at := now();
  ELSE
    NEW.created_at := OLD.created_at;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER messages_stamp_created_at
BEFORE INSERT ON public.messages
FOR EACH ROW
EXECUTE FUNCTION private.stamp_created_at();

CREATE TRIGGER member_reports_stamp_created_at
BEFORE INSERT ON public.member_reports
FOR EACH ROW
EXECUTE FUNCTION private.stamp_created_at();

CREATE OR REPLACE FUNCTION public.scrub_user_messages(_server_id uuid, _user_id uuid)
RETURNS void
LANGUAGE sql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  UPDATE public.messages m
  SET content = '[message removed]',
      is_removed = true,
      attachment_url = null,
      attachment_type = null,
      attachment_name = null,
      attachment_size = null
  FROM public.channels c
  WHERE m.channel_id = c.id
    AND c.server_id = _server_id
    AND m.user_id = _user_id
    AND m.is_removed = false;
$function$;

UPDATE public.messages
SET attachment_url = null,
    attachment_type = null,
    attachment_name = null,
    attachment_size = null
WHERE is_removed = true
  AND (attachment_url IS NOT NULL
       OR attachment_type IS NOT NULL
       OR attachment_name IS NOT NULL
       OR attachment_size IS NOT NULL);

DROP POLICY "members read chat uploads" ON storage.objects;
CREATE POLICY "members read live chat uploads"
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'chat-uploads'
  AND private.is_member(
    private.channel_server(((storage.foldername(name))[1])::uuid),
    (select auth.uid())
  )
  AND EXISTS (
    SELECT 1
    FROM public.messages m
    WHERE m.attachment_url = storage.objects.name
      AND m.channel_id::text = (storage.foldername(storage.objects.name))[1]
      AND m.user_id::text = (storage.foldername(storage.objects.name))[2]
      AND m.is_removed = false
  )
);
