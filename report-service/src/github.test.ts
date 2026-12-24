import { createVerify, generateKeyPairSync } from "node:crypto";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { fileIssue, readKey } from "./github.ts";

const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
const pem = privateKey.export({ type: "pkcs1", format: "pem" }).toString();
const github = { repo: "owner/reports", appId: "42", key: privateKey };
const issue = { title: "Bug: x", body: "x", labels: ["bug"] };

/** A stand-in for GitHub that records each call and answers `failAt` with an error. */
function fakeGitHub(failAt?: string) {
  const calls: { method: string; path: string; auth: string; body: Record<string, unknown> }[] = [];
  const answers: Record<string, unknown> = {
    "/repos/owner/reports/installation": { id: 7 },
    "/app/installations/7/access_tokens": { token: "short-lived" },
  };
  const fetch = async (url: string | URL | Request, init: RequestInit = {}) => {
    const path = new URL(String(url)).pathname;
    calls.push({
      method: init.method ?? "GET",
      path,
      auth: new Headers(init.headers).get("authorization") ?? "",
      body: init.body ? JSON.parse(String(init.body)) : {},
    });
    const failed = failAt !== undefined && path.includes(failAt);
    return new Response(JSON.stringify(answers[path] ?? {}), { status: failed ? 500 : 200 });
  };
  return { calls, fetch };
}

describe("readKey", () => {
  const file = join(mkdtempSync(join(tmpdir(), "key-")), "app.pem");
  it("reads the file GitHub gives", () => {
    writeFileSync(file, pem);
    expect(readKey(file).export({ type: "pkcs1", format: "pem" })).toBe(pem);
  });
  it.each(["hunter2", "-----BEGIN RSA PRIVATE KEY-----\nhunter2\n-----END RSA PRIVATE KEY-----"])(
    "refuses anything else without repeating it",
    (content) => {
      writeFileSync(file, content);
      expect(() => readKey(file)).toThrow(/^The GitHub App's key is missing or isn't a private key$/);
    },
  );
  it("says so when there is no file", () =>
    expect(() => readKey(`${file}-none`)).toThrow(
      /^The GitHub App's key is missing or isn't a private key$/,
    ));
});

describe("fileIssue", () => {
  it("signs in as the app, for this repo and these two permissions only", async () => {
    const { calls, fetch } = fakeGitHub();
    await fileIssue({ ...github, fetch }, () => issue);
    const [header = "", claims = "", signature = ""] = (calls[0]?.auth.replace("Bearer ", "") ?? "").split(
      ".",
    );
    expect(
      createVerify("sha256").update(`${header}.${claims}`).verify(publicKey, signature, "base64url"),
    ).toBe(true);
    const { iss, iat, exp } = JSON.parse(Buffer.from(claims, "base64url").toString());
    expect([iss, exp - iat <= 600]).toEqual(["42", true]);
    expect(calls[1]?.body).toEqual({
      repositories: ["reports"],
      permissions: { issues: "write", contents: "write" },
    });
    expect(calls.map(({ method, path }) => `${method} ${path}`)).toEqual([
      "GET /repos/owner/reports/installation",
      "POST /app/installations/7/access_tokens",
      "POST /repos/owner/reports/issues",
    ]);
    expect(calls[2]?.auth).toBe("Bearer short-lived");
    expect(calls[2]?.body).toEqual(issue);
  });

  it("stores the picture under a name nobody can guess, then links it", async () => {
    const { calls, fetch } = fakeGitHub();
    await fileIssue({ ...github, fetch }, (url) => ({ ...issue, body: url ?? "none" }), Buffer.from("jpeg"));
    expect(calls[2]?.method).toBe("PUT");
    expect(calls[2]?.path).toMatch(/^\/repos\/owner\/reports\/contents\/screenshots\/[0-9a-f-]{36}\.jpg$/);
    expect(calls[2]?.body.content).toBe(Buffer.from("jpeg").toString("base64"));
    const file = calls[2]?.path.split("/contents/")[1];
    expect(calls[3]?.body.body).toBe(`https://github.com/owner/reports/blob/main/${file}`);
  });

  it.each(["/installation", "/access_tokens", "/contents/", "/issues"])(
    "fails, and files nothing more, when %s fails",
    async (step) => {
      const { calls, fetch } = fakeGitHub(step);
      await expect(fileIssue({ ...github, fetch }, () => issue, Buffer.from("x"))).rejects.toThrow(
        /^GitHub: 500/,
      );
      expect(calls.at(-1)?.path).toContain(step);
    },
  );
});
