import { randomBytes } from "node:crypto";
import { describe, expect, it } from "vitest";
import example from "./apple-example.json" with { type: "json" };
import { APPLE_ROOT, isAttested } from "./attest.ts";
import { fakeApple, sha256 } from "./testing.ts";

const appId = "TEAM123456.com.willharrison.zenalarm";
const clientDataHash = sha256(Buffer.from("challenge and report"));

describe("Apple's own example", () => {
  const input = {
    attestation: Buffer.from(example.attestation, "base64"),
    keyId: Buffer.from(example.keyId, "base64"),
    clientDataHash: Buffer.from(example.clientDataHash),
    appId: example.appId,
    root: APPLE_ROOT,
    now: new Date(example.validOn),
  };

  it("passes against Apple's pinned root", () => expect(isAttested(input)).toBe(true));
  it("fails once its certificate has expired", () =>
    expect(isAttested({ ...input, now: new Date("2026-12-24") })).toBe(false));
  it("fails for other data", () =>
    expect(isAttested({ ...input, clientDataHash: sha256(Buffer.from("x")) })).toBe(false));
  it("fails for another app", () => expect(isAttested({ ...input, appId })).toBe(false));

  it("never throws or passes with any one byte changed", () => {
    // The receipt is Apple's fraud data. It is not used here, so its bytes don't matter.
    const receipt = input.attestation.indexOf("receipt");
    const authData = input.attestation.indexOf("authData");
    for (let i = 0; i < input.attestation.length; i++) {
      if (i === receipt) i = authData;
      const attestation = Buffer.from(input.attestation);
      attestation[i] = (attestation[i] ?? 0) ^ 0xff;
      expect(isAttested({ ...input, attestation }), `byte ${i}`).toBe(false);
    }
  });
});

describe("a report's attestation", () => {
  const apple = fakeApple();
  const check = (made: { keyId: Buffer; attestation: Buffer }, root = apple.root) =>
    isAttested({ ...made, clientDataHash, appId, root, now: new Date() });

  it("passes when everything matches", () =>
    expect(check(apple.attest({ appId, clientDataHash }))).toBe(true));
  it("fails under a root that isn't Apple's", () =>
    expect(check(apple.attest({ appId, clientDataHash }), APPLE_ROOT)).toBe(false));
  it("fails from the development environment", () =>
    expect(check(apple.attest({ appId, clientDataHash, environment: "appattestdevelop" }))).toBe(false));
  it("fails for a key that was already used", () =>
    expect(check(apple.attest({ appId, clientDataHash, counter: 1 }))).toBe(false));
  it("fails for another app", () =>
    expect(check(apple.attest({ appId: `${appId}.x`, clientDataHash }))).toBe(false));
  it("fails for another key's id", () => {
    const made = apple.attest({ appId, clientDataHash });
    expect(check({ ...made, keyId: randomBytes(32) })).toBe(false);
  });
  it("fails when the credential isn't the key", () =>
    expect(check(apple.attest({ appId, clientDataHash, credentialId: randomBytes(32) }))).toBe(false));
  it("fails when the id names no key in the certificate", () => {
    const keyId = randomBytes(32);
    const { attestation } = apple.attest({ appId, clientDataHash, credentialId: keyId });
    expect(check({ keyId, attestation })).toBe(false);
  });
  it("fails on junk without throwing", () => {
    const junk = [
      "",
      "a0",
      "ff",
      "9affffffff",
      "bf",
      "5bffffffffffffffff",
      "81".repeat(5000),
      "a1".repeat(5000),
    ];
    for (const hex of junk) {
      expect(check({ keyId: randomBytes(32), attestation: Buffer.from(hex, "hex") })).toBe(false);
    }
  });
});
