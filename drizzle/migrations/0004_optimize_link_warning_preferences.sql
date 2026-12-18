ALTER POLICY "read own link warning preference" ON public.link_warning_preferences USING (user_id=(SELECT auth.uid()));
ALTER POLICY "create own link warning preference" ON public.link_warning_preferences WITH CHECK (user_id=(SELECT auth.uid()));
ALTER POLICY "update own link warning preference" ON public.link_warning_preferences USING (user_id=(SELECT auth.uid())) WITH CHECK (user_id=(SELECT auth.uid()));
ALTER POLICY "delete own link warning preference" ON public.link_warning_preferences USING (user_id=(SELECT auth.uid()));