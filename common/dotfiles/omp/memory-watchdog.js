import { dlopen } from "bun:ffi";

const pollMs = 250;
// Under memory pressure, kill OMP's largest task only if it uses at least this much.
const minimumBytes = 2 ** 30;

export function libproc() {
  const { symbols: c } = dlopen("/usr/lib/libSystem.B.dylib", {
    proc_listchildpids: { args: ["i32", "ptr", "i32"], returns: "i32" },
    proc_pid_rusage: { args: ["i32", "i32", "ptr"], returns: "i32" },
    sysctlbyname: { args: ["ptr", "ptr", "ptr", "ptr", "u64"], returns: "i32" },
    setpriority: { args: ["i32", "u32", "i32"], returns: "i32" },
  });
  const pids = new Int32Array(4096);
  const usage = new BigUint64Array(16);
  const name = Buffer.from("kern.memorystatus_vm_pressure_level\0");
  const level = new Int32Array(1);
  const levelSize = new BigUint64Array(1);
  return {
    children(pid) {
      const n = c.proc_listchildpids(pid, pids, pids.byteLength);
      return n > 0 ? [...pids.subarray(0, n)] : [];
    },
    // phys_footprint from rusage_info_v0: the Memory column in Activity Monitor.
    footprint: (pid) => (c.proc_pid_rusage(pid, 0, usage) === 0 ? Number(usage[9]) : undefined),
    // PRIO_DARWIN_PROCESS, PRIO_DARWIN_BG: efficiency cores and low disk priority. OMP's native
    // shell does not pass a launcher's policy to its children, so each child gets it here.
    background: (pid) => c.setpriority(4, pid, 0x1000),
    pressure() {
      levelSize[0] = 4n;
      if (c.sysctlbyname(name, level, levelSize, null, 0) !== 0) throw new Error("cannot read macOS memory pressure");
      return level[0] >= 2;
    },
  };
}

/** Each child of OMP with all its descendants, moved to background, largest memory footprint first. */
export function tasks(proc, root = process.pid) {
  return proc.children(root).map((pid) => {
    const task = { pids: [], bytes: 0 };
    for (const stack = [pid]; stack.length; ) {
      const next = stack.pop();
      const bytes = proc.footprint(next);
      if (bytes === undefined) continue;
      proc.background(next);
      task.pids.push(next);
      task.bytes += bytes;
      stack.push(...proc.children(next));
    }
    return task;
  }).sort((a, b) => b.bytes - a.bytes);
}

/** Move OMP's tasks to background; kill the largest when macOS reports memory pressure. */
export function check(proc) {
  const [task] = tasks(proc);
  if (!proc.pressure() || !task || task.bytes < minimumBytes) return;
  task.failed = 0;
  for (const pid of task.pids) {
    try {
      process.kill(pid, "SIGKILL");
    } catch (error) {
      if (error.code !== "ESRCH") task.failed++;
    }
  }
  return task;
}

// One watchdog per OMP process; every session, subagents included, gets its reports.
const sessions = new Map();
let started = false;
let failure;

function report({ pids, bytes, failed }) {
  const text = `Memory watchdog: macOS reported memory pressure, so I killed the largest task (${pids.length} process(es), ${(bytes / 2 ** 30).toFixed(1)} GiB).` +
    (failed ? ` ${failed} process(es) could not be killed.` : "") +
    " Do not rerun it unchanged. Use a smaller input, less parallelism, or fewer threads.";
  for (const [pi, ctx] of sessions) {
    ctx.ui.notify(text, "warning");
    pi.sendMessage({ customType: "memory-watchdog", content: text, display: true }, { deliverAs: ctx.isIdle() ? "nextTurn" : "aside" });
  }
}

function start() {
  if (started) return;
  started = true;
  try {
    const proc = libproc();
    const timer = setInterval(() => {
      try {
        const killed = check(proc);
        if (killed) report(killed);
      } catch (error) {
        failure = error.message;
        clearInterval(timer);
        for (const ctx of sessions.values()) ctx.ui.notify(`Memory watchdog stopped: ${failure}. Tools are blocked.`, "error");
      }
    }, pollMs);
    timer.unref();
  } catch (error) {
    failure = error.message;
  }
}

export default function (pi) {
  start();
  pi.on("session_start", (_, ctx) => {
    sessions.set(pi, ctx);
    if (failure) ctx.ui.notify(`Memory watchdog is not running: ${failure}. Tools are blocked.`, "error");
  });
  pi.on("session_shutdown", () => sessions.delete(pi));
  pi.on("tool_call", (_, ctx) => {
    sessions.set(pi, ctx);
    if (failure) return { block: true, reason: `The memory watchdog is not running: ${failure}. Ask the operator to fix it. Do not work around it.` };
  });
}
