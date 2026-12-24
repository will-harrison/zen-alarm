import { createHash, randomBytes } from "node:crypto";
import { createServer, type IncomingMessage, type Server } from "node:http";
import { isAttested } from "./attest.ts";
import { cleanPicture } from "./picture.ts";
import { issueFor, parseReport } from "./report.ts";

const MINUTE = 60_000;
const MAX_BODY = 4 * 1024 * 1024;
const MAX_AT_ONCE = 8;

export type Settings = {
  /** Team ID, a dot, and the bundle ID of the app whose reports are taken. */
  appId: string;
  /** The certificate that Apple's attestations lead back to. */
  root: string;
  file: (
    issueFor: (screenshotUrl?: string) => { title: string; body: string },
    picture?: Buffer,
  ) => Promise<void>;
  perDay?: number;
};

class Refusal extends Error {
  readonly status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

/**
 * Takes at most `max` per key in any `window` of milliseconds.
 * shortcut: kept in memory, so a restart forgets it; store it once there is more than one copy of the service.
 */
function limiter(max: number, window: number) {
  const taken = new Map<string, number[]>();
  return (key: string) => {
    const since = Date.now() - window;
    for (const [other, times] of taken) if ((times.at(-1) ?? 0) <= since) taken.delete(other);
    const recent = (taken.get(key) ?? []).filter((time) => time > since);
    if (recent.length >= max) throw new Refusal(429, "too many");
    taken.set(key, [...recent, Date.now()]);
  };
}

/** Who is asking: the address Traefik saw. One home shares the first half of its IPv6 addresses. */
function sender(request: IncomingMessage): string {
  const header = String(request.headers["x-forwarded-for"] ?? "");
  const address = header.split(",").at(-1)?.trim() || (request.socket.remoteAddress ?? "");
  if (!address.includes(":") || address.includes(".")) return address;
  const [start = "", end] = address.split("::");
  const groups = start.split(":").filter(Boolean);
  const rest = end?.split(":").filter(Boolean) ?? [];
  while (end !== undefined && groups.length + rest.length < 8) groups.push("0");
  return [...groups, ...rest].slice(0, 4).join(":");
}

async function readBody(request: IncomingMessage): Promise<string> {
  if (Number(request.headers["content-length"] ?? 0) > MAX_BODY) throw new Refusal(413, "too large");
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > MAX_BODY) throw new Refusal(413, "too large");
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString("utf8");
}

/** What the app posts: the report as text, and Apple's word that the app sent that exact text. */
function readEnvelope(body: string) {
  try {
    const { keyId, attestation, report } = JSON.parse(body);
    if ([keyId, attestation, report].every((part) => typeof part === "string")) {
      return {
        keyId: Buffer.from(keyId, "base64"),
        attestation: Buffer.from(attestation, "base64"),
        report: String(report),
      };
    }
  } catch {
    // Not JSON: refused below like any other wrong shape.
  }
  throw new Refusal(400, "not a report");
}

export function createService({ appId, root, file, perDay = 100 }: Settings): Server {
  const challenges = new Map<string, number>();
  const limitChallenges = limiter(30, 60 * MINUTE);
  const limitReports = limiter(6, 60 * MINUTE);
  const limitDay = limiter(perDay, 24 * 60 * MINUTE);
  let atOnce = 0;

  function giveChallenge(from: string) {
    limitChallenges(from);
    for (const [old, expires] of challenges) if (expires <= Date.now()) challenges.delete(old);
    if (challenges.size >= 10_000) throw new Refusal(429, "too many");
    const challenge = randomBytes(32).toString("base64");
    challenges.set(challenge, Date.now() + 5 * MINUTE);
    return { challenge };
  }

  async function takeReport(request: IncomingMessage, from: string) {
    // Each challenge is used up here, before anything can wait, so a copy sent at the same moment fails.
    const challenge = String(request.headers["x-challenge"] ?? "");
    const expires = challenges.get(challenge) ?? 0;
    challenges.delete(challenge);
    if (expires <= Date.now()) throw new Refusal(401, "no challenge");

    const { keyId, attestation, report: text } = readEnvelope(await readBody(request));
    const clientDataHash = createHash("sha256")
      .update(Buffer.from(challenge, "base64"))
      .update(text)
      .digest();
    if (!isAttested({ attestation, keyId, clientDataHash, appId, root, now: new Date() })) {
      throw new Refusal(401, "not from the app");
    }
    limitReports(from);
    limitDay("all");

    const report = parseReport(text);
    if (!report) throw new Refusal(400, "not a report");
    const picture = report.screenshot && (await cleanPicture(report.screenshot));
    if (report.screenshot && !picture) throw new Refusal(400, "not a picture");
    try {
      await file((url) => issueFor(report, url), picture);
    } catch (error) {
      console.error("not filed:", error instanceof Error ? error.message : "unknown");
      throw new Refusal(502, "not filed");
    }
    console.log(`filed: ${report.type}${picture ? " with a picture" : ""}`);
    return {};
  }

  const server = createServer(async (request, response) => {
    const answer = (status: number, body: object) => {
      response.writeHead(status, {
        "content-type": "application/json",
        "cache-control": "no-store",
        "x-content-type-options": "nosniff",
        // A refused upload is still arriving; closing stops it.
        ...(status >= 400 && { connection: "close" }),
      });
      response.end(JSON.stringify(body));
    };
    atOnce++;
    try {
      const route = `${request.method} ${request.url}`;
      if (route === "GET /health") return answer(200, { ok: true });
      if (atOnce > MAX_AT_ONCE) throw new Refusal(503, "busy");
      const from = sender(request);
      if (route === "GET /v1/challenge") return answer(200, giveChallenge(from));
      if (route === "POST /v1/reports") return answer(201, await takeReport(request, from));
      throw new Refusal(404, "not found");
    } catch (error) {
      if (error instanceof Refusal) {
        if (error.status !== 404) console.log(`refused: ${error.message}`);
        answer(error.status, { error: error.message });
      } else {
        console.error("failed:", error instanceof Error ? error.name : "unknown");
        answer(500, { error: "failed" });
      }
    } finally {
      atOnce--;
    }
  });
  server.requestTimeout = MINUTE;
  server.headersTimeout = 10_000;
  return server;
}
