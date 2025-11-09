# AGENTS.md

## Build/Lint/Test Commands
- Run script: `./cleanupmac.sh [options]`
- Test (dry run): `./cleanupmac.sh --preview`
- Make executable: `chmod +x cleanupmac.sh`
- Lint: `shellcheck cleanupmac.sh` (if shellcheck installed)
- Unit tests: `bats test_cleanupmac.bats` (if bats installed)
- CI: GitHub Actions workflow in .github/workflows/ci.yml

## Code Style Guidelines
- Shebang: Use `#!/bin/bash` for all scripts.
- Comments: Start with `#` for single-line comments.
- Functions: Lowercase with underscores (e.g., `clean_system_caches`).
- Variables: Uppercase for flags (e.g., `PREVIEW`), lowercase for others.
- Indentation: Use 2 spaces, no tabs.
- Error Handling: Check directory existence with `[ -d path ]`, use `exit 1` for errors.
- Formatting: Consistent spacing around operators and in conditionals.
- Naming: Descriptive, avoid abbreviations.
- Imports: None needed; pure bash.
- Security: Use `sudo` only when necessary, avoid SIP-protected paths.