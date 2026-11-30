# Documentation

- Top-level host/shared guides = operator runbooks; `reference/` holds detailed engineering contracts.
  Directory-scoped `AGENTS.md` files beside source own concise local rules, point here when detail needed.
- Preserve current design, safety constraints, rationale, evidence limits. Never turn pending
  activation, enrollment, boot, authentication or live-session checks into verified claims.
- Keep private inputs + identifiers out of examples. Link source ownership instead of copying
  changing inventories; verify Nix value claims against actual target config.
- Moving a reference requires updating every inbound link, relative path, fragment. Keep paths
  relative to Markdown file; explicitly label repository-relative source paths in prose.
- Validate Markdown rendering + local links/anchors. Prose-only edits need no host builds,
  activation or service restarts. Never duplicate whole references into always-loaded instructions.
