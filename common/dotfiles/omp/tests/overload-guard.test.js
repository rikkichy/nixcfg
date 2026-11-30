import { expect, test } from "bun:test";
import register from "../overload-guard.js";

function session() {
  const hooks = new Map();
  const cancelled = [];
  const warnings = [];
  let tick;
  let aborts = 0;
  let memory;
  let idle = 0;
  let total = 0;
  const ctx = {
    setInterval(callback) { tick = callback; return 1; },
    clearTimer() { tick = undefined; },
    getAsyncJobSnapshot() { return { running: ctx.jobs }; },
    jobs: [],
    cancelAsyncJob(id) { cancelled.push(id); },
    abort() { aborts++; },
    ui: { notify(message) { warnings.push(message); } },
  };
  register({ on: (event, handler) => hooks.set(event, handler) }, () => memory, () => ({ idle, total }));
  return {
    call(toolName, toolCallId, parentToolCallId) { return hooks.get("tool_call")({ toolName, toolCallId, parentToolCallId }, ctx); },
    end(event, toolCallId) { hooks.get(event)({ toolCallId }, ctx); },
    sample(idleTicks = 100) { idle += idleTicks; total += 100; tick?.(); },
    set pressure(reason) { memory = reason; },
    get aborts() { return aborts; },
    get watching() { return !!tick; },
    ctx, cancelled, warnings,
  };
}

test("block overlapping launch requests, allow one nested shell, and release on completion or denial", () => {
  const s = session();
  expect(s.call("eval", "cell")).toBeUndefined();
  expect(s.call("bash", "unrelated")).toMatchObject({ block: true });
  expect(s.call("bash", "first", "cell")).toBeUndefined();
  expect(s.call("bash", "second", "cell")).toMatchObject({ block: true });
  s.end("tool_result", "first");
  expect(s.call("bash", "second", "cell")).toBeUndefined();
  s.end("tool_execution_end", "cell");
  expect(s.call("bash", "next")).toBeUndefined();
  s.end("tool_execution_end", "next");
  s.sample();
  expect(s.watching).toBe(false);
});

test("refuse new work under pressure and cancel only session-owned shell or eval work", () => {
  const s = session();
  s.pressure = "macOS reports elevated memory pressure";
  expect(s.call("bash", "blocked")).toMatchObject({ block: true, reason: expect.stringContaining("memory pressure") });
  expect(s.call("read", "read")).toBeUndefined();
  s.pressure = undefined;
  expect(s.call("bash", "background-launch")).toBeUndefined();
  s.ctx.jobs = [{ id: "render", type: "bash" }, { id: "delegate", type: "task" }];
  s.end("tool_result", "background-launch");
  expect(s.call("bash", "overlap")).toMatchObject({ block: true });
  s.pressure = "macOS reports elevated memory pressure";
  s.sample();
  s.sample();
  expect(s.cancelled).toEqual(["render"]);
  expect(s.aborts).toBe(0);
  expect(s.warnings).toEqual([expect.stringContaining("memory pressure")]);
  s.ctx.jobs.shift();
  s.pressure = undefined;
  expect(s.call("bash", "recovered")).toBeUndefined();
});

test("cancel foreground work on the first pressure sample or sustained CPU saturation", () => {
  const s = session();
  expect(s.call("eval", "foreground")).toBeUndefined();
  for (let i = 0; i < 5; i++) s.sample(4);
  s.sample(50);
  for (let i = 0; i < 5; i++) s.sample(5);
  expect(s.aborts).toBe(0);
  s.sample(5);
  expect(s.aborts).toBe(1);
  expect(s.warnings[0]).toContain("95% busy");
  s.end("tool_execution_end", "foreground");
  expect(s.call("bash", "render")).toBeUndefined();
  s.pressure = "host memory pressure is unavailable";
  s.sample();
  expect(s.aborts).toBe(2);
  expect(s.warnings[1]).toContain("unavailable");
});
