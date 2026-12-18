import { describe, expect, it } from "vitest";
import { canPostLinks, safeWebUrl, splitWebLinks, websiteAddressWarning, websiteCheckAddresses } from "./links";

describe("clickable-link permissions", () => {
  it("always allows the operator, even with a false override", () => expect(canPostLinks(true, { role: "owner", can_post_links: false })).toBe(true));
  it("allows moderators by default", () => expect(canPostLinks(false, { role: "admin", can_post_links: null })).toBe(true));
  it("lets the operator revoke links without changing moderator rank", () => expect(canPostLinks(false, { role: "admin", can_post_links: false })).toBe(false));
  it("allows a granted regular member without a moderator rank", () => expect(canPostLinks(false, { role: "member", can_post_links: true })).toBe(true));
  it("does not allow regular members by default", () => expect(canPostLinks(false, { role: "member" })).toBe(false));
  it("does not allow a removed member", () => expect(canPostLinks(false)).toBe(false));
});
describe("website safety", () => {
  it("recognizes typed web links and keeps punctuation outside", () => expect(splitWebLinks("Go to example.com, then https://example.org/page." )).toEqual(["Go to ", { text: "example.com", href: "https://example.com/" }, ", then ", {text:"https://example.org/page",href:"https://example.org/page"}, "."]));
  it("does not link email addresses or script schemes", () => expect(splitWebLinks("me@example.com javascript:example.com")).toEqual(["me@example.com javascript:example.com"]));
  it.each(["javascript:alert(1)","data:text/html,bad", "https://user:pass@example.com", "http://127.0.0.1", "http://2130706433", "http://[::1]", "https://localhost", "https://host.internal", "https://example.com:8080", "https://example.com/%0aevil"])("rejects unsafe address %s", value => expect(safeWebUrl(value)).toBeNull());
  it("warns about unencrypted websites", () => expect(websiteAddressWarning("http://example.com")).toContain("unencrypted"));
  it("warns about hidden destinations", () => expect(websiteAddressWarning("https://bit.ly/abc")).toContain("hides"));
  it("warns about executable downloads", () => expect(websiteAddressWarning("https://example.com/install.exe")).toContain("download"));
  it("never sends query tokens or fragments to website search", () => expect(websiteCheckAddresses("https://example.com/path?token=private#secret")).toEqual(["https://example.com/path"]));
});