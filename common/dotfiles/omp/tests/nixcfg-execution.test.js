import { expect, test } from "bun:test";
import { cpus } from "node:os";
import register from "../nixcfg-execution.js";

test("append baseline hardware information to the startup prompt", () => {
  const hooks = {};
  register({ on: (event, handler) => (hooks[event] = handler) });
  const cores = cpus();

  const { systemPrompt } = hooks.before_agent_start({ systemPrompt: ["Existing instructions"] });
  const [existing, context] = systemPrompt;
  expect(existing).toBe("Existing instructions");
  expect(context).toMatch(/^- Execution context: .+/m);
  expect(context.split("\n")).toContain(`- CPU: ${cores[0].model.trim()} (${cores.length} logical cores)`);
  expect(context).toMatch(/^- Memory: [1-9]\d*\.\d GiB total RAM$/m);
});
