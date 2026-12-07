import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { spawnSync } from "node:child_process";

const gitBin = process.env.GIT_BIN || "git";
const editTools = new Set([
  "write_file",
  "edit_file",
  "write_to_file",
  "replace_file_content",
  "multi_replace_file_content",
]);

function git(cwd: string, args: string[]): string | null {
  const result = spawnSync(gitBin, ["-C", cwd, ...args], {
    encoding: "utf8",
    timeout: 5000,
  });
  return result.status === 0 ? result.stdout : null;
}

function isNixcfgRepo(root: string): boolean {
  return (
    existsSync(join(root, "flake.nix")) &&
    existsSync(join(root, "AGENTS.md")) &&
    existsSync(join(root, "hosts/nix/default.nix")) &&
    existsSync(join(root, "docs/nix.md"))
  );
}

function isDocPath(rel: string): boolean {
  return (
    rel === "AGENTS.md" ||
    rel === "README.md" ||
    rel.startsWith("docs/") ||
    rel.endsWith("/AGENTS.md")
  );
}

function isCodePath(rel: string): boolean {
  if (isDocPath(rel)) return false;
  return (
    rel === "flake.nix" ||
    rel.endsWith(".nix") ||
    rel.startsWith("hosts/") ||
    rel.startsWith("common/") ||
    rel.startsWith("scripts/")
  );
}

function inspectTurn(
  transcriptPath: string,
  repoRoot: string,
): { mutated: boolean; ranCommand: boolean; editedPaths: Set<string> } {
  const editedPaths = new Set<string>();
  if (!transcriptPath || !existsSync(transcriptPath)) {
    return { mutated: true, ranCommand: true, editedPaths };
  }
  const lines = readFileSync(transcriptPath, "utf8").split("\n").filter(Boolean);
  let start = 0;
  for (let i = lines.length - 1; i >= 0; i--) {
    try {
      const entry = JSON.parse(lines[i]) as { type?: string };
      if (entry.type === "USER_INPUT") {
        start = i + 1;
        break;
      }
    } catch {}
  }
  let mutated = false;
  let ranCommand = false;
  for (let i = start; i < lines.length; i++) {
    let entry: { tool_calls?: Array<{ name?: string; args?: Record<string, unknown> }> };
    try {
      entry = JSON.parse(lines[i]);
    } catch {
      continue;
    }
    if (!Array.isArray(entry.tool_calls)) continue;
    for (const call of entry.tool_calls) {
      const name = call.name ?? "";
      if (name === "run_command") {
        ranCommand = true;
        const cmd = String(call.args?.CommandLine ?? call.args?.command ?? "");
        if (
          /(?:^|[\s;&|])(?:rm|mv|cp|git\s+(?:rm|mv|checkout|restore|reset|merge|pull)|install|tee|sed\s+-i|nix\s+flake\s+update)\b|(?:^|[\s;&|])nh\b[^\n;&|]*\s(?:--update(?:-input)?|-[uU])(?:\b|=)/.test(
            cmd,
          )
        ) {
          mutated = true;
        }
      } else if (editTools.has(name)) {
        mutated = true;
        const target = String(call.args?.Path ?? call.args?.TargetFile ?? "");
        if (target) {
          const rel = relative(repoRoot, resolve(target)).replaceAll("\\", "/");
          if (rel && !rel.startsWith("../")) editedPaths.add(rel);
        }
      }
    }
  }
  return { mutated, ranCommand, editedPaths };
}

function collectMarkdownFiles(root: string): string[] {
  const result: string[] = [];
  const walk = (dir: string) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      if (entry.name === ".git" || entry.name === "result" || entry.name.startsWith("result-")) continue;
      const full = join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
      } else if (entry.isFile() && entry.name.endsWith(".md")) {
        const rel = relative(root, full).replaceAll("\\", "/");
        if (isDocPath(rel)) result.push(full);
      }
    }
  };
  walk(root);
  return result;
}

function slugifyHeading(text: string): string {
  return text
    .replace(/\[([^\]]+)\]\([^)]*\)/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/[*_~]/g, "")
    .trim()
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s_-]/gu, "")
    .replace(/ /g, "-");
}

function extractAnchors(content: string): Set<string> {
  const anchors = new Set<string>();
  const counts = new Map<string, number>();
  let inFence = false;
  for (const line of content.split("\n")) {
    if (/^\s*```/.test(line)) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;
    const match = /^#{1,6}\s+(.+?)\s*#*\s*$/.exec(line);
    if (!match) continue;
    const base = slugifyHeading(match[1]);
    if (!base) continue;
    const seen = counts.get(base) ?? 0;
    counts.set(base, seen + 1);
    anchors.add(seen === 0 ? base : `${base}-${seen}`);
  }
  return anchors;
}

function checkDocs(root: string, deletedPaths: string[]): string[] {
  const issues: string[] = [];
  const mdFiles = collectMarkdownFiles(root);
  const anchorCache = new Map<string, Set<string>>();
  const getAnchors = (path: string): Set<string> => {
    let anchors = anchorCache.get(path);
    if (!anchors) {
      anchors = extractAnchors(readFileSync(path, "utf8"));
      anchorCache.set(path, anchors);
    }
    return anchors;
  };

  for (const file of mdFiles) {
    const relFile = relative(root, file).replaceAll("\\", "/");
    const content = readFileSync(file, "utf8");
    const lines = content.split("\n");
    let inFence = false;
    for (let index = 0; index < lines.length; index++) {
      const line = lines[index];
      if (/^\s*```/.test(line)) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      for (const match of line.matchAll(/!?\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g)) {
        const rawTarget = match[1];
        if (/^(?:[a-z][a-z\d+.-]*:|\/\/)/i.test(rawTarget)) continue;
        const hashIdx = rawTarget.indexOf("#");
        const pathPart = hashIdx === -1 ? rawTarget : rawTarget.slice(0, hashIdx);
        const anchor = hashIdx === -1 ? "" : rawTarget.slice(hashIdx + 1);
        const targetFile = pathPart ? resolve(dirname(file), pathPart) : file;
        if (!existsSync(targetFile)) {
          issues.push(`${relFile}:${index + 1}: broken link ${rawTarget}`);
          continue;
        }
        if (anchor && statSync(targetFile).isFile() && targetFile.endsWith(".md")) {
          if (!getAnchors(targetFile).has(anchor)) {
            issues.push(`${relFile}:${index + 1}: broken anchor ${rawTarget}`);
          }
        }
      }
      for (const deleted of deletedPaths) {
        if (line.includes(deleted)) {
          issues.push(`${relFile}:${index + 1}: references deleted path ${deleted}`);
        }
      }
    }
  }
  return issues;
}

function parseStatus(raw: string): { changed: string[]; deleted: string[] } {
  const changed: string[] = [];
  const deleted: string[] = [];
  for (const line of raw.split("\n")) {
    if (line.length < 4) continue;
    const code = line.slice(0, 2);
    const body = line.slice(3);
    if (code.includes("R")) {
      const [oldPath, newPath] = body.split(" -> ");
      if (oldPath) deleted.push(oldPath);
      if (newPath) changed.push(newPath);
    } else if (code.includes("D")) {
      deleted.push(body);
      changed.push(body);
    } else {
      changed.push(body);
    }
  }
  return { changed, deleted };
}

function emit(payload: Record<string, unknown>): never {
  process.stdout.write(`${JSON.stringify(payload)}\n`);
  process.exit(0);
}

const rawInput = await new Response(Bun.stdin).text();
let input: Record<string, unknown> = {};
try {
  input = rawInput.trim() ? JSON.parse(rawInput) as Record<string, unknown> : {};
} catch {
  emit({});
}

if (input.terminationReason !== "NO_TOOL_CALL") emit({});
const executionNum = typeof input.executionNum === "number" ? input.executionNum : 0;
if (executionNum > 2) emit({});

const workspacePaths = Array.isArray(input.workspacePaths) ? input.workspacePaths : [];
const candidateDir =
  (typeof input.cwd === "string" && input.cwd) ||
  (typeof workspacePaths[0] === "string" && workspacePaths[0]) ||
  "";
if (!candidateDir || !existsSync(candidateDir)) emit({});

const root = git(candidateDir, ["rev-parse", "--show-toplevel"])?.trim();
if (!root || !isNixcfgRepo(root)) emit({});

const transcriptPath = typeof input.transcriptPath === "string" ? input.transcriptPath : "";
const turn = inspectTurn(transcriptPath, root);
if (!turn.mutated) emit({});

const statusRaw = git(root, ["status", "--porcelain"]);
if (!statusRaw || !statusRaw.trim()) emit({});
const status = parseStatus(statusRaw);

const issues = checkDocs(root, status.deleted);
if (issues.length > 0) {
  emit({
    decision: "continue",
    reason: `Fix stale documentation references before finishing:\n${issues.slice(0, 15).map((item) => `- ${item}`).join("\n")}`,
  });
}

if (input.continuationActive === true) emit({});

const turnPaths = turn.editedPaths.size > 0 && !turn.ranCommand
  ? [...turn.editedPaths]
  : [...new Set([...turn.editedPaths, ...status.changed])];
const touchedCode = turnPaths.filter(isCodePath);
const touchedDocs = turnPaths.filter(isDocPath);

if (touchedCode.length > 0 && touchedDocs.length === 0) {
  emit({
    decision: "continue",
    reason: `This turn modified non-doc files (${touchedCode.slice(0, 8).join(", ")}${touchedCode.length > 8 ? ", …" : ""}) without updating docs or AGENTS.md. Verify whether any documented architecture, ownership, constraint, or gotcha changed; update affected docs if needed (current state only, no filler edits), or finish without doc edits if no documented meaning changed.`,
  });
}

emit({});
