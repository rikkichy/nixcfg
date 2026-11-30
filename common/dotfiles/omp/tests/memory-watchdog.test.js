import { expect, test } from "bun:test";
import { check, libproc, tasks } from "../memory-watchdog.js";

const gib = 2 ** 30;

test("group each OMP child with its descendants, background them, and pick the largest", () => {
  const tree = { 1: [10, 20], 10: [11], 20: [] };
  const size = { 10: 0.5 * gib, 11: 1 * gib, 20: 1.2 * gib };
  const backgrounded = [];
  const proc = { children: (pid) => tree[pid] ?? [], footprint: (pid) => size[pid], background: (pid) => backgrounded.push(pid) };
  expect(tasks(proc, 1)).toEqual([{ pids: [10, 11], bytes: 1.5 * gib }, { pids: [20], bytes: 1.2 * gib }]);
  expect(backgrounded.sort()).toEqual([10, 11, 20]);
});

test.skipIf(process.platform !== "darwin")("background real tasks and kill only the largest under memory pressure", async () => {
  const real = libproc();
  const small = Bun.spawn(["/bin/sleep", "30"]);
  const hog = Bun.spawn(["/usr/bin/perl", "-e", '$x = "a" x 600_000_000; sleep 30']);
  try {
    await Bun.sleep(1500);
    expect(check({ ...real, pressure: () => false })).toBeUndefined();
    expect(Bun.spawnSync(["/bin/ps", "-o", "pri=", "-p", String(small.pid)]).stdout.toString().trim()).toBe("4");
    expect(check({ ...real, pressure: () => true })).toMatchObject({ pids: [hog.pid], failed: 0 });
    expect((await hog.exited, hog.signalCode)).toBe("SIGKILL");
    expect(small.killed).toBe(false);
  } finally {
    small.kill();
    hog.kill();
  }
});
