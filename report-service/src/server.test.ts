import type { AddressInfo } from "node:net";
import sharp from "sharp";
import { afterEach, beforeAll, describe, expect, it, vi } from "vitest";
import { createService, type Settings } from "./server.ts";
import { type FakeApple, fakeApple, sha256 } from "./testing.ts";

const appId = "TEAM123456.com.willharrison.zenalarm";
const note = "The timer stopped.";
const report = { type: "bug", note, app: "1.0 (27)", ios: "26.1", device: "iPhone18,3" };
let apple: FakeApple;
let close = () => {};
beforeAll(() => {
  apple = fakeApple();
});
afterEach(() => {
  close();
  vi.restoreAllMocks();
});

async function start(settings: Partial<Settings> = {}) {
  const filed: { issue: { title?: string; body?: string }; picture?: Buffer }[] = [];
  const server = createService({
    appId,
    root: apple.root,
    file: async (issueFor, picture) => {
      filed.push({ issue: issueFor("https://example.com/a.jpg"), ...(picture && { picture }) });
    },
    ...settings,
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  close = () => {
    server.closeAllConnections();
    server.close();
  };
  const url = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;

  const challenge = async (from = "203.0.113.1") => {
    const response = await fetch(`${url}/v1/challenge`, { headers: { "x-forwarded-for": from } });
    return { status: response.status, value: response.ok ? String((await response.json()).challenge) : "" };
  };
  const post = (body: string, headers: Record<string, string>) =>
    fetch(`${url}/v1/reports`, {
      method: "POST",
      body,
      headers: { "x-forwarded-for": "203.0.113.1", ...headers },
    });
  const sealed = (challenge: string, content: string) => {
    const clientDataHash = sha256(Buffer.from(challenge, "base64"), Buffer.from(content));
    const { keyId, attestation } = apple.attest({ appId, clientDataHash });
    return { keyId: keyId.toString("base64"), attestation: attestation.toString("base64"), report: content };
  };
  const send = async (content: unknown = report, from?: string) => {
    const { value } = await challenge(from);
    const body = JSON.stringify(sealed(value, JSON.stringify(content)));
    return post(body, { "x-challenge": value, ...(from && { "x-forwarded-for": from }) });
  };
  return { url, filed, challenge, post, sealed, send };
}

describe("a report from the app", () => {
  it("is filed", async () => {
    const { send, filed } = await start();
    expect((await send()).status).toBe(201);
    expect(filed).toHaveLength(1);
    expect(filed[0]?.issue.title).toBe(`Bug: ${note}`);
    expect(filed[0]?.picture).toBeUndefined();
  });
  it("is filed with its picture, cleaned", async () => {
    const { send, filed } = await start();
    const picture = sharp({ create: { width: 20, height: 20, channels: 3, background: "red" } });
    const jpeg = await picture
      .withExif({ IFD0: { Artist: "SECRET" } })
      .jpeg()
      .toBuffer();
    expect((await send({ ...report, screenshot: jpeg.toString("base64") })).status).toBe(201);
    expect(filed[0]?.picture?.includes("SECRET")).toBe(false);
  });
});

describe("a report that isn't from the app", () => {
  it("is refused without a challenge, or with one the service never gave", async () => {
    const { post, sealed, filed } = await start();
    const made = Buffer.alloc(32).toString("base64");
    const body = JSON.stringify(sealed(made, JSON.stringify(report)));
    expect((await post(body, {})).status).toBe(401);
    expect((await post(body, { "x-challenge": made })).status).toBe(401);
    expect(filed).toHaveLength(0);
  });
  it("is refused when the same request is sent twice, even at once", async () => {
    const { challenge, post, sealed, filed } = await start();
    const { value } = await challenge();
    const body = JSON.stringify(sealed(value, JSON.stringify(report)));
    const answers = await Promise.all([1, 2, 3].map(() => post(body, { "x-challenge": value })));
    expect(answers.map((answer) => answer.status).sort()).toEqual([201, 401, 401]);
    expect(filed).toHaveLength(1);
  });
  it("is refused when the challenge is over 5 minutes old", async () => {
    const { challenge, post, sealed } = await start();
    const { value } = await challenge();
    const body = JSON.stringify(sealed(value, JSON.stringify(report)));
    const later = Date.now() + 5 * 60_000 + 1000;
    vi.spyOn(Date, "now").mockReturnValue(later);
    expect((await post(body, { "x-challenge": value })).status).toBe(401);
  });
  it("is refused when the report was changed after Apple vouched for it", async () => {
    const { challenge, post, sealed, filed } = await start();
    const { value } = await challenge();
    const body = JSON.stringify(sealed(value, JSON.stringify(report))).replace("stopped", "started");
    expect((await post(body, { "x-challenge": value })).status).toBe(401);
    expect(filed).toHaveLength(0);
  });
});

describe("limits", () => {
  it("takes 6 reports an hour from one address, and still serves others", async () => {
    const { send, filed } = await start();
    const statuses: number[] = [];
    for (let i = 0; i < 7; i++) statuses.push((await send()).status);
    expect(statuses).toEqual([201, 201, 201, 201, 201, 201, 429]);
    expect((await send(report, "198.51.100.9")).status).toBe(201);
    expect(filed).toHaveLength(7);
  });
  it("goes by the address the proxy adds, not ones the sender wrote", async () => {
    const { challenge } = await start();
    const statuses = new Set<number>();
    for (let i = 0; i < 31; i++) statuses.add((await challenge(`10.0.0.${i}, 203.0.113.7`)).status);
    expect([...statuses]).toEqual([200, 429]);
  });
  it("counts one home's IPv6 addresses as one", async () => {
    const { challenge } = await start();
    const statuses = new Set<number>();
    for (let i = 0; i < 31; i++) statuses.add((await challenge(`2001:db8:1:2::${i.toString(16)}`)).status);
    expect([...statuses]).toEqual([200, 429]);
  });
  it("stops at the day's total, which junk can't use up", async () => {
    const { challenge, post, send } = await start({ perDay: 1 });
    for (let i = 0; i < 3; i++) {
      const { value } = await challenge();
      await post(JSON.stringify({ keyId: "", attestation: "", report: "" }), { "x-challenge": value });
    }
    expect((await send()).status).toBe(201);
    expect((await send(report, "198.51.100.9")).status).toBe(429);
  });
  it("refuses a body over 4 MB, whether or not it states its size", async () => {
    const { challenge, post, url } = await start();
    const big = "x".repeat(4 * 1024 * 1024 + 1);
    expect((await post(big, { "x-challenge": (await challenge()).value })).status).toBe(413);
    const stream = new Response(big).body;
    const init = { method: "POST", body: stream, duplex: "half" as const };
    const headers = { "x-challenge": (await challenge()).value };
    expect((await fetch(`${url}/v1/reports`, { ...init, headers })).status).toBe(413);
  });
});

describe("answers", () => {
  it("refuses a report whose parts are wrong", async () => {
    const { send, filed } = await start();
    expect((await send({ ...report, type: "praise" })).status).toBe(400);
    expect((await send({ ...report, screenshot: "aGk=" })).status).toBe(400);
    expect(filed).toHaveLength(0);
  });
  it.each(["", "{", "null", "[]", '{"keyId":1}'])("refuses the envelope %j", async (body) => {
    const { challenge, post } = await start();
    expect((await post(body, { "x-challenge": (await challenge()).value })).status).toBe(400);
  });
  it("says so when GitHub refuses, and tells the sender nothing else", async () => {
    const log = vi.spyOn(console, "error").mockImplementation(() => {});
    const { send } = await start({ file: () => Promise.reject(new Error("GitHub: 500 for POST issues")) });
    const answer = await send();
    expect(answer.status).toBe(502);
    expect(await answer.text()).toBe('{"error":"not filed"}');
    expect(log.mock.calls.flat().join(" ")).not.toContain(note);
  });
  it("serves nothing else", async () => {
    const { url } = await start();
    expect((await fetch(`${url}/`)).status).toBe(404);
    expect((await fetch(`${url}/v1/reports`)).status).toBe(404);
    expect((await fetch(`${url}/health`)).status).toBe(200);
  });
  it("never logs the note or the address", async () => {
    const log = vi.spyOn(console, "log").mockImplementation(() => {});
    const { send } = await start();
    await send();
    const logged = log.mock.calls.flat().join(" ");
    expect(logged).toContain("filed");
    expect(logged).not.toMatch(/timer|203\.0\.113/);
  });
});
