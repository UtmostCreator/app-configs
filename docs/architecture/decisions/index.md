---
documentation:
  schema_version: 1
  id: DOC-0001
  kind: index
  status: active
  summary: "Decision register, status definitions and rules for adding an ADR"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Architecture decision records

Scope: [project scope](../project-scope.md) (ADR-0019). Short records of what was chosen, what lost and why. Most WSL items come from T-0047.

**Niri desktop migration:** [ADR-0046](0046-niri-desktop-installation-decision-register.md) is the central install/decision/gap matrix; [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) defines the install without the GNOME desktop and audits the replacements; [ADR-0048](0048-niri-launcher-vscode-project-workflows.md) compares launchers and VS Code project opening; [ADR-0049](0049-niri-safest-staged-installation-order.md) defines Claude preparation and the build, blank-disk installation, recovery and destination gates. ADR-0012, ADR-0013, ADR-0041 and ADR-0045 retain their individual decision authority.

## Before writing a new ADR

1. Search the frontmatter for overlap: `grep -l "windows" docs/architecture/decisions/0*.md`, or grep the `platforms:`, `permits:` and `forbids:` lines for your keywords.
2. Read every related ADR found, and check whether yours amends or supersedes one.
3. Add frontmatter (below) and an index row with the same status. `tests/bash/adr-contract.bats` checks the required fields and the row.
4. An ADR numbered above 19 with the `windows` platform must cite ADR-0019 in `amends` or `related`, and needs an explicit owner decision. Earlier ADRs are not retro-required to cite ADR-0019 unless it amends them.

## Frontmatter

Every ADR starts with a YAML block. Include the [common documentation fields](../../shared/operations/documentation-maintenance.md#front-matter) alongside the decision fields. Mirror the exact decision status in `documentation.status` and use the zero-padded ADR number for `documentation.id`. Keep the human "Status: ... · Date: ..." line under the title. The tags were chosen by hand from reading each ADR; no automated keyword analysis was used.

| Key | Required | Meaning |
|-----|:--------:|---------|
| `adr` | yes | Integer equal to the filename number |
| `status` | yes | One of the values below; a `superseded` ADR also needs `superseded_by` |
| `platforms` | yes | Closed set: `linux`, `nixos`, `macos`, `wsl`, `windows`, `cross` |
| `amends`, `supersedes`, `superseded_by` | yes (may be `[]`) | Lists of ADR numbers (no leading zeros); each must exist |
| `title`, `date` | no | Short title; `YYYY-MM-DD` or `unknown` |
| `areas` | no | Short open list of topics (for example `docker`, `hooks`, `desktop`) |
| `permits` | no | Keywords for what the ADR allows |
| `forbids` | no | Keywords for what the ADR rules out (ruled out, not merely deferred) |
| `related` | no | Ticket ids or related ADR numbers (e.g. T-0047, 19) |

## Layout and split rules

- One decision per ADR. Split a record when its parts have different platforms, owners or approval dates. Extend the existing record when only a candidate or evidence is new.
- A second ADR on the same topic must state how it differs, or supersede the first. Move anything unique into the newer record and keep the older one as history.
- The title line is `# ADR-NNNN: Title`, with the frontmatter `title` identical. The next line starts `Status: <status>` with the exact frontmatter value; put details in brackets after it.
- Sections, in this order, leaving out what does not apply: Context, Owner decisions (quoted), Decision or Proposed decision, Comparison, Acceptance criteria, Consequences and rollback, Open decisions, Sources. Older records keep their own order until they are next edited.

### Shared rubric for tool comparisons

| Dimension | Weight |
| --- | ---: |
| Functional completeness | 25% |
| Reliability and safety | 25% |
| NixOS/Niri compatibility | 20% |
| Resource efficiency | 10% |
| Usability and workflow gain | 10% |
| Maintenance and reproducibility | 10% |

Scale: 0 = unusable, 50 = major gaps, 80 = good fit, 100 = strongest fit for the host. Weighted score = sum(weight × dimension score / 100). Unknown dimensions stay unknown. P0 failure overrides scores. Compare only like-for-like responsibilities. A gap of five points or less, overlapping uncertainty or unknown critical requirements means trial/owner choice. Prefer fewer services and less migration risk if tied.

### Checklist before a comparison draft is decided

- Reconcile actual host package/service inventory with shared and staged declarations.
- Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- Obtain owner decision and update status/index together; separately authorise implementation.

## Statuses

Statuses (the index row repeats the value exactly; details stay in the ADR's own Status line):

| Status | Meaning |
|--------|---------|
| `decided` | Chosen and, where it has code, built |
| `decided-unverified` | Chosen; not yet built or exercised on a real machine |
| `partly-decided` | Some points chosen, others open |
| `proposed` | Awaiting an owner decision |
| `trial` | Being tried; nothing selected |
| `superseded` | Replaced; see `superseded_by` |
| `rejected` | Considered and refused |

`platforms: [cross]` means all targets. `windows` means the ADR adds or changes something on the Windows host, and is bounded by ADR-0019.

| ID | Decision in one line | Status | Date |
|----|----------------------|--------|------|
| [0001](0001-wsl2-base-nixos-wsl.md) | WSL2 runs NixOS-WSL on the desktop path (sys-setup + standalone Home Manager) | decided-unverified | 2026-11-15 |
| [0002](0002-windows-provisioning-bootstrap-winget.md) | One PowerShell bootstrap (committed); winget is the only Windows package manager | decided | 2026-11-15 |
| [0003](0003-docker-on-wsl-one-engine-in-nixos.md) | One declarative Docker engine inside NixOS-WSL; no automatic docker group | decided-unverified | 2026-11-15 |
| [0004](0004-tailscale-on-windows-only.md) | Tailscale on the Windows host only | decided-unverified | 2026-11-15 |
| [0005](0005-commit-tooling-first-hooks-everywhere.md) | lefthook, gitleaks and chezmoi before the first commit, push scanning and a committed-history CI backstop | decided | 2026-11-15 |
| [0006](0006-ai-clis-claude-code-and-codex.md) | Keep Claude Code and Codex; install only when missing; Claude runs in WSL | decided-unverified | 2026-11-15 |
| [0007](0007-safety-net-restore-points-and-pinned-downloads.md) | Restore point, exports, pinned image, three distinct recoveries | decided | 2026-11-15 |
| [0008](0008-git-editor-per-host-profile.md) | Git editor nvim on wsl and linux-cli, `code --wait` elsewhere | decided-unverified | 2026-11-15 |
| [0009](0009-two-machines-one-history.md) | Desktop first, sync by push/pull fast-forward only, split file ownership | decided | 2026-11-15 |
| [0010](0010-cross-os-settings-inventory-first.md) | Cross-OS settings: inventory, compare, baseline; Windows apply only via ADR-0020/0034/0035 | decided | 2026-11-15 |
| [0011](0011-windows-edition-and-apps.md) | Windows Home is enough; apps are a manual list; automation open | partly-decided | 2026-11-14 |
| [0012](0012-desktop-compositor-gnome-niri-hyprland.md) | GNOME on the existing system, Niri built and booted in a VM for the new laptop, physical acceptance pending | partly-decided | 2026-11-15 |
| [0013](0013-desktop-shell-bar-notifications-trial.md) | Trial Dux first, Noctalia second; no shell selected | trial | 2026-11-15 |
| [0014](0014-tool-stack-recap.md) | chezmoi, mise, Nix + Home Manager, nix-darwin + casks, lefthook | decided | unknown |
| [0015](0015-wsl-distro-selection-nixos-or-ubuntu.md) | WSL distro: NixOS-WSL by default, Ubuntu supported; one `wsl` profile | decided-unverified | 2026-11-15 |
| [0016](0016-native-windows-claude-status-line.md) | Native Windows Claude status line: repo script via Git Bash, opt-in bootstrap step `-ClaudeStatusLine` | decided-unverified | 2026-11-15 |
| [0017](0017-interactive-shell-fish-or-zsh.md) | fish primary interactive shell for testing purposes; zsh stays supported | trial | 2026-11-16 |
| [0018](0018-interactive-config-manager-frontend.md) | Interactive configuration manager: a frontend over the existing selection (compiled wizard, Bash fallback); no installer of its own | proposed | 2026-11-16 |
| [0019](0019-platform-scope-linux-macos-wsl2-first.md) | Platform scope: Linux, macOS and WSL2 first; Windows stays a bounded bootstrap | decided | 2026-11-16 |
| [0020](0020-windows-safe-settings-snapshot-first.md) | Windows safe settings: committed settings snapshot first, opt-in step W (HKCU, current-user Appx), profile selector, rollback | decided-unverified | 2026-11-16 |
| [0021](0021-cross-platform-parity-and-profiles.md) | Cross-platform parity (Linux and macOS first, Windows follows winget), the R1 native exception, host profiles, one owner per binary | partly-decided | 2026-11-16 |
| [0022](0022-browsers.md) | Browsers: Brave stable everywhere, Firefox secondary | partly-decided | 2026-11-16 |
| [0023](0023-password-managers-and-secrets-cli.md) | Password managers: KeePassXC primary, Bitwarden allowed, op for dev secrets | partly-decided | 2026-11-16 |
| [0024](0024-database-clients.md) | Database clients: Beekeeper Studio everywhere, DBeaver on macOS, HeidiSQL on Windows | partly-decided | 2026-11-16 |
| [0025](0025-terminal-environment.md) | Terminal environment: terminal, multiplexer, prompt, font, PowerShell | proposed | 2026-11-16 |
| [0026](0026-editors-and-ides.md) | Editors and IDEs: VS Code, Neovim, Android Studio on Linux; Notepad++ as the Windows second editor | partly-decided | 2026-11-16 |
| [0027](0027-launcher-clipboard-windows-input-macos-ux.md) | Launcher, clipboard, window management, input and macOS UX: Raycast on Windows, PowerToys | partly-decided | 2026-11-16 |
| [0028](0028-files.md) | Files: file managers, disk usage (GrandPerspective, WizTree exceptions), duplicates, archives | partly-decided | 2026-11-16 |
| [0029](0029-networking-and-remote-access.md) | Networking: no Tailscale on work hosts, OpenSSH, WinSCP | partly-decided | 2026-11-16 |
| [0030](0030-containers-and-local-services.md) | Containers: one CLI owner, engine per host, Docker Desktop discarded | proposed | 2026-11-16 |
| [0031](0031-dev-runtimes-git-clients-api-client.md) | Dev runtimes, Git clients and API client | proposed | 2026-11-16 |
| [0032](0032-ai-clis-context-tools-and-desktop-apps.md) | AI CLIs, context tools and desktop apps; packers removed after audit | partly-decided | 2026-11-16 |
| [0033](0033-communication-sync-notes-and-backup.md) | Communication, sync, notes and backup: Kopia plus Time Machine | partly-decided | 2026-11-16 |
| [0034](0034-nvidia-3d-settings-as-code.md) | NVIDIA global 3D settings as code (personal profile, NVIDIA hardware only): captured Profile Inspector profile, snapshot first | decided-unverified | 2026-11-16 |
| [0035](0035-windows-telemetry-reduction.md) | Telemetry reduction for the personal setup profile; the work profile touches no telemetry | decided-unverified | 2026-11-16 |
| [0036](0036-screenshots-media-images-and-pdf.md) | Screenshots, media, images and PDF: Flameshot, Preview, Edge PDF, IINA, Paint.NET | partly-decided | 2026-11-16 |
| [0037](0037-system-monitoring-diagnostics-device-software.md) | System monitoring, diagnostics and device software | proposed | 2026-11-16 |
| [0038](0038-disko-nixos-anywhere-fresh-hosts.md) | Pinned Disko for fresh linux-niri installations, dedicated ESP and LUKS2/ext4 on the laptop or an attached SSD | decided-unverified | 2026-11-22 |
| [0039](0039-windows-work-password-manager.md) | Windows work profile: KeePassXC, Bitwarden allowed, installed by hand with winget; employer policy wins | decided-unverified | 2026-11-20 |
| [0040](0040-macos-home-layout-and-cleanup-policy.md) | macOS home layout: keep existing roots, add Scratch and Archive, report-only cleanup of disposable files, never automatic outside Scratch | proposed | 2026-11-20 |
| [0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md) | Login greeter: greetd with tuigreet on the GNOME-free niri install; GDM stays on the existing GNOME system; ReGreet and gtkgreet compared, neither ranked | proposed | 2026-11-22 |
| [0042](0042-wsl-ubuntu-on-corporate-machines.md) | WSL2 on corporate machines: Ubuntu (manual install) when IT requires a standard distro, NixOS-WSL otherwise | proposed | 2026-11-21 |
| [0043](0043-windows-winget-app-manifests.md) | Windows apps: one winget import manifest per profile (home, work), run by hand; manual items stay in the setup checklist | decided | 2026-11-21 |
| [0044](0044-windows-taskbar-pins-script.md) | Windows taskbar: a user-run script pins the profile's apps (layout policy) and unpins Edge, Copilot and Outlook | decided-unverified | 2026-11-21 |
| [0045](0045-niri-windows-like-desktop-shell-ux.md) | Feature-first Niri shells: docks/taskbar, close/hide/restore, community and reproducibility; no shell selected | proposed | 2026-11-22 |
| [0046](0046-niri-desktop-installation-decision-register.md) | Niri master installation matrix: selected components, staged trials, ownership, P0–P2 gaps and migration dependencies | partly-decided | 2026-11-22 |
| [0047](0047-gnome-dependency-retirement-and-wayland-components.md) | Niri install without the GNOME desktop: what is excluded, the two GNOME-named services that stay, and the replacement audit | partly-decided | 2026-11-22 |
| [0048](0048-niri-launcher-vscode-project-workflows.md) | Vicinae provisional during trial; compare rich launchers and preserve exact VS Code recent-project opening | partly-decided | 2026-11-22 |
| [0049](0049-niri-safest-staged-installation-order.md) | Claude preparation and complete first-generation Niri installation, recovery and destination acceptance | decided-unverified | 2026-11-22 |
| [0050](0050-nixos-niri-home-layout.md) | NixOS and Niri home layout: shared work folders with macOS, XDG ownership, screenshot destination and report-only retention | proposed | 2026-11-22 |
| [0051](0051-nixos-ext4-vs-btrfs.md) | Btrfs selected as the long-term Niri filesystem (2026-12-05). The experimental output passed VM installation, recovery, snapshots and health checks. The paired VM benchmark missed workload and write-latency limits. `linux-niri` stays ext4 and the default | decided-unverified | 2026-12-03 |
| [0052](0052-sys-update-download-build-progress.md) | Lightweight observational sys-update progress: native Nix and existing nom first, compact counters only as needed | proposed | 2026-12-03 |
| [0053](0053-agent-aware-terminal-workspaces-herdr.md) | Keep tmux baseline; trial Herdr TUI and Zellij for agent-aware workspaces without changing provider ownership | proposed | 2026-12-03 |
| [0054](0054-linux-memory-pressure-and-workload-isolation.md) | Linux memory pressure: preserve swap, verify effective limits, isolate workloads and stage reversible rollout | proposed | 2026-12-03 |
| [0055](0055-linux-file-search-navigation-and-archives.md) | Linux file search, navigation and archive management | proposed | 2026-12-08 |
| [0056](0056-linux-disk-usage-and-storage-investigation.md) | Linux disk usage and storage investigation | proposed | 2026-12-08 |
| [0057](0057-wayland-screenshots-and-image-editing.md) | Wayland screenshots and lightweight image editing | proposed | 2026-12-08 |
| [0058](0058-linux-document-and-pdf-productivity.md) | Linux PDF viewing, annotation and page tools | proposed | 2026-12-08 |
| [0059](0059-linux-system-resource-monitoring.md) | Linux system resource monitoring; replaced by ADR-0064 | superseded | 2026-12-08 |
| [0060](0060-nix-package-discovery-and-on-demand-execution.md) | Nix package discovery; replaced by ADR-0065 | superseded | 2026-12-08 |
| [0061](0061-linux-cloud-storage-transfer-and-recovery.md) | Linux cloud storage, transfer and recovery | proposed | 2026-12-08 |
| [0062](0062-linux-system-wide-text-expansion.md) | Linux system-wide text expansion | proposed | 2026-12-08 |
| [0063](0063-nixos-recovery-retention.md) | Explicit recovery generations, GC roots and boot entries | decided-unverified | 2026-12-13 |
| [0064](0064-niri-resource-monitoring.md) | Niri resource monitoring: btop, native cgroup and OOM diagnostics, optional GUI trial | partly-decided | 2026-12-13 |
| [0065](0065-nix-package-discovery.md) | Nix discovery: small executable index and pinned interactive Comma trial, native Nix for repeatable work | proposed | 2026-12-13 |
| [0066](0066-immutable-nix-verification.md) | Immutable verification levels, release evidence and committed security | decided-unverified | 2026-12-13 |
| [0067](0067-reproducible-nix-bootstrap.md) | Pinned installer assets and locked bootstrap tools | decided-unverified | 2026-12-13 |
| [0068](0068-heavy-job-slice-and-queue.md) | Heavy developer jobs: separate CPU and memory slice, native systemd queue, one transient service per job | decided-unverified | 2026-12-19 |
| [0069](0069-workstation-resource-health-and-rollout.md) | Workstation resource safeguards, job evidence and recovery rollout | proposed | 2026-12-20 |
| [0070](0070-desktop-resource-health-display.md) | Read-only desktop health bar, conditional indicators and UI rollout | proposed | 2026-12-20 |
| [0071](0071-office-suites-by-profile.md) | Office suites by profile: Microsoft Office on work, LibreOffice or ONLYOFFICE by trial on personal; document preview | proposed | 2026-12-22 |

**Unfinished follow-up (2026-12-08):** ADR-0055 to ADR-0058, ADR-0061 and ADR-0062 are proposed Linux desktop/everyday CLI comparisons (ADR-0059 and ADR-0060 were superseded on 2026-12-22). Complete weighted matrices, pinned-version evidence, trials and owner decision gates before implementation. ADR-0013, ADR-0048 and ADR-0053 retain desktop-shell, launcher and terminal-workspace trial authority. No package or default changes are authorised by these drafts.

The tool-selection ADRs 0021 to 0033, 0036 and 0037 are written (ADR-0021 holds parity and profiles); gaps are allowed by the contract.

## Layers

```mermaid
flowchart TD
  W["Windows host (bootstrap, winget, Tailscale)"] --> L["WSL2 / NixOS-WSL"]
  L --> S["System layer (sys-setup, /etc/nixos, Docker)"]
  S --> U["User layer (Home Manager, chezmoi, mise)"]
  U --> T["Tools (CLIs, hooks, AI CLIs)"]
```

The NixOS desktop uses the same system, user and tools layers without the two top boxes.

## Legacy records

`repo-docs/migration-decisions.md` (2026-05) is the earlier record. Its "primary host: wsl" row is stale.
