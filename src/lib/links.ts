/** NULL means the role default; an explicit override never changes rank. */
export function canPostLinks(isOwner: boolean, member?: { role: string; can_post_links?: boolean | null }) {
  return isOwner || (!!member && (member.can_post_links ?? member.role === "admin"));
}

export type LinkPart = string | { text: string; href: string };

/** Only ordinary public web addresses are navigable. Never execute URL schemes. */
export function safeWebUrl(value: string): string | null {
  if (!value || value.length > 2048 || /[\s\\\u0000-\u001f\u007f]/.test(value) || /%(?:0[0-9a-f]|1[0-9a-f]|7f)/i.test(value)) return null;
  try {
    const url = new URL(/^https?:\/\//i.test(value) ? value : `https://${value}`);
    if (!/^https?:$/.test(url.protocol) || url.username || url.password) return null;
    const host = url.hostname.toLowerCase();
    if (!host.includes(".") || host.endsWith(".") || /(?:^|\.)(?:localhost|local|internal|test|invalid|example)$/.test(host)) return null;
    if (/^[\d.]+$/.test(host) || host.includes(":")) return null;
    if (!/^[a-z0-9.-]+$/.test(host) || host.split(".").some(p => !p || p.startsWith("-") || p.endsWith("-"))) return null;
    if (url.port && url.port !== "80" && url.port !== "443") return null;
    return url.href;
  } catch { return null; }
}

export function splitWebLinks(content: string): LinkPart[] {
  const pattern = /(?:https?:\/\/[^\s<>"']+|(?:www\.)?[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,63}(?:\/[^\s<>"']*)?)/gi;
  const out: LinkPart[] = [];
  let end = 0;
  for (const match of content.matchAll(pattern)) {
    const start = match.index;
    if (start > 0 && /[\w@\/.:-]/.test(content[start - 1]!)) continue;
    let text = match[0].replace(/[.,!?:;]+$/, "");
    while (text.endsWith(")") && (text.match(/\)/g)?.length ?? 0) > (text.match(/\(/g)?.length ?? 0)) text = text.slice(0, -1);
    const href = safeWebUrl(text);
    if (!href) continue;
    if (start > end) out.push(content.slice(end, start));
    out.push({ text, href });
    end = start + text.length;
  }
  if (end < content.length) out.push(content.slice(end));
  return out;
}

/** Search only public host/path, never query tokens or URL fragments. */
export function websiteCheckAddresses(content: string) {
  return [...new Set(splitWebLinks(content).flatMap(p => {
    if (typeof p === "string") return [];
    const u = new URL(p.href);
    return [`${u.origin}${u.pathname}`];
  }))].slice(0, 5);
}

export function websiteAddressWarning(content: string): string | null {
  const urls = content.match(/(?:https?:\/\/|www\.)[^\s<>"']+/gi) ?? [];
  if (urls.some(u => !safeWebUrl(u.replace(/[.,!?:;)]+$/, "")))) return "This website address is unsafe or is not a public web address.";
  for (const href of websiteCheckAddresses(content)) {
    const u = new URL(href);
    if (u.protocol === "http:") return "This website uses an unencrypted connection.";
    if (u.hostname.includes("xn--")) return "This website uses an encoded domain; check for impersonation.";
    if (["bit.ly", "tinyurl.com", "t.co", "shorturl.at"].includes(u.hostname)) return "This shortened link hides the destination website.";
    if (/\.(exe|msi|bat|cmd|scr|ps1|apk)(?:$|\/)/i.test(u.pathname)) return "This link may download software. Only open it if you trust the source.";
  }
  return null;
}