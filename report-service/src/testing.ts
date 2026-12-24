// Test helpers: a stand-in for Apple's attestation service, built with the openssl command.
import { execFileSync } from "node:child_process";
import { createHash, X509Certificate } from "node:crypto";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

export const sha256 = (...parts: Uint8Array[]) => {
  const hash = createHash("sha256");
  for (const part of parts) hash.update(part);
  return hash.digest();
};

function head(major: number, length: number): Buffer {
  if (length < 24) return Buffer.from([(major << 5) | length]);
  if (length < 256) return Buffer.from([(major << 5) | 24, length]);
  return Buffer.from([(major << 5) | 25, length >> 8, length & 255]);
}
const bytes = (value: Buffer) => Buffer.concat([head(2, value.length), value]);
const text = (value: string) => Buffer.concat([head(3, value.length), Buffer.from(value)]);
const map = (entries: [string, Buffer][]) =>
  Buffer.concat([head(5, entries.length), ...entries.flatMap(([key, value]) => [text(key), value])]);

export type FakeApple = ReturnType<typeof fakeApple>;

/** A root, an intermediate and a device that attests keys, shaped like Apple's. */
export function fakeApple() {
  const dir = mkdtempSync(join(tmpdir(), "attest-"));
  const path = (name: string) => join(dir, name);
  const openssl = (...args: string[]) => execFileSync("openssl", args, { cwd: dir, stdio: "pipe" });
  const key = (name: string, curve: string) =>
    openssl("ecparam", "-name", curve, "-genkey", "-noout", "-out", name);

  key("root.key", "secp384r1");
  openssl(
    "req",
    "-x509",
    "-new",
    "-key",
    "root.key",
    "-subj",
    "/CN=Root",
    "-days",
    "3650",
    "-out",
    "root.pem",
  );
  key("ca.key", "secp384r1");
  openssl("req", "-new", "-key", "ca.key", "-subj", "/CN=CA 1", "-out", "ca.csr");
  writeFileSync(path("ca.ext"), "basicConstraints=critical,CA:TRUE,pathlen:0\n");
  openssl(
    ...["x509", "-req", "-in", "ca.csr", "-CA", "root.pem", "-CAkey", "root.key", "-CAcreateserial"],
    ...["-days", "3650", "-extfile", "ca.ext", "-out", "ca.pem"],
  );
  const der = (name: string) => new X509Certificate(readFileSync(path(name))).raw;

  return {
    root: readFileSync(path("root.pem"), "utf8"),
    attest(options: {
      appId: string;
      clientDataHash: Buffer;
      environment?: string;
      counter?: number;
      credentialId?: Buffer;
    }) {
      key("leaf.key", "prime256v1");
      openssl("req", "-new", "-key", "leaf.key", "-subj", "/CN=leaf", "-out", "leaf.csr");
      const spki = openssl("ec", "-in", "leaf.key", "-pubout", "-outform", "DER");
      const keyId = sha256(spki.subarray(-65));
      const counter = Buffer.alloc(4);
      counter.writeUInt32BE(options.counter ?? 0);
      const environment = Buffer.alloc(16);
      environment.write(options.environment ?? "appattest");
      const authData = Buffer.concat([
        sha256(Buffer.from(options.appId)),
        Buffer.from([0x40]),
        counter,
        environment,
        Buffer.from([0, 32]),
        options.credentialId ?? keyId,
      ]);
      const nonce = sha256(authData, options.clientDataHash).toString("hex");
      writeFileSync(path("leaf.ext"), `1.2.840.113635.100.8.2=DER:3024A1220420${nonce}\n`);
      openssl(
        ...["x509", "-req", "-in", "leaf.csr", "-CA", "ca.pem", "-CAkey", "ca.key", "-CAcreateserial"],
        ...["-days", "3", "-extfile", "leaf.ext", "-out", "leaf.pem"],
      );
      const statement = map([
        ["x5c", Buffer.concat([head(4, 2), bytes(der("leaf.pem")), bytes(der("ca.pem"))])],
        ["receipt", bytes(Buffer.from("receipt"))],
      ]);
      const attestation = map([
        ["fmt", text("apple-appattest")],
        ["attStmt", statement],
        ["authData", bytes(authData)],
      ]);
      return { keyId, attestation };
    },
  };
}
