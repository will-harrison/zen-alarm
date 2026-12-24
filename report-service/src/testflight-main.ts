import { createPrivateKey } from "node:crypto";
import { importFeedback } from "./testflight.ts";

function setting(name: string, shape: RegExp): string {
  const value = process.env[name] ?? "";
  if (!shape.test(value)) throw new Error(`${name} is missing or has the wrong form`);
  return value;
}

function readKey() {
  try {
    return createPrivateKey(setting("ASC_KEY_P8", /BEGIN PRIVATE KEY/));
  } catch {
    // The error itself can hold part of the key.
    throw new Error("ASC_KEY_P8 is missing or isn't the text of the .p8 file");
  }
}

const { filed, failed } = await importFeedback({
  apple: {
    keyId: setting("ASC_KEY_ID", /^\w+$/),
    issuer: setting("ASC_ISSUER_ID", /^[\w-]+$/),
    key: readKey(),
    bundleId: "com.willharrison.zenalarm",
  },
  github: {
    repo: setting("GITHUB_REPOSITORY", /^[\w.-]+\/[\w.-]+$/),
    token: setting("GITHUB_TOKEN", /^\S+$/),
  },
});
console.log(`filed: ${filed}, failed: ${failed}`);
if (failed) process.exitCode = 1;
