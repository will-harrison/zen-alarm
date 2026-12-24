import sharp from "sharp";

// Of all the formats the library reads, only JPEG stays switched on.
sharp.block({ operation: ["VipsForeignLoad"] });
sharp.unblock({ operation: ["VipsForeignLoadJpegBuffer"] });
sharp.concurrency(1);

/** The same picture, decoded and encoded again so only its pixels remain. Undefined if it isn't a whole JPEG. */
export async function cleanPicture(input: Buffer): Promise<Buffer | undefined> {
  try {
    return await sharp(input, { limitInputPixels: 20_000_000, failOn: "warning" })
      .jpeg({ quality: 80 })
      .toBuffer();
  } catch {
    return undefined;
  }
}
