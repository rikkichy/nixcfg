import { existsSync } from "node:fs";
import { cpus, totalmem } from "node:os";

function executionContext(
  env = process.env,
  hasContainerMarker = existsSync("/.dockerenv") || existsSync("/run/.containerenv"),
): string {
  const ssh = Boolean(env.SSH_CONNECTION || env.SSH_CLIENT || env.SSH_TTY);
  const container = Boolean(env.container || hasContainerMarker);
  if (container) return ssh ? "container + SSH" : "container";
  return ssh ? "SSH" : "local (no SSH/container indicators detected)";
}

await new Response(Bun.stdin).text();

const cores = cpus();
const context = `# Execution context

- Execution context: ${executionContext()}
- CPU: ${cores[0]?.model.trim() || "unknown model"} (${cores.length || "unknown"} logical cores)
- Memory: ${(totalmem() / 2 ** 30).toFixed(1)} GiB total RAM

This classification uses launch-time environment and container-file indicators,
not connection/authentication proof or a remote tool target. A configured desktop
does not establish an active GUI session.`;

process.stdout.write(`${JSON.stringify({
  injectSteps: [
    {
      systemMessage: {
        systemMessage: context,
      },
    },
  ],
})}\n`);
