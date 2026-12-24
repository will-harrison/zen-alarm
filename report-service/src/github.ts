import { createPrivateKey, createSign, type KeyObject, randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";

export type GitHub = {
  /** owner/name of the private repo that holds the reports. */
  repo: string;
  appId: string;
  key: KeyObject;
  fetch?: typeof fetch;
};

/** The GitHub App's private key, from a file so it never shows among the container's settings. */
export function readKey(path: string): KeyObject {
  try {
    return createPrivateKey(readFileSync(path));
  } catch {
    // The error itself can hold part of the file.
    throw new Error("The GitHub App's key is missing or isn't a private key");
  }
}

// PQ-TODO: GitHub accepts only RS256 here. Move to a post-quantum signature when it takes one.
function appToken({ appId, key }: GitHub): string {
  const part = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${part({ alg: "RS256", typ: "JWT" })}.${part({ iss: appId, iat: now - 60, exp: now + 300 })}`;
  return `${unsigned}.${createSign("sha256").update(unsigned).sign(key, "base64url")}`;
}

/** Calls GitHub with one token. Throws, with no private detail, if GitHub refuses. */
export function caller(token: string, fetcher: typeof fetch = fetch) {
  return async (method: string, path: string, body?: object) => {
    const response = await fetcher(`https://api.github.com${path}`, {
      method,
      headers: {
        authorization: `Bearer ${token}`,
        accept: "application/vnd.github+json",
        "user-agent": "zenalarm-report-service",
        "x-github-api-version": "2022-11-28",
      },
      ...(body && { body: JSON.stringify(body) }),
      signal: AbortSignal.timeout(20_000),
    });
    if (!response.ok) throw new Error(`GitHub: ${response.status} for ${method} ${path.split("/").at(-1)}`);
    return response.json();
  };
}

/** Puts a file in the repo under a name nobody can guess, and returns its page. */
export async function store(
  call: ReturnType<typeof caller>,
  repo: string,
  kind: "screenshots/*.jpg" | "crashes/*.txt",
  content: Buffer,
): Promise<string> {
  const file = kind.replace("*", randomUUID());
  await call("PUT", `/repos/${repo}/contents/${file}`, {
    message: `Add ${file.split("/")[0]}`,
    content: content.toString("base64"),
  });
  return `https://github.com/${repo}/blob/main/${file}`;
}

/** Stores the picture, if any, and opens the issue. */
export async function fileIssue(
  github: GitHub,
  issueFor: (screenshotUrl?: string) => object,
  picture?: Buffer,
): Promise<void> {
  const { repo } = github;
  const app = caller(appToken(github), github.fetch);
  const { id } = await app("GET", `/repos/${repo}/installation`);
  const { token } = await app("POST", `/app/installations/${id}/access_tokens`, {
    repositories: [repo.split("/")[1]],
    permissions: { issues: "write", contents: "write" },
  });
  const call = caller(token, github.fetch);
  const url = picture && (await store(call, repo, "screenshots/*.jpg", picture));
  await call("POST", `/repos/${repo}/issues`, issueFor(url));
}
