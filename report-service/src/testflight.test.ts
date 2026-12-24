import { createPublicKey, createVerify, generateKeyPairSync } from "node:crypto";
import sharp from "sharp";
import { describe, expect, it } from "vitest";
import { issueFor } from "./report.ts";
import { importFeedback } from "./testflight.ts";

const { privateKey } = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
const blank = sharp({ create: { width: 9, height: 9, channels: 3, background: "#1d3a5a" } });
const png = await blank
  .clone()
  .png()
  .withExif({ IFD0: { Artist: "SECRET-NAME" } })
  .toBuffer();
const picture = "https://pictures.example/one?signature=SECRET-LINK";

type Item = { id: string; attributes: Record<string, unknown>; relationships?: object };
const item = (id: string, attributes: object = {}): Item => ({
  id,
  attributes: {
    createdDate: "2026-12-24T01:02:03-08:00",
    comment: `Note ${id}`,
    deviceModel: "iPhone18,3",
    osVersion: "26.1",
    ...attributes,
  },
  relationships: { build: { data: { type: "builds", id: "b1" } } },
});

type Call = { method: string; url: URL; auth: string; body: Record<string, unknown> };

/** The two forms Apple gives a crash log in, each with the marks that stay the same for one device. */
const plainLog =
  "CrashReporter Key:   SAME-DEVICE\nBeta Identifier: SAME-DEVICE\nIdentifier: com.example.app\nThread 0";
const jsonLog = `{"incident_id":"i1","crashReporterKey" : "SAME-DEVICE"}
{"deviceIdentifierForVendor":"SAME-DEVICE","crashReporterKey":"SAME-DEVICE","bundleID":"com.example.app","faultingThread":0}`;

/** A stand-in for Apple and GitHub. Issues opened in one run are there for the next. */
function world({ screenshots = [], crashes = [] }: { screenshots?: Item[]; crashes?: Item[] }) {
  const calls: Call[] = [];
  const issues: { body: string; title?: string; labels?: string[] }[] = [];
  const broken = new Set<string>();
  const page = (data: Item[]) => ({
    data,
    included: [{ type: "builds", id: "b1", attributes: { version: "53" } }],
  });
  const json = (value: unknown, status = 200) => new Response(JSON.stringify(value), { status });

  const answer = ({ method, url, body }: Call): Response => {
    const { hostname, pathname, searchParams } = url;
    if (hostname === "pictures.example") return new Response(pathname === "/broken" ? "no picture" : png);
    if (hostname === "api.appstoreconnect.apple.com") {
      if (pathname === "/v1/apps")
        return json({
          data: [
            { id: "a0", attributes: { bundleId: "com.example.app.other" } },
            { id: "a1", attributes: { bundleId: "com.example.app" } },
          ],
        });
      if (pathname === "/v1/apps/a1/betaFeedbackScreenshotSubmissions") return json(page(screenshots));
      if (pathname === "/v1/apps/a1/betaFeedbackCrashSubmissions") return json(page(crashes));
      if (pathname.includes("/no-log/")) return json({}, 404);
      if (pathname.includes("/plain-log/")) return json({ data: { attributes: { logText: plainLog } } });
      if (pathname.includes("/json-log/")) return json({ data: { attributes: { logText: jsonLog } } });
      if (pathname.endsWith("/crashLog")) return json({ data: { attributes: { logText: "Thread 0" } } });
    }
    if (hostname === "api.github.com") {
      if (method === "GET" && pathname === "/repos/owner/reports/issues") {
        const start = (Number(searchParams.get("page")) - 1) * 100;
        return json(searchParams.get("state") === "all" ? issues.slice(start, start + 100) : []);
      }
      if (method === "POST" && pathname === "/repos/owner/reports/issues") {
        issues.push({ body: String(body.body), title: String(body.title), labels: body.labels as string[] });
        return json({}, 201);
      }
      if (method === "PUT") return json({}, 201);
    }
    return json({}, 404);
  };
  const fetch = async (input: string | URL | Request, init: RequestInit = {}) => {
    const call = {
      method: init.method ?? "GET",
      url: new URL(String(input)),
      auth: new Headers(init.headers).get("authorization") ?? "",
      body: init.body ? JSON.parse(String(init.body)) : {},
    };
    calls.push(call);
    if ([...broken].some((part) => call.url.href.includes(part))) return json({}, 500);
    return answer(call);
  };
  const run = () =>
    importFeedback({
      apple: { keyId: "KEY1", issuer: "issuer", key: privateKey, bundleId: "com.example.app" },
      github: { repo: "owner/reports", token: "github-token" },
      fetch,
    });
  return { calls, issues, broken, run };
}

describe("importFeedback", () => {
  it("files each piece once, however often it runs", async () => {
    const { issues, run } = world({ screenshots: [item("s1"), item("s2")], crashes: [item("c1")] });
    expect(await run()).toEqual({ filed: 3, failed: 0 });
    expect(await run()).toEqual({ filed: 0, failed: 0 });
    expect(issues.length).toBe(3);
  });

  it("finds what it filed among hundreds of issues", async () => {
    const { issues, run } = world({ screenshots: [item("s1")] });
    await run();
    issues.unshift(...Array.from({ length: 250 }, () => ({ body: "another report" })));
    expect(await run()).toEqual({ filed: 0, failed: 0 });
  });

  it("isn't fooled by a tester who types the line that marks filed feedback", async () => {
    const first = world({ screenshots: [item("s1")] });
    await first.run();
    const marker = first.issues[0]?.body.split("\n")[0] ?? "";
    expect(marker).toContain("s1");
    const { issues, run } = world({ screenshots: [item("s0", { comment: marker })] });
    await run();
    const again = world({ screenshots: [item("s1")] });
    const app = { type: "bug", note: marker, app: "1.0 (53)", ios: "26.1", device: "iPhone18,3" };
    again.issues.push(...issues, issueFor(app));
    expect(await again.run()).toEqual({ filed: 1, failed: 0 });
  });

  it("files a crash with its log, and labels both kinds", async () => {
    const { calls, issues, run } = world({ screenshots: [item("s1")], crashes: [item("c1")] });
    await run();
    const crash = issues.find(({ title }) => title?.startsWith("Crash"));
    const other = issues.find(({ title }) => title?.startsWith("TestFlight"));
    expect([crash?.title, crash?.labels]).toEqual(["Crash: Note c1", ["testflight", "crash"]]);
    expect([other?.title, other?.labels]).toEqual(["TestFlight: Note s1", ["testflight"]]);
    const stored = calls.find(({ method }) => method === "PUT");
    expect(Buffer.from(String(stored?.body.content), "base64").toString()).toBe("Thread 0");
    const path = stored?.url.pathname.split("/contents/")[1] ?? "nothing";
    expect(path).toMatch(/^crashes\/[0-9a-f-]{36}\.txt$/);
    expect(crash?.body).toContain(`https://github.com/owner/reports/blob/main/${path}`);
    for (const part of ["Build: 53", "iOS: 26.1", "Device: iPhone18,3", "2026-12-24"])
      expect(crash?.body).toContain(part);
  });

  it("files a crash nobody wrote a word about", async () => {
    const { issues, run } = world({ crashes: [item("c1", { comment: null })] });
    expect(await run()).toEqual({ filed: 1, failed: 0 });
    expect(issues[0]?.title).toBe("Crash: report");
  });

  it.each([
    ["plain-log", ["Identifier: com.example.app", "Thread 0"]],
    ["json-log", ['"incident_id":"i1"', '"bundleID":"com.example.app"', '"faultingThread":0']],
  ])("takes the marks that identify a device out of a %s, and nothing else", async (id, kept) => {
    const { calls, run } = world({ crashes: [item(id)] });
    expect(await run()).toEqual({ filed: 1, failed: 0 });
    const stored = calls.find(({ method }) => method === "PUT");
    const log = Buffer.from(String(stored?.body.content), "base64").toString();
    expect(log).not.toContain("SAME-DEVICE");
    for (const part of kept) expect(log).toContain(part);
    if (id === "json-log") for (const line of log.split("\n")) JSON.parse(line);
  });

  it("files a crash whose log Apple doesn't have", async () => {
    const { issues, run } = world({ crashes: [item("no-log")] });
    expect(await run()).toEqual({ filed: 1, failed: 0 });
    expect(issues[0]?.body).toContain("no log");
  });

  it("stores every picture as a clean JPEG, fetched without any key", async () => {
    const { calls, issues, run } = world({
      screenshots: [item("s1", { screenshots: [{ url: picture }, { url: picture }] })],
    });
    await run();
    const stored = calls.filter(({ method }) => method === "PUT");
    expect(stored.length).toBe(2);
    for (const { body, url } of stored) {
      const file = Buffer.from(String(body.content), "base64");
      expect((await sharp(file).metadata()).format).toBe("jpeg");
      expect(file.includes("SECRET")).toBe(false);
      expect(issues[0]?.body).toContain(url.pathname.split("/contents/")[1]);
    }
    expect(issues[0]?.body).not.toContain("SECRET-LINK");
    expect(calls.filter(({ url }) => url.hostname === "pictures.example").map(({ auth }) => auth)).toEqual([
      "",
      "",
    ]);
  });

  it("never fetches a picture over plain http", async () => {
    const { calls, run } = world({
      screenshots: [item("s1", { screenshots: [{ url: "http://pictures.example/one" }] })],
    });
    expect(await run()).toEqual({ filed: 0, failed: 1 });
    expect(calls.some(({ url }) => url.protocol !== "https:")).toBe(false);
  });

  it("files the note even when a picture can't be read, and says so", async () => {
    const { issues, run } = world({
      screenshots: [item("s1", { screenshots: [{ url: "https://pictures.example/broken" }] })],
    });
    expect(await run()).toEqual({ filed: 1, failed: 0 });
    expect(issues[0]?.body).toContain("couldn't be read");
  });

  it("keeps testers' words from acting in GitHub", async () => {
    const comment = "```\n@someone <img src=x> \u202Eevil";
    const { issues, run } = world({
      screenshots: [item("s1", { comment, deviceModel: "](https://evil)", osVersion: "@someone" })],
    });
    await run();
    const body = issues[0]?.body ?? "";
    expect(body).toContain("````text\n```\n@someone <img src=x> evil\n````");
    expect(body.replace(/````text[\s\S]*````/, "")).not.toMatch(/@someone|https:\/\/evil/);
    expect(issues[0]?.title).not.toMatch(/[@<]/);
  });

  it("cuts a note GitHub would refuse for its length", async () => {
    const { issues, run } = world({ screenshots: [item("s1", { comment: "é".repeat(100_000) })] });
    expect(await run()).toEqual({ filed: 1, failed: 0 });
    expect(issues[0]?.body.length).toBeLessThan(65_536);
  });

  it("asks Apple only for what the issue holds, so never for a tester's name or email", async () => {
    const { calls, run } = world({ screenshots: [item("s1", { email: "x@example.com" })] });
    await run();
    const asked = calls.filter(({ url }) => url.pathname.includes("betaFeedback"));
    expect(asked.length).toBe(2);
    for (const { url } of asked) {
      const fields = [...url.searchParams].filter(([name]) => name.startsWith("fields[beta"));
      expect(fields.length).toBe(1);
      expect(fields[0]?.[1]).not.toMatch(/email|tester|locale|timeZone/);
    }
  });

  it("carries on past a piece that fails, and gets it on the next run", async () => {
    const { broken, issues, run } = world({ screenshots: [item("s1")], crashes: [item("c1"), item("c2")] });
    broken.add("c1/crashLog");
    expect(await run()).toEqual({ filed: 2, failed: 1 });
    broken.clear();
    expect(await run()).toEqual({ filed: 1, failed: 0 });
    expect(issues.length).toBe(3);
  });

  it.each(["/v1/apps", "betaFeedbackCrashSubmissions", "/issues?"])(
    "files nothing when it can't read %s, since it couldn't tell what is new",
    async (part) => {
      const { broken, calls, run } = world({ screenshots: [item("s1")] });
      broken.add(part);
      await expect(run()).rejects.toThrow(/500/);
      expect(calls.some(({ method }) => method !== "GET")).toBe(false);
    },
  );

  it("signs in to Apple with a token that lasts minutes, and never shows it to GitHub", async () => {
    const { calls, run } = world({ screenshots: [item("s1")] });
    await run();
    const [header = "", claims = "", signature = ""] = (calls[0]?.auth.replace("Bearer ", "") ?? "").split(
      ".",
    );
    expect(JSON.parse(Buffer.from(header, "base64url").toString())).toEqual({
      alg: "ES256",
      kid: "KEY1",
      typ: "JWT",
    });
    const { iss, aud, iat, exp } = JSON.parse(Buffer.from(claims, "base64url").toString());
    expect([iss, aud, exp - iat <= 1200]).toEqual(["issuer", "appstoreconnect-v1", true]);
    const key = { key: createPublicKey(privateKey), dsaEncoding: "ieee-p1363" as const };
    expect(createVerify("sha256").update(`${header}.${claims}`).verify(key, signature, "base64url")).toBe(
      true,
    );
    for (const { url, auth } of calls)
      if (url.hostname === "api.github.com") expect(auth).toBe("Bearer github-token");
  });

  it("files the oldest first, and leaves the rest of a flood for later runs", async () => {
    // Apple's list comes newest first.
    const newestFirst = Array.from({ length: 70 }, (_, i) =>
      item(`s${69 - i}`, { createdDate: new Date(1e12 + (69 - i) * 1000).toISOString() }),
    );
    const { issues, run } = world({ screenshots: newestFirst });
    expect(await run()).toEqual({ filed: 30, failed: 0 });
    expect(issues[0]?.title).toBe("TestFlight: Note s0");
    await run();
    await run();
    expect(issues.length).toBe(70);
  });
});
