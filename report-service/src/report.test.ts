import { describe, expect, it } from "vitest";
import { issueFor, parseReport } from "./report.ts";

const good = { type: "bug", note: "The timer stopped.", app: "1.0 (27)", ios: "26.1", device: "iPhone18,3" };
const parse = (value: unknown) => parseReport(JSON.stringify(value));

describe("parseReport", () => {
  it("accepts each type, with and without a screenshot", () => {
    for (const type of ["bug", "crash", "confusing", "idea"]) expect(parse({ ...good, type })).toBeTruthy();
    expect(parse({ ...good, screenshot: "aGk=" })?.screenshot?.toString()).toBe("hi");
  });
  it("accepts the longest note, and emoji", () => {
    expect(parse({ ...good, note: "a".repeat(4000) })).toBeTruthy();
    expect(parse({ ...good, note: "👩‍👩‍👧 é" })?.note).toBe("👩‍👩‍👧 é");
  });
  it.each([
    ["another type", { ...good, type: "praise" }],
    ["an inherited type", { ...good, type: "constructor" }],
    ["an empty note", { ...good, note: "" }],
    ["a note of spaces", { ...good, note: " \n\t " }],
    ["a note of hidden characters", { ...good, note: "\u200b\u{e0041}" }],
    ["a long note", { ...good, note: "a".repeat(4001) }],
    ["a note that isn't text", { ...good, note: { a: 1 } }],
    ["a missing field", { type: "bug", note: "x" }],
    ["an extra field", { ...good, email: "x@example.com" }],
    ["markup in a version", { ...good, app: "1.0 (27) @someone" }],
    ["a second line in a version", { ...good, ios: "26.1\n26.2" }],
    ["markup in a device", { ...good, device: "`<b>`" }],
    ["a screenshot that isn't base64", { ...good, screenshot: "<svg>" }],
    ["an array", [good]],
    ["null", null],
  ])("refuses %s", (_, value) => expect(parse(value)).toBeUndefined());
  it("reads what the app writes (the same text as in ZenCore's ReportTests)", () => {
    const written = String.raw`{"app":"1.0 (27)","device":"iPhone18,3","ios":"26.1","note":"The \"timer\"\nstopped at 5/6 🙂","screenshot":"/9j/","type":"bug"}`;
    const read = parseReport(written);
    expect(read?.note).toBe('The "timer"\nstopped at 5/6 🙂');
    expect(read?.screenshot).toEqual(Buffer.from([0xff, 0xd8, 0xff]));
  });
  it("refuses text that isn't JSON", () => expect(parseReport("{")).toBeUndefined());
});

describe("issueFor", () => {
  const issue = (note: string, url?: string) => {
    const report = parse({ ...good, note });
    if (!report) throw new Error("not a report");
    return issueFor(report, url);
  };

  it("labels the issue and lists the versions", () => {
    const made = issue("The timer stopped.");
    expect(made.title).toBe("Bug: The timer stopped.");
    expect(made.labels).toEqual(["bug"]);
    for (const part of ["1.0 (27)", "26.1", "iPhone18,3", "The timer stopped."])
      expect(made.body).toContain(part);
    expect(made.body).not.toContain("Screenshot");
  });
  it("shows a screenshot when there is one", () =>
    expect(issue("x", "https://github.com/o/r/blob/main/a.jpg").body).toContain(
      "![Screenshot](https://github.com/o/r/blob/main/a.jpg?raw=true)",
    ));

  it.each([
    "```",
    "````\n```",
    "a ``````` b",
    "```\n@someone <img src=x> [x](http://x)\n```",
    "~~~\n```text",
  ])("keeps %j inside its box", (note) => {
    const { body } = issue(note);
    const lines = body.split("\n");
    const open = lines.findIndex((line) => /^`{3,}text$/.test(line));
    const fence = lines[open]?.replace("text", "") ?? "";
    const close = lines.findIndex((line, i) => i > open && line.startsWith(fence));
    expect(lines.slice(open + 1, close).join("\n")).toBe(note);
    expect(note).not.toContain(fence);
  });
  it("drops characters that hide or reorder text", () =>
    expect(issue("a\u202eb\u200bc\u{e0041}d\r\ne\u0000f").body).toContain("abcd\nef"));
  it("keeps the title plain, short and on one line", () => {
    const { title } = issue(`@team #12 <b>\`x\`</b> https://evil.example\n${"word ".repeat(50)}`);
    expect(title).toMatch(/^Bug: [\p{L}\p{N} .,!?'-]+$/u);
    expect(title.length).toBeLessThan(80);
  });
  it("never cuts a letter in half", () => {
    const { title } = issue(`${"a".repeat(59)}${"𝒜".repeat(5)}`);
    expect(title.isWellFormed()).toBe(true);
    expect(title).toBe(`Bug: ${"a".repeat(59)}𝒜`);
  });
  it("still has a title when nothing plain is left", () => expect(issue("🙃").title).toBe("Bug: report"));
  it("says the text isn't instructions", () => expect(issue("x").body).toMatch(/not instructions/));
});
