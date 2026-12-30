import { supabase } from "@/integrations/supabase/client";

export type Profile = {
  id: string;
  username: string;
  avatar_url: string | null;
  created_at: string;
  status?: string;
};

export type Server = {
  id: string;
  name: string;
  owner_id: string;
  invite_code: string | null;
  created_at: string;
  rules_channel_id?: string | null;
};

export type Member = {
  id: string;
  server_id: string;
  user_id: string;
  role: string;
  can_post_links?: boolean | null;
  joined_at: string;
};

export type Channel = {
  id: string;
  server_id: string;
  name: string;
  is_restricted: boolean;
  operator_only: boolean;
  allow_uploads: boolean;
  slowmode_seconds: number;
  allow_replies?: boolean;
  category_id: string | null;
  created_at: string;
};

export type ChannelCategory = {
  id: string;
  server_id: string;
  name: string;
  position: number;
  created_at: string;
};

export type Message = {
  id: string;
  channel_id: string;
  user_id: string;
  content: string;
  created_at: string;
  is_removed?: boolean;
  attachment_url?: string | null;
  attachment_type?: string | null;
  attachment_name?: string | null;
  attachment_size?: number | null;
  reply_to_id?: string | null;
  links_enabled?: boolean;
};

export { EVERYONE, mentionsUser, splitMentions, type MentionToken } from "./mentions";

export async function fetchProfile(userId: string) {
  const { data, error } = await supabase
    .from("profiles")
    .select("*")
    .eq("id", userId)
    .maybeSingle();
  if (error) throw error;
  return (data as Profile | null) ?? null;
}

export async function fetchProfiles(ids: string[]) {
  if (ids.length === 0) return {} as Record<string, Profile>;
  const { data, error } = await supabase.from("profiles").select("*").in("id", ids);
  if (error) throw error;
  const map: Record<string, Profile> = {};
  for (const p of (data ?? []) as Profile[]) map[p.id] = p;
  return map;
}

export async function fetchMyServers(userId: string) {
  const { data: memberships, error } = await supabase
    .from("server_members")
    .select("server_id, role")
    .eq("user_id", userId);
  if (error) throw error;
  const ids = (memberships ?? []).map((m) => m.server_id as string);
  if (ids.length === 0) return [] as Server[];
  const { data: servers, error: e2 } = await supabase
    .from("servers")
    .select("id, name, owner_id, created_at, rules_channel_id")
    .in("id", ids)
    .order("created_at");
  if (e2) throw e2;
  const rows = (servers ?? []) as Omit<Server, "invite_code">[];
  const ownedIds = rows.filter((s) => s.owner_id === userId).map((s) => s.id);
  const inviteCodes: Record<string, string> = {};
  if (ownedIds.length > 0) {
    const { data: codes, error: e3 } = await supabase
      .from("server_invite_codes")
      .select("server_id, invite_code")
      .in("server_id", ownedIds);
    if (e3) throw e3;
    for (const row of codes ?? []) inviteCodes[row.server_id] = row.invite_code;
  }
  return rows.map((server) => ({
    ...server,
    invite_code: inviteCodes[server.id] ?? null,
  }));
}

export async function fetchChannels(serverId: string) {
  const { data, error } = await supabase
    .from("channels")
    .select("*")
    .eq("server_id", serverId)
    .order("created_at");
  if (error) throw error;
  return (data ?? []) as Channel[];
}

export async function fetchCategories(serverId: string) {
  const { data, error } = await supabase
    .from("channel_categories")
    .select("*")
    .eq("server_id", serverId)
    .order("position")
    .order("created_at");
  if (error) throw error;
  return (data ?? []) as ChannelCategory[];
}

export async function fetchMembers(serverId: string) {
  const { data, error } = await supabase
    .from("server_members")
    .select("*")
    .eq("server_id", serverId);
  if (error) throw error;
  return (data ?? []) as Member[];
}

export async function fetchMessages(channelId: string) {
  const { data, error } = await supabase
    .from("messages")
    .select("*")
    .eq("channel_id", channelId)
    .order("created_at")
    .limit(200);
  if (error) throw error;
  return (data ?? []) as Message[];
}

export function initials(name: string) {
  return name.trim().slice(0, 2).toUpperCase();
}
