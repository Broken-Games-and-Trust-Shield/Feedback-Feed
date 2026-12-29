import { z } from "zod";

/** The model may omit a reason or return null when nothing needs explaining. */
export const moderationResponseSchema = z.object({
  flagged: z.boolean(),
  reason: z.string().max(500).nullish().transform((reason) => reason ?? ""),
  website_assessment: z.enum(["clear", "risky", "unknown"]),
});

export type ModerationResponse = z.infer<typeof moderationResponseSchema>;

export function parseModerationResponse(raw: string): ModerationResponse {
  return moderationResponseSchema.parse(JSON.parse(raw));
}
