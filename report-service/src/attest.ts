import { createHash, X509Certificate } from "node:crypto";
import { decodeCbor } from "./cbor.ts";

/** Apple App Attestation Root CA, valid to 2045. It signs the certificates in Apple's published example. */
export const APPLE_ROOT = `
-----BEGIN CERTIFICATE-----
MIICITCCAaegAwIBAgIQC/O+DvHN0uD7jG5yH2IXmDAKBggqhkjOPQQDAzBSMSYw
JAYDVQQDDB1BcHBsZSBBcHAgQXR0ZXN0YXRpb24gUm9vdCBDQTETMBEGA1UECgwK
QXBwbGUgSW5jLjETMBEGA1UECAwKQ2FsaWZvcm5pYTAeFw0yMDAzMTgxODMyNTNa
Fw00NTAzMTUwMDAwMDBaMFIxJjAkBgNVBAMMHUFwcGxlIEFwcCBBdHRlc3RhdGlv
biBSb290IENBMRMwEQYDVQQKDApBcHBsZSBJbmMuMRMwEQYDVQQIDApDYWxpZm9y
bmlhMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAERTHhmLW07ATaFQIEVwTtT4dyctdh
NbJhFs/Ii2FdCgAHGbpphY3+d8qjuDngIN3WVhQUBHAoMeQ/cLiP1sOUtgjqK9au
Yen1mMEvRq9Sk3Jm5X8U62H+xTD3FE9TgS41o0IwQDAPBgNVHRMBAf8EBTADAQH/
MB0GA1UdDgQWBBSskRBTM72+aEH/pwyp5frq5eWKoTAOBgNVHQ8BAf8EBAMCAQYw
CgYIKoZIzj0EAwMDaAAwZQIwQgFGnByvsiVbpTKwSga0kP0e8EeDS4+sQmTvb7vn
53O5+FRXgeLhpJ06ysC5PrOyAjEAp5U4xDgEgllF7En3VcE3iexZZtKeYnpqtijV
oyFraWVIyd/dganmrduC1bmTBGwD
-----END CERTIFICATE-----
`;

const PRODUCTION = Buffer.from("appattest\0\0\0\0\0\0\0");

// The certificate extension 1.2.840.113635.100.8.2, down to the 32-byte nonce it holds.
const NONCE_EXTENSION = Buffer.from("06092a864886f7636408020426" + "3024a1220420", "hex");

const sha256 = (...parts: Uint8Array[]) => {
  const hash = createHash("sha256");
  for (const part of parts) hash.update(part);
  return hash.digest();
};

function need(condition: boolean, reason: string): asserts condition {
  if (!condition) throw new Error(reason);
}

export type Attested = {
  attestation: Uint8Array;
  keyId: Uint8Array;
  /** What the app asked Apple to vouch for. */
  clientDataHash: Uint8Array;
  /** Team ID, a dot, and the bundle ID. */
  appId: string;
  root: string;
  now: Date;
};

/** Whether Apple vouches that this app, unmodified, on a real device, sent exactly this data. */
export function isAttested(input: Attested): boolean {
  try {
    check(input);
    return true;
  } catch {
    return false;
  }
}

// The steps, in order, of Apple's "Validating apps that connect to your server".
// PQ-TODO: Apple signs with ECDSA only. Move to its post-quantum option when there is one.
function check({ attestation, keyId, clientDataHash, appId, root, now }: Attested): void {
  const object = decodeCbor(attestation);
  need(object instanceof Map && object.get("fmt") === "apple-appattest", "format");
  const statement = object.get("attStmt");
  const authData = object.get("authData");
  need(statement instanceof Map && authData instanceof Uint8Array, "shape");
  const chain = statement.get("x5c");
  need(Array.isArray(chain) && chain.length === 2, "chain");
  const [leafBytes, authorityBytes] = chain;
  need(leafBytes instanceof Uint8Array && authorityBytes instanceof Uint8Array, "certificates");

  const rootCertificate = new X509Certificate(root);
  const authority = new X509Certificate(authorityBytes);
  const leaf = new X509Certificate(leafBytes);
  need(authority.ca && authority.checkIssued(rootCertificate), "authority");
  need(authority.verify(rootCertificate.publicKey), "authority signature");
  need(leaf.checkIssued(authority) && leaf.verify(authority.publicKey), "leaf signature");
  for (const certificate of [leaf, authority]) {
    need(certificate.validFromDate <= now && now <= certificate.validToDate, "dates");
  }

  // Apple writes the leaf, so its one nonce extension can be found by its fixed bytes.
  const raw = leaf.raw;
  const at = raw.indexOf(NONCE_EXTENSION);
  need(at >= 0 && raw.indexOf(NONCE_EXTENSION, at + 1) < 0, "nonce extension");
  const nonce = raw.subarray(at + NONCE_EXTENSION.length, at + NONCE_EXTENSION.length + 32);
  need(nonce.equals(sha256(authData, clientDataHash)), "nonce");

  const { x, y } = leaf.publicKey.export({ format: "jwk" });
  need(typeof x === "string" && typeof y === "string", "key");
  const point = [Buffer.from([4]), Buffer.from(x, "base64url"), Buffer.from(y, "base64url")];
  need(sha256(...point).equals(keyId), "key id");

  const fields = Buffer.from(authData);
  need(fields.subarray(0, 32).equals(sha256(Buffer.from(appId))), "app");
  need(fields.readUInt32BE(33) === 0, "counter");
  need(fields.subarray(37, 53).equals(PRODUCTION), "environment");
  need(fields.readUInt16BE(53) === 32 && fields.subarray(55, 87).equals(keyId), "credential");
}
