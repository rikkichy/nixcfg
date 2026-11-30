import { expect, test } from "bun:test";
import { choose, enforce, libproc } from "../overload-guard.js";

const gib = 2 ** 30;
const options = { memory: 8 * gib, pressureFloor: gib, processes: 10 };
const unit = (root, bytes, count = 1) => ({ root, bytes, pids: Array.from({ length: count }, (_, i) => root + i) });

test("stop the largest tasks until the agent fits its memory budget", () => {
  const units = [unit(100, 6 * gib), unit(200, 3 * gib), unit(300, 0.5 * gib)];
  expect(choose(units, 0.2 * gib, false, options)).toMatchObject({ stop: [units[0]], abort: false });
  expect(choose([unit(100, 4 * gib)], 9 * gib, false, options)).toMatchObject({ abort: true });
  expect(choose(units.slice(1), 0.2 * gib, false, options)).toBeUndefined();
});

test("stop process fan-out and large tasks under system memory pressure", () => {
  expect(choose([unit(100, gib, 2), unit(200, 0, 9)], 0, false, options).stop[0].root).toBe(200);
  expect(choose([unit(100, 2 * gib), unit(200, 3 * gib)], 0, true, options).stop[0].root).toBe(200);
  expect(choose([unit(100, 0.5 * gib)], 0, true, options)).toBeUndefined();
});

test.skipIf(process.platform !== "darwin")("tag real child processes as background and kill one over budget", async () => {
  const proc = libproc();
  const idle = Bun.spawn(["/bin/sleep", "30"]);
  const hog = Bun.spawn(["/usr/bin/perl", "-e", '$x = "a" x 300_000_000; sleep 30']);
  try {
    await Bun.sleep(1000);
    const self = proc.usage(process.pid).bytes;
    expect(enforce(proc, { memory: self + 200 * 2 ** 20, pressureFloor: Infinity, processes: 100 })).toMatchObject({ failed: 0 });
    expect((await hog.exited, hog.signalCode)).toBe("SIGKILL");
    expect(idle.killed).toBe(false);
    const priority = Bun.spawnSync(["/bin/ps", "-o", "pri=", "-p", String(idle.pid)]).stdout.toString().trim();
    expect(priority).toBe("4");
  } finally {
    idle.kill();
    hog.kill();
  }
});
