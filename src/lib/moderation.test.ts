import { describe, expect, it } from "vitest";
import { parseModerationResponse } from "./moderation";

const clearResponse = { flagged: false, website_assessment: "clear" } as const;

describe("moderation response parsing", () => {
  it("accepts a null reason as an empty explanation", () => {
    expect(parseModerationResponse(JSON.stringify({ ...clearResponse, reason: null }))).toEqual({
      ...clearResponse,
      reason: "",
    });
  });

  it("accepts a missing reason", () => {
    expect(parseModerationResponse(JSON.stringify(clearResponse))).toEqual({
      ...clearResponse,
      reason: "",
    });
  });

  it("accepts an empty reason", () => {
    expect(parseModerationResponse(JSON.stringify({ ...clearResponse, reason: "" }))).toEqual({
      ...clearResponse,
      reason: "",
    });
  });

  it("keeps a textual explanation", () => {
    expect(
      parseModerationResponse(
        JSON.stringify({ flagged: true, reason: "Please revise this message.", website_assessment: "clear" }),
      ),
    ).toEqual({ flagged: true, reason: "Please revise this message.", website_assessment: "clear" });
  });

  it("rejects a response without a valid verdict", () => {
    expect(() => parseModerationResponse(JSON.stringify({ reason: null }))).toThrow();
  });
});
