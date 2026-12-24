import { createPrivateKey, createSign, type KeyObject, randomUUID } from "node:crypto";

export type GitHub = {
  /** owner/name of the private repo that holds the reports. */
  repo: string;
  appId: string;
  key: KeyObject;
  fetch?: typeof fetch;
};

/** The GitHub App's private key, however its line breaks survived being pasted into a settings box. */
export function readKey(pasted: string): KeyObject {
  const body = /-----BEGIN RSA PRIVATE KEY-----(.*)-----END RSA PRIVATE KEY-----/s.exec(pasted)?.[1];
  try {
    const der = Buffer.from((body ?? "").replace(/\\n|\s/g, ""), "base64");
    return createPrivateKey({ key: der, format: "der", type: "pkcs1" });
  } catch {
    throw new Error("GITHUB_APP_KEY isn't a private key");
  }
}

// PQ-TODO: GitHub accepts only RS256 here. Move to a post-quantum signature when it takes one.
function appToken({ appId, key }: GitHub): string {
  const part = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${part({ alg: "RS256", typ: "JWT" })}.${part({ iss: appId, iat: now - 60, exp: now + 300 })}`;
  return `${unsigned}.${createSign("sha256").update(unsigned).sign(key, "base64url")}`;
}

/** Stores the picture, if any, and opens the issue. Throws, with no private detail, if GitHub refuses a step. */
export async function fileIssue(
  github: GitHub,
  issueFor: (screenshotUrl?: string) => object,
  picture?: Buffer,
): Promise<void> {
  const call = async (method: string, path: string, token: string, body?: object) => {
    const response = await (github.fetch ?? fetch)(`https://api.github.com${path}`, {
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

  const { repo } = github;
  const app = appToken(github);
  const { id } = await call("GET", `/repos/${repo}/installation`, app);
  const { token } = await call("POST", `/app/installations/${id}/access_tokens`, app, {
    repositories: [repo.split("/")[1]],
    permissions: { issues: "write", contents: "write" },
  });

  let url: string | undefined;
  if (picture) {
    const file = `screenshots/${randomUUID()}.jpg`;
    const content = picture.toString("base64");
    await call("PUT", `/repos/${repo}/contents/${file}`, token, { message: "Add a screenshot", content });
    url = `https://github.com/${repo}/blob/main/${file}`;
  }
  await call("POST", `/repos/${repo}/issues`, token, issueFor(url));
}
