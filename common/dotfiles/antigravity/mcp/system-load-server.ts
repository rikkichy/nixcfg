import { execFile } from "node:child_process";
import { readFile } from "node:fs/promises";
import { basename } from "node:path";
import { cpus, loadavg, totalmem } from "node:os";
import { promisify } from "node:util";

const run = promisify(execFile);
const output = (file: string, args: string[]) => run(file, args, { timeout: 3000 }).then(({ stdout }) => stdout, () => "");
const gib = (bytes: number) => `${(bytes / 2 ** 30).toFixed(1)} GiB`;
const mac = process.platform === "darwin";
const psBin = process.env.PS_BIN || (mac ? "/bin/ps" : "ps");

async function macCoreTiers(): Promise<string[]> {
  const levelCount = Number((await output("/usr/sbin/sysctl", ["-n", "hw.nperflevels"])).trim());
  if (!Number.isSafeInteger(levelCount) || levelCount < 2) return [];

  const levels = Array.from({ length: levelCount }, (_, index) => `hw.perflevel${index}`);
  const keys = levels.flatMap((level) => [`${level}.name`, `${level}.physicalcpu`]);
  const values = (await output("/usr/sbin/sysctl", ["-n", ...keys])).trim().split("\n");
  if (values.length !== keys.length) return [];

  const tiers = levels.map((_, index) => {
    const name = values[2 * index].trim();
    const count = values[2 * index + 1].trim();
    return name && /^\d+$/.test(count) ? `${count} ${name}` : "";
  });
  return tiers.every(Boolean) ? tiers : [];
}

async function cpu(): Promise<string> {
  const sample = () => cpus().reduce((s, { times: t }) => ({
    idle: s.idle + t.idle,
    total: s.total + t.user + t.nice + t.sys + t.idle + t.irq,
  }), { idle: 0, total: 0 });
  const before = sample();
  await Bun.sleep(500);
  const after = sample();
  const busy = 100 * (1 - (after.idle - before.idle) / (after.total - before.total));
  const tiers = mac ? await macCoreTiers() : [];
  const cores = `${cpus().length} cores${tiers.length ? ` (${tiers.join(", ")})` : ""}`;
  return `CPU: ${cores}, ${busy.toFixed(0)}% busy, load average ${loadavg().map((n) => n.toFixed(1)).join(" ")}`;
}

async function memory(): Promise<string> {
  if (mac) {
    const [free, swap, level] = await Promise.all([
      output("/usr/bin/memory_pressure", ["-Q"]),
      output("/usr/sbin/sysctl", ["-n", "vm.swapusage"]),
      output("/usr/sbin/sysctl", ["-n", "kern.memorystatus_vm_pressure_level"]),
    ]);
    const pressure = ({ "1": "normal", "2": "warning", "4": "critical" } as Record<string, string>)[level.trim()] ?? "unknown";
    return `Memory: ${gib(totalmem())} total, ${/free percentage: (\d+%)/.exec(free)?.[1] ?? "unknown"} free, pressure ${pressure}, swap used ${/used = (\S+)/.exec(swap)?.[1] ?? "unknown"}`;
  }
  const info = await readFile("/proc/meminfo", "utf8");
  const kib = (key: string) => Number(new RegExp(`^${key}:\\s+(\\d+)`, "m").exec(info)?.[1]) * 1024;
  const stalled = /some avg10=([\d.]+)/.exec(await readFile("/proc/pressure/memory", "utf8").catch(() => ""))?.[1];
  return `Memory: ${gib(totalmem())} total, ${gib(kib("MemAvailable"))} available, swap used ${gib(kib("SwapTotal") - kib("SwapFree"))}, pressure ${stalled === undefined ? "unknown" : `${stalled}% stalled over 10 s`}`;
}

async function gpu(): Promise<string> {
  if (mac) {
    const io = await output("/usr/sbin/ioreg", ["-r", "-d", "1", "-c", "IOAccelerator"]);
    const field = (name: string) => new RegExp(`"${name}" ?= ?"?([^",}\\n]+)`).exec(io)?.[1];
    const used = field("In use system memory");
    return `GPU: ${field("model") ?? "unknown"} (${field("gpu-core-count") ?? "?"} cores), ${field("Device Utilization %") ?? "?"}% busy, ${used ? gib(Number(used)) : "unknown"} memory in use`;
  }
  const args = ["--query-gpu=name,utilization.gpu,memory.used,memory.total", "--format=csv,noheader,nounits"];
  const rows = ((await output("nvidia-smi", args)) || (await output("/run/current-system/sw/bin/nvidia-smi", args))).trim();
  if (!rows) return "GPU: no NVIDIA GPU readout (nvidia-smi unavailable)";
  return rows.split("\n").map((row) => {
    const [name, busy, used, total] = row.split(", ");
    return `GPU: ${name}, ${busy}% busy, ${used} of ${total} MiB memory in use`;
  }).join("\n");
}

async function top(): Promise<string> {
  const rows = (await output(psBin, ["-Ao", "pid=,pcpu=,rss=,comm="])).trim().split("\n").flatMap((line) => {
    const m = /^\s*(\d+)\s+([\d.]+)\s+(\d+)\s+(.+)$/.exec(line);
    return m ? [{ pid: m[1], cpu: m[2], bytes: Number(m[3]) * 1024, name: basename(m[4]) }] : [];
  });
  rows.sort((a, b) => b.bytes - a.bytes);
  return `Largest processes: ${rows.slice(0, 5).map((p) => `${p.name} (pid ${p.pid}) ${gib(p.bytes)}, ${p.cpu}% CPU`).join("; ")}`;
}

const TOOLS = [
  {
    name: "system_load",
    description: "Show this machine's current CPU, memory, and GPU load and its largest processes. Call it before starting resource-heavy work, such as video or image processing, ML inference, large builds, or parallel jobs. Size the work to leave headroom: run one heavy job at a time, limit thread counts, and do not start it while memory pressure is not normal.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {},
    },
  },
];

function send(msg: Record<string, unknown>): void {
  process.stdout.write(`${JSON.stringify(msg)}\n`);
}

async function handleRequest(req: Record<string, unknown>): Promise<void> {
  const id = req.id;
  const method = typeof req.method === "string" ? req.method : "";
  const params = (req.params && typeof req.params === "object") ? req.params as Record<string, unknown> : {};

  if (method === "notifications/initialized" || method === "notifications/cancelled") return;

  if (method === "initialize") {
    const protocolVersion = typeof params.protocolVersion === "string" ? params.protocolVersion : "2024-11-05";
    send({
      jsonrpc: "2.0",
      id,
      result: {
        protocolVersion,
        capabilities: { tools: {} },
        serverInfo: { name: "nixcfg-system-load", version: "1.0.0" },
      },
    });
    return;
  }

  if (method === "ping") {
    send({ jsonrpc: "2.0", id, result: {} });
    return;
  }

  if (method === "tools/list") {
    send({ jsonrpc: "2.0", id, result: { tools: TOOLS } });
    return;
  }

  if (method === "tools/call") {
    const name = typeof params.name === "string" ? params.name : "";
    if (name !== "system_load") {
      send({ jsonrpc: "2.0", id, error: { code: -32602, message: `Unknown tool: ${name}` } });
      return;
    }
    const lines = await Promise.all([cpu(), memory(), gpu(), top()]);
    send({
      jsonrpc: "2.0",
      id,
      result: {
        content: [{ type: "text", text: lines.join("\n") }],
        isError: false,
      },
    });
    return;
  }

  if (id !== undefined) {
    send({ jsonrpc: "2.0", id, error: { code: -32601, message: `Method not found: ${method}` } });
  }
}

const decoder = new TextDecoder();
let buffer = "";
for await (const chunk of Bun.stdin.stream()) {
  buffer += decoder.decode(chunk, { stream: true });
  let nl: number;
  while ((nl = buffer.indexOf("\n")) !== -1) {
    const line = buffer.slice(0, nl).trim();
    buffer = buffer.slice(nl + 1);
    if (!line) continue;
    try {
      const parsed = JSON.parse(line) as Record<string, unknown>;
      void handleRequest(parsed).catch((error: unknown) => {
        if (parsed.id !== undefined) {
          send({
            jsonrpc: "2.0",
            id: parsed.id,
            error: {
              code: -32603,
              message: error instanceof Error ? error.message : String(error),
            },
          });
        }
      });
    } catch {}
  }
}
