import { APPLE_ROOT } from "./attest.ts";
import { fileIssue, type GitHub, readKey } from "./github.ts";
import { createService } from "./server.ts";

function setting(name: string, shape: RegExp): string {
  const value = process.env[name] ?? "";
  if (!shape.test(value)) throw new Error(`${name} is missing or isn't in the form .env.example shows`);
  return value;
}

const github: GitHub = {
  repo: setting("REPORTS_REPO", /^[\w.-]+\/[\w.-]+$/),
  appId: setting("GITHUB_APP_ID", /^\w{1,40}$/),
  key: readKey(setting("GITHUB_APP_KEY", /PRIVATE KEY/)),
};
const server = createService({
  appId: setting("APPLE_APP_ID", /^[A-Z0-9]{10}\.[\w.-]+$/),
  root: APPLE_ROOT,
  file: (issueFor, picture) => fileIssue(github, issueFor, picture),
});
server.listen(3000, () => console.log("report service listening"));
process.on("SIGTERM", () => server.close());
