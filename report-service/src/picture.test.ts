import sharp from "sharp";
import { describe, expect, it } from "vitest";
import { cleanPicture } from "./picture.ts";

const blank = (width: number, height: number) =>
  sharp({ create: { width, height, channels: 3, background: "#1d3a5a" } });

describe("cleanPicture", () => {
  it("keeps the size and drops every kind of metadata", async () => {
    const input = await blank(1206, 2622)
      .withExif({ IFD0: { Artist: "SECRET-NAME" }, IFD3: { GPSLatitude: "36/1 9/1 0/1" } })
      .withXmp("<x>SECRET-XMP</x>")
      .jpeg()
      .toBuffer();
    expect(input.includes("SECRET-NAME")).toBe(true);
    const output = await cleanPicture(input);
    const meta = await sharp(output).metadata();
    expect([meta.format, meta.width, meta.height]).toEqual(["jpeg", 1206, 2622]);
    expect([meta.exif, meta.xmp, meta.iptc]).toEqual([undefined, undefined, undefined]);
    expect(output?.includes("SECRET")).toBe(false);
  });
  it("drops anything hidden after the picture", async () => {
    const input = Buffer.concat([await blank(10, 10).jpeg().toBuffer(), Buffer.from("PK-HIDDEN-FILE")]);
    expect((await cleanPicture(input))?.includes("HIDDEN")).toBe(false);
  });
  it("accepts the largest iPad screen", async () =>
    expect(await cleanPicture(await blank(2064, 2752).jpeg().toBuffer())).toBeTruthy());
  it("refuses more pixels than any screen", async () =>
    expect(await cleanPicture(await blank(5000, 5000).jpeg().toBuffer())).toBeUndefined());
  it("refuses other kinds of file, even with a picture inside", async () => {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="9" height="9"/>';
    const others = [await blank(9, 9).png().toBuffer(), await blank(9, 9).webp().toBuffer()];
    for (const input of [...others, Buffer.from(svg), Buffer.from("GIF89a"), Buffer.alloc(0)]) {
      expect(await cleanPicture(input)).toBeUndefined();
    }
  });
  it("refuses a cut-off picture", async () => {
    const whole = await blank(500, 500).jpeg().toBuffer();
    expect(await cleanPicture(whole.subarray(0, whole.length / 2))).toBeUndefined();
  });
});
