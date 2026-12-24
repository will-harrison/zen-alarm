import { createSign, type KeyObject } from "node:crypto";
import sharp from "sharp";
import { caller, store } from "./github.ts";
import { cleanPicture } from "./picture.ts";
import { boxed, HIDDEN, shown, titleFor } from "./report.ts";

// Pictures from TestFlight can be PNG too. The report service never loads this file, so it stays on JPEG.
sharp.unblock({ operation: ["VipsForeignLoadPngBuffer"] });

export type Settings = {
  apple: { keyId: string; issuer: string; key: KeyObject; bundleId: string };
  /** The private repo, as owner/name, and a token that can write its issues and files. */
  github: { repo: string; token: string };
  fetch?: typeof fetch;
};

type Kind = "Screenshot" | "Crash";
type Feedback = {
  kind: Kind;
  id: string;
  build?: string;
  attributes: {
    createdDate?: string;
    comment?: string | null;
    deviceModel?: string;
    osVersion?: string;
    screenshots?: { url: string }[] | null;
  };
};

/** The first line of each issue made here. It is how the next run knows what is already filed. */
const MARK = /^From TestFlight, feedback `([^`]+)`/;
/** Marks in a crash log that stay the same for one device, in Apple's plain and JSON forms. */
const DEVICE_MARKS =
  /^((?:CrashReporter Key|Beta Identifier): *)\S.*$|("(?:crashReporterKey|deviceIdentifierForVendor)"\s*:\s*")[^"]*/gm;
/** More than testers send between two runs. The rest of a flood waits for the next ones. */
const PER_RUN = 30;

// PQ-TODO: Apple accepts only ES256 here. Move to ML-DSA when App Store Connect does.
function appleToken({ keyId, issuer, key }: Settings["apple"]): string {
  const part = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const now = Math.floor(Date.now() / 1000);
  const claims = { iss: issuer, iat: now, exp: now + 900, aud: "appstoreconnect-v1" };
  const unsigned = `${part({ alg: "ES256", kid: keyId, typ: "JWT" })}.${part(claims)}`;
  const signature = createSign("sha256").update(unsigned).sign({ key, dsaEncoding: "ieee-p1363" });
  return `${unsigned}.${signature.toString("base64url")}`;
}

/** Files each piece of TestFlight feedback that has no issue yet. */
export async function importFeedback({ apple, github, fetch: fetcher = fetch }: Settings) {
  const { repo } = github;
  const call = caller(github.token, fetcher);
  const token = appleToken(apple);

  const read = async (path: string, query: Record<string, string> = {}) => {
    const response = await fetcher(
      `https://api.appstoreconnect.apple.com/v1/${path}?${new URLSearchParams(query)}`,
      { headers: { authorization: `Bearer ${token}` }, signal: AbortSignal.timeout(20_000) },
    );
    if (response.status === 404) return undefined;
    if (!response.ok) throw new Error(`Apple: ${response.status} for ${path.split("/").at(-1)}`);
    return response.json();
  };

  /** shortcut: looks at the newest 200 of each kind; follow Apple's next page once testers send more between runs. */
  const list = async (app: string, kind: Kind): Promise<Feedback[]> => {
    const fields = ["createdDate", "comment", "deviceModel", "osVersion", "build"];
    if (kind === "Screenshot") fields.push("screenshots");
    // Only these are asked for, so testers' names and email addresses never leave Apple.
    const { data, included } = await read(`apps/${app}/betaFeedback${kind}Submissions`, {
      [`fields[betaFeedback${kind}Submissions]`]: fields.join(),
      "fields[builds]": "version",
      include: "build",
      sort: "-createdDate",
      limit: "200",
    });
    const builds = new Map<string, string>(
      (included ?? []).map((build: { id: string; attributes?: { version?: string } }) => [
        build.id,
        build.attributes?.version ?? "",
      ]),
    );
    return data.map(
      (found: Omit<Feedback, "kind"> & { relationships?: { build?: { data?: { id: string } } } }) => ({
        kind,
        id: found.id,
        build: builds.get(found.relationships?.build?.data?.id ?? ""),
        attributes: found.attributes,
      }),
    );
  };

  const alreadyFiled = async () => {
    const filed = new Set<string>();
    for (let page = 1; ; page++) {
      const issues = await call("GET", `/repos/${repo}/issues?state=all&per_page=100&page=${page}`);
      for (const { body } of issues) filed.add(MARK.exec(body ?? "")?.[1] ?? "");
      if (issues.length < 100) return filed;
    }
  };

  /** The picture's page, or undefined if the file isn't a picture. */
  const keepPicture = async (address: string) => {
    if (!address.startsWith("https://")) throw new Error("A picture's address isn't https");
    // The address itself is the permission, so no key goes with it.
    const response = await fetcher(address, { signal: AbortSignal.timeout(60_000) });
    if (!response.ok) throw new Error(`Apple: ${response.status} for a picture`);
    const picture = await cleanPicture(Buffer.from(await response.arrayBuffer()));
    return picture && store(call, repo, "screenshots/*.jpg", picture);
  };

  const file = async ({ kind, id, build, attributes }: Feedback) => {
    const note = [...(attributes.comment ?? "").replace(HIDDEN, "").trim()].slice(0, 10_000).join("");
    const plain = (value = "", shape = /^[\w ,.:+-]{1,40}$/) => (shape.test(value) ? value : "unknown");
    const lines = [
      `From TestFlight, feedback \`${id}\`. Changing this line files the feedback again.`,
      "",
      ...(note ? boxed(note) : ["The tester left no note.", ""]),
      `- Build: ${plain(build)}`,
      `- iOS: ${plain(attributes.osVersion)}`,
      `- Device: ${plain(attributes.deviceModel)}`,
      `- Sent: ${plain(attributes.createdDate)}`,
    ];
    if (kind === "Crash") {
      const log = (await read(`betaFeedbackCrashSubmissions/${id}/crashLog`))?.data.attributes.logText;
      const page =
        log &&
        (await store(call, repo, "crashes/*.txt", Buffer.from(log.replace(DEVICE_MARKS, "$1$2removed"))));
      lines.push("", page ? `[Open the crash log](${page})` : "Apple has no log for this crash.");
    }
    for (const { url } of attributes.screenshots ?? []) {
      const page = await keepPicture(url);
      lines.push(...(page ? shown(page) : ["", "A picture couldn't be read. It is in App Store Connect."]));
    }
    await call("POST", `/repos/${repo}/issues`, {
      title: titleFor(kind === "Crash" ? "Crash" : "TestFlight", note),
      body: lines.join("\n"),
      labels: ["testflight", ...(kind === "Crash" ? ["crash"] : [])],
    });
  };

  // Everything is read before anything is filed: with a part missing, old feedback would look new.
  const { data: apps } = await read("apps", { "filter[bundleId]": apple.bundleId });
  const app = apps.find(
    (found: { attributes: { bundleId: string } }) => found.attributes.bundleId === apple.bundleId,
  );
  if (!app) throw new Error("Apple: this key can't see the app");
  const all = [...(await list(app.id, "Screenshot")), ...(await list(app.id, "Crash"))];
  const filed = await alreadyFiled();

  const sent = ({ attributes }: Feedback) => Date.parse(attributes.createdDate ?? "") || 0;
  const fresh = all.filter(({ id }) => !filed.has(id)).sort((a, b) => sent(a) - sent(b));
  const result = { filed: 0, failed: 0 };
  for (const feedback of fresh.slice(0, PER_RUN)) {
    try {
      await file(feedback);
      result.filed++;
    } catch (error) {
      // One bad piece mustn't hold up the rest. The next run tries it again.
      console.error("not filed:", error instanceof Error ? error.message : "unknown");
      result.failed++;
    }
  }
  return result;
}
