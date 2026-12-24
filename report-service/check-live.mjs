// Usage: node check-live.mjs <host> [address]
// Checks that the service answers over TLS 1.3 with the hybrid post-quantum key exchange, and refuses junk.
import { request } from "node:https";

const [host, address = host] = process.argv.slice(2);

function ask(method, path, headers = {}) {
  return new Promise((resolve, reject) => {
    const options = {
      ...{ host: address, servername: host, method, path, headers: { host, ...headers } },
      // Offering nothing else means the connection only works if the server has it.
      ecdhCurve: "X25519MLKEM768",
      minVersion: "TLSv1.3",
      agent: false,
      rejectUnauthorized: !process.env.ALLOW_TEST_CERTIFICATE,
    };
    const asked = request(options, (response) => {
      response.resume();
      resolve(response.statusCode);
    });
    asked.on("error", reject).end();
  });
}

const expected = [
  ["GET", "/health", 200],
  ["GET", "/v1/challenge", 200],
  ["POST", "/v1/reports", 401],
  ["GET", "/", 404],
];
for (const [method, path, status] of expected) {
  const got = await ask(method, path);
  console.log(`${method} ${path}: ${got}`);
  if (got !== status) throw new Error(`expected ${status}`);
}
console.log("Reached over TLS 1.3 with X25519MLKEM768");
