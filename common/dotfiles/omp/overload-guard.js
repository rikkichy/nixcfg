import { dlopen } from "bun:ffi";
import { readFileSync } from "node:fs";
import { totalmem } from "node:os";

const gib = 2 ** 30;
// Calibration knobs. Linux uses the matching values in the omp launcher (common/modules/shell.nix).
export const limits = { memory: totalmem() / 2, pressureFloor: gib, processes: 1024 };
const pollMs = 100;

const size = (bytes) => `${(bytes / gib).toFixed(1)} GiB`;

/** Pick the agent tasks to stop. A unit is one process subtree started by OMP. */
export function choose(units, selfBytes, pressure, { memory, pressureFloor, processes } = limits) {
  const count = units.reduce((n, unit) => n + unit.pids.length, 0);
  if (count > processes) {
    const unit = units.reduce((a, b) => (b.pids.length > a.pids.length ? b : a));
    return { stop: [unit], abort: false, reason: `agent tasks started ${count} processes (limit ${processes})` };
  }
  const largest = [...units].sort((a, b) => b.bytes - a.bytes);
  let total = units.reduce((n, unit) => n + unit.bytes, selfBytes);
  if (total > memory) {
    const reason = `agent tasks use ${size(total)} of memory (limit ${size(memory)})`;
    const stop = [];
    for (const unit of largest) {
      if (total <= memory) break;
      stop.push(unit);
      total -= unit.bytes;
    }
    return { stop, abort: total > memory, reason };
  }
  if (pressure && largest[0]?.bytes >= pressureFloor) {
    return { stop: [largest[0]], abort: false, reason: `macOS reports memory pressure and this task uses ${size(largest[0].bytes)}` };
  }
}

/** macOS process accounting through libproc; no root needed for the user's own processes. */
export function libproc() {
  const { symbols: c } = dlopen("/usr/lib/libSystem.B.dylib", {
    proc_listchildpids: { args: ["i32", "ptr", "i32"], returns: "i32" },
    proc_pid_rusage: { args: ["i32", "i32", "ptr"], returns: "i32" },
    setpriority: { args: ["i32", "u32", "i32"], returns: "i32" },
    sysctlbyname: { args: ["ptr", "ptr", "ptr", "ptr", "u64"], returns: "i32" },
  });
  const pids = new Int32Array(4096);
  const info = new BigUint64Array(16);
  const pressureName = Buffer.from("kern.memorystatus_vm_pressure_level\0");
  const level = new Int32Array(1);
  const levelSize = new BigUint64Array(1);
  return {
    children(pid) {
      const n = c.proc_listchildpids(pid, pids, pids.byteLength);
      return n > 0 ? [...pids.subarray(0, n)] : [];
    },
    // rusage_info_v0: phys_footprint (Activity Monitor's Memory) and the start time that detects pid reuse.
    usage: (pid) => (c.proc_pid_rusage(pid, 0, info) === 0 ? { bytes: Number(info[9]), start: info[10] } : undefined),
    // PRIO_DARWIN_PROCESS, PRIO_DARWIN_BG: efficiency cores and throttled disk I/O, inherited by children.
    background: (pid) => c.setpriority(4, pid, 0x1000),
    pressure() {
      levelSize[0] = 4n;
      if (c.sysctlbyname(pressureName, level, levelSize, null, 0) !== 0) throw new Error("cannot read macOS memory pressure");
      return level[0] >= 2;
    },
  };
}

// Pids seen under OMP, kept until they exit so that a task cannot escape by detaching from its parent.
const tracked = new Map();

function sample(proc) {
  const units = [];
  const seen = new Set([process.pid]);
  const walk = (root) => {
    const unit = { root, pids: [], bytes: 0 };
    for (const stack = [root]; stack.length; ) {
      const pid = stack.pop();
      if (seen.has(pid)) continue;
      seen.add(pid);
      const usage = proc.usage(pid);
      if (!usage) continue;
      if (tracked.get(pid) !== usage.start) {
        tracked.set(pid, usage.start);
        proc.background(pid);
      }
      unit.pids.push(pid);
      unit.bytes += usage.bytes;
      stack.push(...proc.children(pid));
    }
    if (unit.pids.length) units.push(unit);
  };
  for (const pid of proc.children(process.pid)) walk(pid);
  for (const [pid, start] of tracked) {
    if (seen.has(pid)) continue;
    if (proc.usage(pid)?.start === start) walk(pid);
    else tracked.delete(pid);
  }
  return units;
}

export function enforce(proc, options = limits) {
  const units = sample(proc);
  const decision = choose(units, proc.usage(process.pid).bytes, proc.pressure(), options);
  if (!decision) return;
  let failed = 0;
  for (const { pids } of decision.stop) {
    for (const pid of pids) {
      try {
        process.kill(pid, "SIGKILL");
      } catch (error) {
        if (error.code !== "ESRCH") failed++;
      }
      tracked.delete(pid);
    }
  }
  return { ...decision, failed };
}

function cgroupLimited() {
  const path = /^0::(.*)$/m.exec(readFileSync("/proc/self/cgroup", "utf8"))?.[1];
  return path !== undefined && readFileSync(`/sys/fs/cgroup${path}/memory.max`, "utf8").trim() !== "max";
}

// One supervisor per OMP process; every session, subagents included, registers for reports.
const sessions = new Map();
let started = false;
let failure;

function report({ stop, abort, reason, failed }) {
  const count = stop.reduce((n, unit) => n + unit.pids.length, 0);
  const text = `Resource limit: killed ${count} agent process(es) because ${reason}.` +
    (failed ? ` ${failed} process(es) could not be killed.` : "") +
    (abort ? " OMP itself is over the limit, so the turn was aborted." : "") +
    " Do not rerun the task unchanged. Reduce its input, parallelism, or thread count.";
  for (const [pi, ctx] of sessions) {
    ctx.ui.notify(text, "warning");
    if (abort) ctx.abort();
    pi.sendMessage({ customType: "resource-limit", content: text, display: true }, { deliverAs: ctx.isIdle() ? "nextTurn" : "aside" });
  }
}

function start() {
  if (started) return;
  started = true;
  try {
    if (process.platform === "linux") {
      if (!cgroupLimited()) failure = "OMP is not running in a memory-limited systemd scope. Start it with the managed omp launcher";
    } else if (process.platform === "darwin") {
      const proc = libproc();
      const timer = setInterval(() => {
        try {
          const result = enforce(proc);
          if (result) report(result);
        } catch (error) {
          failure = `the resource supervisor stopped: ${error.message}`;
          clearInterval(timer);
          for (const ctx of sessions.values()) ctx.ui.notify(`Resource limit: ${failure}. Tools are blocked.`, "error");
        }
      }, pollMs);
      timer.unref();
    } else {
      failure = `no resource limiter exists for ${process.platform}`;
    }
  } catch (error) {
    failure = `the resource supervisor could not start: ${error.message}`;
  }
}

export default function (pi) {
  start();
  pi.on("session_start", (_, ctx) => {
    sessions.set(pi, ctx);
    if (failure) ctx.ui.notify(`Resource limit: ${failure}. Tools are blocked.`, "error");
  });
  pi.on("session_shutdown", () => sessions.delete(pi));
  pi.on("tool_call", (_, ctx) => {
    sessions.set(pi, ctx);
    if (failure) return { block: true, reason: `Resource limits are not enforced: ${failure}. Ask the operator to fix this. Do not work around it.` };
  });
}
