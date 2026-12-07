# Documentation

- Audience is agents. Document current state only — no changelogs, historical migrations, or tombstones for removed features.
- Top-level `docs/*.md` own host/shared operations and security contracts; `docs/reference/*.md` own deep subsystem gotchas. Keep each fact in one canonical place.
- Never expose private inputs/identifiers; link authoritative source paths (repository-relative) instead of copying inventories or UI geometry.
- Keep relative links and anchors valid when moving or merging files.
