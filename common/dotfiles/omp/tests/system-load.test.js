import { expect, test } from "bun:test";
import register from "../system-load.js";

test("report real CPU, memory, and process load", async () => {
  let tool;
  register({ zod: { object: () => ({}) }, registerTool: (definition) => (tool = definition) });
  const text = (await tool.execute()).content[0].text;
  expect(text).toMatch(/^CPU: \d+ cores.*\d+% busy/m);
  expect(text).toMatch(/^Memory: [\d.]+ GiB total, (?!unknown)\S+ (free|available)/m);
  expect(text).toMatch(/^Largest processes: \S+ \(pid \d+\)/m);
  if (process.platform === "darwin") {
    expect(text).toMatch(/pressure (normal|warning|critical)/);
    const tiers = Bun.spawnSync([
      "/usr/sbin/sysctl", "-n", "hw.perflevel0.name", "hw.perflevel0.physicalcpu",
      "hw.perflevel1.name", "hw.perflevel1.physicalcpu",
    ]);
    if (tiers.exitCode === 0) {
      const [firstName, firstCount, secondName, secondCount] = tiers.stdout.toString().trim().split("\n");
      expect(text.split("\n")[0]).toContain(`(${firstCount} ${firstName}, ${secondCount} ${secondName}`);
    }
  }
});
