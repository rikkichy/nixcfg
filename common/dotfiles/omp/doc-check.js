import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { spawnSync } from "node:child_process";

const gitBin = process.env.GIT_BIN || "git";
const bashMutatePattern =
  /(?:^|[\s;&|])(?:rm|mv|cp|git\s+(?:rm|mv|checkout|restore|reset|merge|pull)|install|tee|sed\s+-i|nix\s+flake\s+update)\b|(?:^|[\s;&|])nh\b[^\n;&|]*\s(?:--update(?:-input)?|-[uU])(?:\b|=)/;

function git(cwd, args) {
  const result = spawnSync(gitBin, ["-C", cwd, ...args], {
    encoding: "utf8",
    timeout: 5000,
  });
  return result.status === 0 ? result.stdout : null;
}

function isNixcfgRepo(root) {
  return (
    existsSync(join(root, "flake.nix")) &&
    existsSync(join(root, "AGENTS.md")) &&
    existsSync(join(root, "hosts/nix/default.nix")) &&
    existsSync(join(root, "docs/nix.md"))
  );
}

function isDocPath(rel) {
  return (
    rel === "AGENTS.md" ||
    rel === "README.md" ||
    rel.startsWith("docs/") ||
    rel.endsWith("/AGENTS.md")
  );
}

function isCodePath(rel) {
  if (isDocPath(rel)) return false;
  return (
    rel === "flake.nix" ||
    rel.endsWith(".nix") ||
    rel.startsWith("hosts/") ||
    rel.startsWith("common/") ||
    rel.startsWith("scripts/")
  );
}

function addTarget(editedPaths, cwd, repoRoot, target) {
  if (!target) return;
  const rel = relative(repoRoot, resolve(cwd, target)).replaceAll("\\", "/");
  if (rel && !rel.startsWith("../")) editedPaths.add(rel);
}

function inspectTurn(messages, cwd, repoRoot) {
  const editedPaths = new Set();
  if (!Array.isArray(messages)) {
    return { mutated: false, ranCommand: false, editedPaths };
  }
  let start = 0;
  for (let i = messages.length - 1; i >= 0; i--) {
    if (messages[i]?.role === "user") {
      start = i + 1;
      break;
    }
  }
  let mutated = false;
  let ranCommand = false;
  for (let i = start; i < messages.length; i++) {
    const msg = messages[i];
    if (msg?.role !== "assistant" || !Array.isArray(msg.content)) continue;
    for (const block of msg.content) {
      if (block?.type !== "toolCall") continue;
      const name = block.name ?? "";
      const args = block.arguments && typeof block.arguments === "object" ? block.arguments : {};
      if (name === "bash") {
        ranCommand = true;
        const cmd = String(args.command ?? "");
        if (bashMutatePattern.test(cmd)) mutated = true;
      } else if (name === "edit") {
        mutated = true;
        const patch = String(args.input ?? "");
        for (const match of patch.matchAll(/^\[([^\]#]+)(?:#[0-9A-Fa-f]+)?\]$/gm)) {
          addTarget(editedPaths, cwd, repoRoot, match[1].trim());
        }
      } else if (name === "write" || name === "ast_edit") {
        mutated = true;
        addTarget(editedPaths, cwd, repoRoot, String(args.path ?? ""));
      }
    }
  }
  return { mutated, ranCommand, editedPaths };
}

function collectMarkdownFiles(root) {
  const result = [];
  const walk = (dir) => {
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

function slugifyHeading(text) {
  return text
    .replace(/\[([^\]]+)\]\([^)]*\)/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/[*_~]/g, "")
    .trim()
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s_-]/gu, "")
    .replace(/ /g, "-");
}

function extractAnchors(content) {
  const anchors = new Set();
  const counts = new Map();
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

function checkDocs(root, deletedPaths) {
  const issues = [];
  const mdFiles = collectMarkdownFiles(root);
  const anchorCache = new Map();
  const getAnchors = (path) => {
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

function parseStatus(raw) {
  const changed = [];
  const deleted = [];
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

export default function (pi) {
  pi.on("session_stop", (event, ctx) => {
    const stopReason = event.last_assistant_message?.stopReason;
    if (stopReason === "error" || stopReason === "aborted") return;

    const cwd = ctx?.cwd;
    if (!cwd || !existsSync(cwd)) return;

    const root = git(cwd, ["rev-parse", "--show-toplevel"])?.trim();
    if (!root || !isNixcfgRepo(root)) return;

    const turn = inspectTurn(event.messages, cwd, root);
    if (!turn.mutated) return;

    const statusRaw = git(root, ["status", "--porcelain"]);
    if (!statusRaw || !statusRaw.trim()) return;
    const status = parseStatus(statusRaw);

    const issues = checkDocs(root, status.deleted);
    if (issues.length > 0) {
      return {
        continue: true,
        additionalContext: `Fix stale documentation references before finishing:\n${issues.slice(0, 15).map((item) => `- ${item}`).join("\n")}`,
      };
    }

    if (event.stop_hook_active) return;

    const turnPaths = turn.editedPaths.size > 0 && !turn.ranCommand
      ? [...turn.editedPaths]
      : [...new Set([...turn.editedPaths, ...status.changed])];
    const touchedCode = turnPaths.filter(isCodePath);
    const touchedDocs = turnPaths.filter(isDocPath);

    if (touchedCode.length > 0 && touchedDocs.length === 0) {
      return {
        continue: true,
        additionalContext: `This turn modified non-doc files (${touchedCode.slice(0, 8).join(", ")}${touchedCode.length > 8 ? ", …" : ""}) without updating docs or AGENTS.md. Verify whether any documented architecture, ownership, constraint, or gotcha changed; update affected docs if needed (current state only, no filler edits), or finish without doc edits if no documented meaning changed.`,
      };
    }
  });
}
