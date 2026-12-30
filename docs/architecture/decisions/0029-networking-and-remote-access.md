---
adr: 29
title: "Tailscale, SSH and file transfer by profile"
status: partly-decided
date: 2026-11-16
platforms: [linux, nixos, macos, wsl, windows]
domain: networking
areas: [networking, vpn, remote-access, tool-selection, openssh]
permits: [winscp-exception]
forbids: [tailscale-on-work-hosts]
amends: [4]
supersedes: []
superseded_by: []
related: [11, 19, 21, 43, T-0029, T-0057]
documentation:
  schema_version: 1
  id: ADR-0029
  kind: adr
  status: partly-decided
  summary: "No Tailscale on work hosts; WinSCP on Windows; OpenSSH everywhere is proposed"
  review:
    approval_ref: "#owner-decisions-2026-11-16"
    summary_by: agent
---

# ADR-0029: Tailscale, SSH and file transfer by profile
Status: partly-decided (no Tailscale on work hosts and the WinSCP exception are decided-unverified, owner 2026-11-16; the other rows are proposed) · Date: 2026-11-16 · Amends: ADR-0004 (Tailscale is personal-profile only) · Sources: tool-selection design round 3

**Decision:** work hosts get no Tailscale; they use the employer VPN. WinSCP is an approved Windows exception for file transfer.

**Why:** the owner answered "no" to Tailscale on work hosts. WinSCP adds folder sync and editor integration that the file managers lack.

**Still open:** the other rows are proposals. The desktop host is not recorded yet, and any existing work host needs a clean-up by hand.

**Built so far:** `sys-setup` turns Tailscale on by default only on a recorded `linux-desktop` (T-0057, with Bats tests). WinSCP is in both Windows manifests, and Tailscale only in the personal one, both run by hand.

**Scope against ADR-0004:** [ADR-0004](0004-tailscale-on-windows-only.md) decides where Tailscale runs on a Windows PC with WSL (Windows, not WSL), while this record decides which profiles may have it at all, including a native NixOS desktop.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). The NixOS system layer is T-0029's.

## Owner decisions (2026-11-16)
- Tailscale on work hosts, quoted: "no" (work hosts get no Tailscale; the employer VPN applies).
- O2, summarised: all native exceptions approved (here: WinSCP).

## Decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Tailscale on W | none on any work host; W uses the employer VPN | none | W | DU | Built; clean-up of existing work hosts by hand |
| Tailscale, NixOS desktop | system service, `ENABLE_TAILSCALE` defaults to 1 only on a host recorded as linux-desktop (T-0057) | NetBird; ZeroTier; Headscale | P | Pr | Record |
| Tailscale, linux-niri | system service, on since 2026-12-30 (`nix/hosts/linux-niri/system.nix`). It does not look at the profile, so a laptop set to `work` would get it too, against the decision above | same | P | Pr | Built |
| Tailscale, macOS | none (the macOS host is W per ADR-0021 P4; a cask would need a T-0042 group) | same | P | Pr | Record |
| Tailscale, WSL | off (ADR-0004; the WSL host is W per ADR-0021 P4) | same | P | Pr | Record |
| Tailscale, Windows | `Tailscale.Tailscale` in `home.json` only | same | P | Pr | Manual |
| SSH | OpenSSH everywhere; discard PuTTY | Termius | P+W | Pr | Record |
| SFTP GUI (Windows, Ex) | WinSCP | Cyberduck; FileZilla (its installer bundles offers, so it is a suspect) | P+W | DU | In both manifests ([ADR-0043](0043-windows-winget-app-manifests.md)), run by hand |
| SFTP GUI, Linux and macOS | the file managers' SFTP | same | P+W | Pr | Record |
| RDP | built in on Windows; Remmina or Windows App if needed | none | P+W | Pr | Record |

## R1 test for the Ex row: WinSCP
- (a) licence: free, GPL, both profiles.
- (b) native or built in: native Windows app (not built in; no built-in SFTP GUI exists).
- (c) named gap against the parity pick (the file managers' SFTP): folder sync and editor integration.
- (d) dated 2026-11-16; replaced pick: the file managers' SFTP; revisit if a parity GUI gains those features on Windows.
- (e) owner approval 2026-11-16 (O2).

## Today's behaviour
- Since T-0057 (commit fd6fb2c2): `ENABLE_TAILSCALE` defaults to 1 only when the recorded host is linux-desktop; with no recorded host the toggle is left unchanged; readiness asks for tailscaled only on linux-desktop. Owner checks are pending: record the desktop host (`sys-install --host linux-desktop`) and clean up any work host.
- [T-0057](../../work/archive/2026/T-0057-tailscale-desktop-only/ticket.md) holds the changed files, tests and owner steps. The second script, `tailscale-setup.sh`, was removed on 2026-12-26 with the owner's agreement; `sudo ENABLE_TAILSCALE=1 sys-setup --apply` is the opt-in. T-0029 owns the NixOS system layer, so coordinate with it.

## Consequences
- Unknown: employer policy for any remote-access tool.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed rows (Tailscale on personal machines, OpenSSH everywhere, no PuTTY)? | Yes | They match the code and the Windows app list. |
| Record the desktop as `linux-desktop`? | Yes: run `sys-install --host linux-desktop` | `ops/detect-host.sh --source` still printed `default` on 2026-12-22, so `sys-setup` only preserves the current Tailscale setting. |
