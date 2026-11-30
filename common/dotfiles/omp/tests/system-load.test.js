import { expect, test } from "bun:test";
import register from "../system-load.js";

test("report real CPU, memory, GPU, and process load", async () => {
  let tool;
  register({ zod: { object: () => ({}) }, registerTool: (definition) => (tool = definition) });
  const text = (await tool.execute()).content[0].text;
  expect(text).toMatch(/^CPU: \d+ cores.*\d+% busy/m);
  expect(text).toMatch(/^Memory: [\d.]+ GiB total, (?!unknown)\S+ (free|available)/m);
  expect(text).toMatch(/^GPU: /m);
  expect(text).toMatch(/^Largest processes: \S+ \(pid \d+\)/m);
  if (process.platform === "darwin") expect(text).toMatch(/pressure (normal|warning|critical)/);
  console.log(text);
});
