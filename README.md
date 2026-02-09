# Sandbox + Matchlock + pi Setup

This repository documents a **safe, repeatable sandbox workflow** for running coding agents with a tight blast radius. The goal is to enable fast experimentation (“YOLO mode”) while preserving strong guarantees around filesystem access, networking, and secrets.

This README explains:
- what tools are involved
- how they interact
- what gets installed
- how the sandbox boots
- where control and risk boundaries live

---

## Overview (one paragraph)

You run coding agents inside a **disposable Linux VM** launched by Matchlock.  
Only a single project directory is exposed to the VM at `/workspace`.  
Network access is deny-by-default and expanded only by explicit user choice.  
The coding agent (`pi`) runs *inside* the VM and uses **Claude (Anthropic)** by default.  
When the VM exits, nothing persists except the files in the mounted project directory.

---

## Tools and roles

### Matchlock
**Role:** isolation and execution boundary  
**Runs on:** host (macOS)

Matchlock launches short-lived Linux microVMs with:
- VM-level isolation (separate kernel)
- no implicit filesystem sharing
- no implicit network access
- explicit volume mounts
- hostname-based network allowlists

Matchlock does **not**:
- manage projects
- choose LLMs
- decide agent behavior

It only enforces boundaries.

---

### sandbox.sh
**Role:** human-facing launcher and policy gate  
**Runs on:** host (macOS)

`sandbox.sh` is the control script that:
- creates a new sandbox project directory
- defines the editable scope (`src/` by default, configurable)
- symlinks `AGENTS.md` to the global baseline
- writes `FIRST_PROMPT.txt` and `scripts/verify.sh`
- prompts the user to allow *additional* network hosts
- launches Matchlock
- launches `pi` (or a shell, if explicitly requested)

This is where:
- defaults are enforced
- decisions are made consciously
- risk surface is expanded only with consent

---

### AGENTS_BASELINE.md
**Role:** behavioral contract for agents  
**Lives in:** this repo, symlinked into each project

This file defines:
- what files may be modified
- what commands are allowed
- data-handling rules
- LLM policy (Claude by default)
- expectations around planning, verification, and diffs

It is:
- human-readable
- versioned
- shared across all sandbox projects

Agents are instructed to follow it strictly.

---

### pi
**Role:** coding agent  
**Runs inside:** the Matchlock VM

pi is just a process. In this setup:
- it runs inside the VM
- it can only see `/workspace`
- it can only access allowlisted network hosts
- it uses **Claude (Anthropic)** by default
- it must obey `AGENTS.md` and `FIRST_PROMPT.txt`

pi does not:
- control isolation
- mount filesystems
- decide network access

---

### Claude (Anthropic API)
**Role:** default LLM

Claude is:
- the default provider
- allowlisted automatically on launch
- the only LLM available unless the user opts in to others

Switching models/providers requires explicit approval.

---

## Filesystem model

### Host
Your Mac contains:
- your home directory
- SSH keys
- credentials
- other projects

None of this is visible to the VM by default.

### VM
The VM starts with:
- a fresh Linux filesystem
- no host files
- no secrets
- no network

### `/workspace`
`/workspace` is a **mount point inside the VM**.

It becomes meaningful only when you explicitly mount a host directory using a volume mount.

When you run Matchlock with a volume mount:
- a specific host directory is exposed
- it appears inside the VM at `/workspace`
- nothing else from the host is visible

This is the **only bridge** between host and VM.

---

## Network model

- No outbound network access by default
- Network is expanded only via hostname allowlists
- Claude API (`api.anthropic.com`) is always allowed
- Other hosts (npm, OpenAI, etc.) require explicit approval at launch

This prevents:
- silent data exfiltration
- surprise downloads
- accidental dependency installs

---

## Boot process (step by step)

1. You run `sandbox.sh <project-name>`
2. The script:
   - creates `~/Sites/sandbox/<kind>-<project>`
   - creates the editable scope directory
   - symlinks `AGENTS.md`
   - writes `FIRST_PROMPT.txt`
   - ensures `scripts/verify.sh` exists
3. You are prompted to allow additional network hosts (optional)
4. Matchlock launches a new VM
5. The project directory is mounted into the VM at `/workspace`
6. `pi` is launched as the foreground process
7. You paste the contents of `FIRST_PROMPT.txt` into pi
8. Work happens entirely inside the VM
9. When you exit, the VM is destroyed

Only changes inside the project directory persist.

---

## Verification and safety

You verified that:
- Matchlock boots reliably
- no filesystem is shared implicitly
- volume mounts work only when specified
- network is blocked by default
- allowlists behave as expected
- VMs disappear when the process exits

This confirms:
- real isolation
- no background daemons
- no hidden state

---

## Why this setup exists

This workflow is designed for:
- experimental coding
- agent-driven work
- fast iteration with guardrails

It trades:
- convenience (some setup steps)
for:
- clarity
- control
- safety

---

## Mental model

- Your Mac is outside the building
- The VM is a locked room
- `/workspace` is the only opening
- `sandbox.sh` controls the size of the opening
- Matchlock enforces the wall
- pi works inside the room
- Claude answers questions through a narrow network pipe

Nothing crosses boundaries unless you say so.

---

## Status

This repository represents a **working, verified baseline**.

Changes are tracked in git so the sandbox can evolve deliberately without losing safety guarantees.


## Status checks and diagnostics

This setup includes a standalone status script:

- `bin/sandboxer-status.sh`

Its purpose is to **verify that the host + Matchlock environment is still behaving as expected** after OS updates, Xcode changes, or tool upgrades.

### What the status script checks

- Active Xcode developer directory
- `matchlock` availability and version
- Ability to boot a VM
- Ability to mount a host directory into `/workspace`
- Network behavior when an allowlist is applied (best-effort)

The script is intentionally:
- read-only (except for a small temporary test directory)
- non-destructive
- safe to re-run at any time

### When to run it

- After macOS or Xcode upgrades
- After updating Matchlock
- When isolation or networking behavior seems off
- After cloning this repo on a new machine

### How it is used

- `init_sandboxer.sh` runs the status script automatically at the end
- You can also run it manually at any time:
  - `bin/sandboxer-status.sh`

### Interpreting results

- Green checks indicate expected behavior
- Yellow warnings indicate deviations that may still be acceptable
- Red failures indicate a broken sandbox environment and should be fixed before using agents

See `TODO.md` for known unresolved behavior around network defaults.
