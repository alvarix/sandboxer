# TODO – Sandboxer Open Questions

This file tracks known unresolved or environment-dependent behavior.

---

## Network allowlist semantics (IMPORTANT)

### Observed behavior

On this system:

- Running Matchlock **without** `--allow-host` allows outbound network access.
- Running Matchlock **with** `--allow-host X` restricts outbound access to X only.

This means:
- Network is **not deny-by-default**
- Allowlisting appears to activate a restricted mode

This differs from the original assumption that:
> “No allowlist ⇒ no network”

### Current mitigation

The launcher (`sandboxer.sh`) **always supplies an allowlist**, even if it only includes:
- `api.anthropic.com`

This enforces restriction in practice.

### Open questions

- Is this behavior version-specific?
- Is there a Matchlock flag to force deny-by-default?
- Is there a documented guarantee around default network state?

### Action items

- [ ] Recheck Matchlock documentation and issues
- [ ] Test on a second machine / OS version
- [ ] Confirm whether `--network=none` or equivalent exists
- [ ] Update status script wording to avoid “blocked by default” language

---

## Optional future hardening

- Consider wrapping Matchlock invocation so it **fails closed** if no allowlist is provided
- Consider a CI check that refuses to run sandboxer without `--allow-host`