---
documentation:
  schema_version: 1
  id: T-0074
  kind: ticket
  status: closed
  summary: "Stabilise the Codebase Memory MCP dashboard"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0074: Stabilise the Codebase Memory MCP dashboard

Status: closed (2026-12-26)

## Why this is closed

The page answers, and the service ran for more than two days without a restart, while its health check ran every two minutes (2026-12-26).

Everything below is the ticket as it was. Its last status: health-check guard implemented and fixture-tested; live activation and diagnosis pending.

## Baseline and reproduction

On 2026-12-15, the loopback health check on port 9749 received no HTTP response.
The UI service was in auto-restart after its main process received SIGTERM.
That snapshot does not identify who sent the signal.

The UI has its own startup HTTP check and restart backoff. The separate
two-minute health timer also requests a restart after any failed HTTP probe.
I ran the health command from `nix/modules/home/dev.nix` with fixture commands.
It requested a restart with the simulated UI both activating and active when
HTTP was unavailable. It did not request a restart when HTTP was ready.
This confirms the command can request a restart during startup. It does not
prove the timer caused the live SIGTERM.

The health command now probes only an active instance with an invocation ID
and checks that the same instance is still active after a failed probe.
Recovery uses a conditional restart and refuses to replace a conflicting
systemd job. Startup and automatic backoff stay with the UI service. The
fixture regressions cover activating, inactive and failed units, and a
changed invocation during the probe.

On 2026-12-16, the installed v0.13.0 Linux binary failed before startup
because it needed GLIBC_2.43 and the host supplied glibc 2.42. This explains
the observed CLI failure. The official portable asset for the same release
passed its checksum and startup checks. After a CBM-only activation, the UI
returned HTTP 200 and the reindex dry run found 19 available repositories.
The timer guard still needs separate live verification.

## Acceptance

- Compare real startup, HTTP readiness, health-timer firing and termination
  timestamps. Establish the cause of the live failure separately from the
  reproduced startup race.
- Keep the UI's startup check and systemd backoff responsible for
  initialisation and auto-restart. The periodic health check must leave an
  activating or auto-restarting instance alone. Retain recovery for a
  running UI whose listener stops responding.
- Add regressions for an activating UI, a unit in auto-restart, a healthy
  running UI, and a running UI whose listener fails. Verify they produce
  the intended restart decisions using disposable state.
- Verify the dashboard responds during an observation window covering at
  least three health checks, with zero unnecessary health-triggered
  restarts. Compare startup time, failed HTTP probes, restart count, and
  available memory and CPU counters. Preserve existing MCP clients and
  shared indexes.
