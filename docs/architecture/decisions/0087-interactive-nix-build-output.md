---
adr: 87
title: "Interactive Nix build output"
status: proposed
date: 2026-12-23
platforms: [linux, nixos, macos, wsl]
domain: developer-tools
areas: [nix, command-output, development]
permits: [interactive-build-renderer, pinned-home-manager-package]
forbids: [implicit-nix-command-wrapping, renderer-as-build-result]
amends: []
supersedes: []
superseded_by: []
related: [52, 65, 78, 82, 83]
documentation:
  schema_version: 1
  id: ADR-0087
  kind: adr
  status: proposed
  summary: "Use nix-output-monitor on demand and trial it on Niri"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0087: Interactive Nix build output
Status: proposed · Date: 2026-12-23

**Proposal** — Keep nix-output-monitor (`nom`) as an optional interactive build display from the repo's pinned Nixpkgs.

**Why** — During long closure and VM builds such as those in [T-0070](../../work/active/T-0070-nix-verification/ticket.md), a dependency tree helps show which derivations are queued, downloading, or building.

**Still open** — Confirm whether the extra detail earns its place on Niri and on other hosts where native Nix output already suffices.

## Proposed decision

Use `nom build` by choice in an interactive terminal. For example, from the repo root:

```sh
nom build --no-link --no-update-lock-file --no-write-lock-file ./nix#niri-session-vm-test
```

That example can download dependencies and run the VM test. Use native `nix build` with the same arguments as the fallback. Native Nix and its exit status remain the basis for automation, CI and verification evidence. [ADR-0052](0052-sys-update-download-build-progress.md) owns any future `sys-update` display integration. If it trials `nom --json`, feed it the existing Nix event stream, keep diagnostics, and propagate the Nix process's result even if the renderer exits first. Leave percentages and completion counts unknown when the underlying events do not establish them. [Upstream usage and limitations](https://github.com/maralorn/nix-output-monitor#running)

| Platform | Package coverage and use |
| --- | --- |
| Linux and ordinary NixOS desktop | Existing Home Manager declaration in [dev.nix](../../../nix/modules/home/dev.nix). On the GNOME host, `nom --version` reports 2.2.0 with Nix 2.34.7. |
| Integrated Niri on NixOS | [Niri Home Manager](../../../nix/hosts/linux-niri/home.nix) imports the small CLI module. If a trial shows recurring use, declare only this package in the existing integrated profile. Confirm live availability after deployment. |
| macOS and WSL | Keep the existing declaration where the profile imports the shared development module. Check installed availability and terminal behavior before recording support. |

## Tool intake

| Question | Finding |
| --- | --- |
| Job | Show build activity and dependency relationships for manual investigation. Native output remains the fallback. Actual usage frequency is unknown. |
| Platforms and profile | Linux, NixOS, macOS and WSL where the interactive workflow calls for it. Existing employer rules apply on work profiles. |
| Source and owner | Home Manager owns the package from the existing flake lock. Use one package declaration per profile, without a second install source. |
| Licence and cost | EUPL-1.2, no purchase required. [Nixpkgs package metadata](https://mynixos.com/nixpkgs/package/nix-output-monitor) |
| Access and state | Run as the invoking user. Reads Nix build events and store metadata and can save build timings to `$XDG_STATE_HOME/nix-output-monitor/build-reports.csv`. |
| Data | The documented renderer has no separate account or upload step. Builds may still use the Nix daemon, configured caches or remote builders. |
| Running | On demand in the foreground. |
| Upkeep | Upstream documents executable versioning and current usage. Security advisory status was not verified. Review on a significant Nix compatibility, ownership or security change. [Upstream README](https://github.com/maralorn/nix-output-monitor) |

## Acceptance criteria

- Compare native progress with `nom build` on the same pinned build plan. Include cached work, an active build, and a deliberately failing disposable derivation. Record versions, elapsed time, visible diagnostics and the exit code.
- Before making it permanent on Niri, use it for a real build and confirm the dependency view helped answer a question that the native display left open. If a time-boxed tool trial is needed, record its start and end under the existing tool rules.
- Any future wrapper needs separate checks for interruption, a missing renderer and non-interactive output under ADR-0052.

## Consequences and rollback

An interactive user can switch to native Nix by changing the command prefix. Keep Nix's normal logs and leave any local timing CSV available. If the tool is retired from a profile, remove its Home Manager package declaration and activate the reviewed profile.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Add it permanently to Niri? | Decide after an on-demand trial | Integrated Niri can stay small until the build view proves useful there. |
| Use it by default in `sys-update`? | Keep native progress as the default under ADR-0052 | The updater needs a dependable result even without an interactive terminal or a renderer. |
