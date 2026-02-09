Scope
	•	Allowed paths:
	•	wp-content/mu-plugins/vibe-feature/
	•	wp-content/plugins/vibe-feature/
	•	Disallowed paths:
	•	wp-config.php
	•	.env*
	•	any deployment/hosting configs
	•	database dumps, uploads, backups
	•	.git/, .github/, CI unless explicitly permitted

Operating mode
	•	This is “vibe coding”: fast iteration, reversible changes.
	•	Small steps, frequent verification, keep diffs minimal.

Commands
	•	Allowed:
	•	./scripts/verify.sh
	•	php -l (lint)
	•	wp-cli read-only commands (if present)
	•	Ask first:
	•	composer install/update
	•	npm install/update
	•	any command that touches DB, network beyond allowlist, or writes outside scope

Dependencies
	•	No new deps without asking first.
	•	Prefer native WP APIs and minimal JS.

Data and secrets
	•	Never read or modify secrets.
	•	Never print secrets.
	•	Do not attempt to access keychains, SSH agents, or credential stores.

Output expectations
	•	Before implementation: 5–10 bullet plan.
	•	After each change: confirm verify passed and summarize diff.
	•	If uncertain: stop and ask a single concrete question, otherwise proceed with safest default.

How “send first prompt” works here
	•	The script generates FIRST_PROMPT.txt
	•	On macOS it copies it to clipboard (if pbcopy exists)
	•	You paste it into pi when it starts
