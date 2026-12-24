export type Cbor = Uint8Array | string | Cbor[] | Map<string, Cbor>;

/**
 * Reads the part of CBOR that an attestation uses: byte strings, text, arrays and
 * maps with text keys, all of stated length. Throws on anything else.
 */
export function decodeCbor(input: Uint8Array): Cbor {
  const view = new DataView(input.buffer, input.byteOffset, input.byteLength);
  let at = 0;

  function length(info: number): number {
    if (info < 24) return info;
    const size = { 24: 1, 25: 2, 26: 4 }[info];
    if (!size) throw new Error("Unsupported CBOR length");
    const value = size === 1 ? view.getUint8(at) : size === 2 ? view.getUint16(at) : view.getUint32(at);
    at += size;
    return value;
  }
  function take(count: number): Uint8Array {
    if (at + count > input.length) throw new Error("CBOR ends early");
    at += count;
    return input.subarray(at - count, at);
  }
  function item(depth: number): Cbor {
    if (depth > 4) throw new Error("CBOR too deep");
    const first = view.getUint8(at++);
    const count = length(first & 31);
    switch (first >> 5) {
      case 2:
        return take(count);
      case 3:
        return Buffer.from(take(count)).toString("utf8");
      case 4: {
        const list: Cbor[] = [];
        for (let i = 0; i < count; i++) list.push(item(depth + 1));
        return list;
      }
      case 5: {
        const map = new Map<string, Cbor>();
        for (let i = 0; i < count; i++) {
          const key = item(depth + 1);
          if (typeof key !== "string" || map.has(key)) throw new Error("Unexpected CBOR key");
          map.set(key, item(depth + 1));
        }
        return map;
      }
      default:
        throw new Error("Unsupported CBOR type");
    }
  }

  const value = item(0);
  if (at !== input.length) throw new Error("Bytes left after CBOR");
  return value;
}
