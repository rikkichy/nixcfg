import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { cpus } from "node:os";

function memoryPressure() {
  try {
    if (process.platform === "darwin") {
      const { status, stdout } = spawnSync("/usr/sbin/sysctl", ["-n", "kern.memorystatus_vm_pressure_level"], {
        encoding: "utf8", stdio: ["ignore", "pipe", "ignore"], timeout: 250, killSignal: "SIGKILL",
      });
      if (status === 0) {
        const level = stdout.trim();
        if (level === "1") return;
        if (level === "2" || level === "4") return "macOS reports elevated memory pressure";
      }
    } else if (process.platform === "linux") {
      const info = readFileSync("/proc/meminfo", "utf8");
      const total = Number(/^MemTotal:\s+(\d+) kB$/m.exec(info)?.[1]);
      const available = Number(/^MemAvailable:\s+(\d+) kB$/m.exec(info)?.[1]);
      if (total > 0 && Number.isFinite(available)) {
        if (available < Math.min(total / 8, 2 * 1024 * 1024)) return "Linux reports low available memory";
        return;
      }
    }
  } catch {
    // An unreadable pressure signal is not evidence that launching work is safe.
  }
  return "host memory pressure is unavailable";
}

function cpuTimes() {
  let idle = 0;
  let total = 0;
  for (const { times } of cpus()) {
    idle += times.idle;
    total += times.user + times.nice + times.sys + times.idle + times.irq;
  }
  return { idle, total };
}

const guarded = (name) => name === "bash" || name === "eval";
const jobList = (ctx) => ctx.getAsyncJobSnapshot()?.running.filter(({ type }) => guarded(type)) ?? [];
const intervalMs = 500;
const busySamplesToStop = 6;

// Accept samplers so the watchdog can be exercised without putting the host under load.
export default function (pi, readMemory = memoryPressure, readCpu = cpuTimes) {
  const admitted = new Map();
  let timer;
  let previousCpu;
  let busySamples = 0;
  let stopping = false;

  function resetCpu() {
    previousCpu = readCpu();
    busySamples = 0;
  }

  function poll(ctx) {
    const jobs = jobList(ctx);
    if (!admitted.size && !jobs.length) {
      ctx.clearTimer(timer);
      timer = undefined;
      stopping = false;
      return;
    }
    if (stopping) return;

    const cpu = readCpu();
    const elapsed = cpu.total - previousCpu.total;
    const idle = cpu.idle - previousCpu.idle;
    previousCpu = cpu;
    busySamples = elapsed > 0 && idle >= 0 && idle <= elapsed * 0.05 ? busySamples + 1 : 0;
    const reason = readMemory() ?? (busySamples >= busySamplesToStop ? "host CPU has stayed at least 95% busy" : undefined);
    if (!reason) return;

    stopping = true;
    for (const { id } of jobs) ctx.cancelAsyncJob(id);
    if (admitted.size) ctx.abort();
    ctx.ui.notify(`Overload guard: cancelling this session's shell and eval work because ${reason}.`, "warning");
  }

  pi.on("tool_call", ({ toolName, toolCallId, parentToolCallId }, ctx) => {
    if (!guarded(toolName)) return;
    const jobs = jobList(ctx);
    // An eval cell can use one native shell call, but not fan out several of them.
    const nestedShell = toolName === "bash" && admitted.size === 1 && admitted.get(parentToolCallId)?.name === "eval";
    if (jobs.length || (admitted.size && (stopping || !nestedShell))) {
      return { block: true, reason: "Overload guard: run one shell or eval workload at a time. Wait for it to finish; do not use another tool to run it concurrently." };
    }
    const reason = readMemory();
    if (reason) {
      return { block: true, reason: `Overload guard: ${reason}. Do not retry until the host recovers. Use a smaller input and limit threads when you resume.` };
    }
    if (!admitted.size) {
      stopping = false;
      resetCpu();
    }
    admitted.set(toolCallId, { name: toolName, parent: parentToolCallId });
    timer ??= ctx.setInterval(() => poll(ctx), intervalMs);
  });

  function release({ toolCallId }) {
    if (admitted.delete(toolCallId)) {
      for (const [id, { parent }] of admitted) {
        if (parent === toolCallId) admitted.delete(id);
      }
    }
  }

  // Result covers eval bridge calls. Execution end also covers denied or unstarted loop calls.
  pi.on("tool_result", release);
  pi.on("tool_execution_end", release);
  pi.on("agent_end", () => admitted.clear());
  pi.on("session_shutdown", (_, ctx) => {
    admitted.clear();
    if (timer !== undefined) ctx.clearTimer(timer);
    timer = undefined;
    stopping = false;
  });
}
