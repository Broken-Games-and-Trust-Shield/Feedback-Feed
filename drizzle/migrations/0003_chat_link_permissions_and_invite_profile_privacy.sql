ALTER TABLE public.server_members ADD COLUMN can_post_links boolean;
COMMENT ON COLUMN public.server_members.can_post_links IS 'NULL uses role default; only server owner may change. Owner always permitted.';
CREATE OR REPLACE FUNCTION private.guard_member_link_permission() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$ BEGIN
 IF TG_OP = 'INSERT' AND auth.uid() IS NOT NULL AND NOT private.is_owner(NEW.server_id, auth.uid()) THEN NEW.can_post_links := NULL; END IF;
 IF TG_OP = 'UPDATE' AND NEW.can_post_links IS DISTINCT FROM OLD.can_post_links AND auth.uid() IS NOT NULL AND NOT private.is_owner(OLD.server_id, auth.uid()) THEN RAISE EXCEPTION 'Only the operator can change link permissions'; END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.guard_member_link_permission() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER guard_member_link_permission BEFORE INSERT OR UPDATE ON public.server_members FOR EACH ROW EXECUTE FUNCTION private.guard_member_link_permission();
ALTER TABLE public.messages ADD COLUMN links_enabled boolean NOT NULL DEFAULT false;
UPDATE public.messages m SET links_enabled = EXISTS (SELECT 1 FROM public.server_members sm JOIN public.channels c ON c.server_id=sm.server_id WHERE c.id=m.channel_id AND sm.user_id=m.user_id AND (private.is_owner(c.server_id,sm.user_id) OR COALESCE(sm.can_post_links,sm.role='admin')));
CREATE OR REPLACE FUNCTION private.stamp_message_link_permission() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$ BEGIN
 NEW.links_enabled := EXISTS (SELECT 1 FROM public.server_members sm JOIN public.channels c ON c.server_id=sm.server_id WHERE c.id=NEW.channel_id AND sm.user_id=NEW.user_id AND (private.is_owner(c.server_id,sm.user_id) OR COALESCE(sm.can_post_links,sm.role='admin')));
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.stamp_message_link_permission() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER stamp_message_link_permission BEFORE INSERT ON public.messages FOR EACH ROW EXECUTE FUNCTION private.stamp_message_link_permission();
CREATE TABLE public.link_warning_preferences (user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE, skip_warning boolean NOT NULL DEFAULT false);
GRANT SELECT,INSERT,UPDATE,DELETE ON public.link_warning_preferences TO authenticated;
GRANT ALL ON public.link_warning_preferences TO service_role;
ALTER TABLE public.link_warning_preferences ENABLE ROW LEVEL SECURITY;
CREATE POLICY "read own link warning preference" ON public.link_warning_preferences FOR SELECT TO authenticated USING (user_id=auth.uid());
CREATE POLICY "create own link warning preference" ON public.link_warning_preferences FOR INSERT TO authenticated WITH CHECK (user_id=auth.uid());
CREATE POLICY "update own link warning preference" ON public.link_warning_preferences FOR UPDATE TO authenticated USING (user_id=auth.uid()) WITH CHECK (user_id=auth.uid());
CREATE POLICY "delete own link warning preference" ON public.link_warning_preferences FOR DELETE TO authenticated USING (user_id=auth.uid());
ALTER POLICY "profiles visible to self and co-members" ON public.profiles USING ((id=auth.uid()) OR private.shares_server(auth.uid(),id) OR EXISTS (SELECT 1 FROM public.server_bans b WHERE b.user_id=profiles.id AND private.is_admin(b.server_id,auth.uid())) OR EXISTS (SELECT 1 FROM public.server_invites i WHERE i.status='pending' AND (i.invitee_id=profiles.id OR i.inviter_id=profiles.id) AND (i.invitee_id=auth.uid() OR private.is_member(i.server_id,auth.uid()))));