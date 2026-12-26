---
documentation:
  schema_version: 1
  id: T-0065
  kind: ticket
  status: closed
  summary: "Disposable development VM for unfamiliar repositories"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0065: Disposable development VM for unfamiliar repositories

Status: closed (2026-12-26): never started. The design is kept here; open it again when an unfamiliar project really has to be run
Opened: 2026-11-30

## Outcome

Set up an interview assignment or unfamiliar project quickly on a NixOS desktop.
Work in a fresh local guest with the project's required tools, recover only the
intended changes, and return to the normal workstation without leaving a running
guest, temporary access, or guest data in host project directories. The same
workflow should cover projects with no lockfile, unusual tooling, or a network
requirement by making those cases explicit.

## Proposed design

- **Host opt-in.** Use QEMU/KVM through libvirt, with virt-manager as the local
  console. Add an opt-in NixOS system module in the configuration that owns the
  chosen desktop. Keep the option disabled by default. Review access to
  `qemu:///system` as privileged host management and grant it only to an intended
  local operator. Build and try the host configuration before switching, using
  the existing flake selector for that host. [NixOS virt-manager setup](https://wiki.nixos.org/wiki/Virt-manager) · [Libvirt QEMU driver](https://libvirt.org/drvqemu.html) · [NixOS system ownership](../../../active/T-0029-nixos-system-ownership/ticket.md)
- **Versioned base.** Start with a supported Ubuntu Desktop LTS for GUI projects,
  or a supported minimal Linux guest for CLI work. Begin with 4 vCPUs, 8 GiB RAM
  and a 50 GiB sparse QCOW2 disk for desktop work. Keep the installer release,
  signature and checksum verification procedure, guest architecture, provisioning
  recipe, package sources and observed versions in version control. Refresh by
  building a new base, with recorded versions and known fixture results. Exact
  rebuilds require retained package sources or snapshots. Store images outside
  Git on encrypted host storage. Run each project in its own full clone first.
  Consider a read-only backing image with per-project overlays if copy time or
  storage becomes a bottleneck, after proving the whole disk and firmware state
  is disposable. [Ubuntu image verification](https://ubuntu.com/tutorials/how-to-verify-ubuntu) · [virt-clone](https://github.com/virt-manager/virt-manager/blob/main/man/virt-clone.rst) · [QEMU disk image tooling](https://www.qemu.org/docs/master/tools/qemu-img.html)
- **Host boundary.** Use a local-only console, disable SPICE clipboard and file
  transfer, USB redirection, host device passthrough and 3D acceleration. Keep
  host mounts, sockets, agents, credential stores and personal accounts out of
  the guest. Use a guest-local account for development. Browsers, IDEs and tools
  that inspect the repository run inside the guest. Patch the host and guest
  before creating a fresh baseline. The hypervisor and virtual devices remain
  part of the trusted computing base. [Libvirt domain XML and device controls](https://libvirt.org/formatdomain.html) · [VS Code Workspace Trust](https://code.visualstudio.com/docs/editing/workspaces/workspace-trust)
- **Network phases.** The execution guest starts with its virtual NIC absent.
  The simplest intake path stages a project archive and dependencies on
  read-only virtual media. Connected intake or execution is a separate mode
  contingent on a tested host-enforced egress policy. Permit reviewed endpoints
  and DNS only for the relevant phase. Block guest access to host, LAN, VPN,
  link-local and metadata services, and other guests. Account for both IPv4 and
  IPv6. Default libvirt NAT forwards traffic using the host's routing table,
  and an isolated libvirt network can still reach its host-side bridge.
  [Libvirt network forwarding modes](https://libvirt.org/formatnetwork.html)
- **Project-specific data.** Use synthetic fixtures and disposable service
  credentials. For an authorised private fetch, use a repository-scoped,
  short-lived credential in a clean intake environment. Strip credential
  helpers and authentication material from anything staged for the execution
  guest, then revoke or expire access before running project code. Keep
  employer material local unless the assignment permits submission or use
  of external services. For a task specifically suspected of targeting the
  workstation, prefer employer-provided infrastructure or a separate
  disposable machine with approved connectivity.

## Reproducible project setup

The reusable base contains Git, a text editor, ripgrep, jq and certificate
updates. An optional desktop layer can add VS Code without account sync.
Choose a guest-local tool profile after reading the README, manifests,
lockfiles, CI definitions and runtime-version files as text. Record the source
revision, guest architecture, tool versions, service image digests, install
and test commands, access needed and any reproducibility gaps in a local
assignment note.

| Project shape | What to stage or provision inside the guest |
| --- | --- |
| JavaScript or TypeScript | Match the specified Node and npm, pnpm or Yarn versions. Use the matching lockfile. With npm and `package-lock.json`, start with `npm ci --ignore-scripts`. Review required lifecycle scripts before explicit execution. |
| PHP or Laravel | Match PHP and extensions, Composer and the lockfile. Start with `composer install --no-plugins --no-scripts`. Use a guest-local SQLite, MySQL or PostgreSQL fixture as required. |
| Python, Ruby, Go, Rust, Java or .NET | Choose toolchain versions from manifests and CI. Stage locked artifacts where available. Package builds, native extensions, compiler plugins, build plugins and tests can execute project-controlled code. Keep this phase in the execution guest. |
| Containers or multiple services | Review Compose, Dockerfiles, devcontainer features and entrypoints as text. Run a project-compatible engine and synthetic services inside the guest, rootless where supported. Bind test ports inside the guest and use the guest browser. |
| Undocumented, missing a lockfile or requiring a different OS | Ask for supported versions and explicit test steps. Record the exact resolved versions and any missing checksums. Reuse the intake, execution and export boundaries on a suitable disposable platform when the workload needs another OS, GPU or nested virtualisation. |

Static review and guest-local tools such as Semgrep or Trivy can flag issues.
Review scanner configuration and keep scan data inside the guest. Treat scripts,
package plugins, task runners and IDE automation as execution even when they
are presented as setup. [npm ci](https://docs.npmjs.com/cli/v11/commands/npm-ci/) · [Composer CLI](https://getcomposer.org/doc/03-cli.md) · [VS Code Workspace Trust](https://code.visualstudio.com/docs/editing/workspaces/workspace-trust) · [Docker rootless mode](https://docs.docker.com/engine/security/rootless/)

### Stage dependencies for offline use

Gather artifacts in an approved intake environment with the same architecture
and runtime versions as the execution guest. Inspect all manifest URLs and
config first. Copy only the packages or reviewed per-project cache data. Record
expected hashes where the publisher or lockfile provides them, and retain a
SHA-256 manifest of the staged files to verify transfer integrity with
`sha256sum -c SHA256SUMS` in the execution guest.

- **npm.** For public locked dependencies, populate a new cache with
  `npm ci --ignore-scripts --cache ./npm-cache` in disposable intake. Stage
  the reviewed cache data without logs or user configuration, copy it to a
  writable guest directory, then use
  `npm ci --offline --ignore-scripts --cache ./npm-cache`.
  [npm config](https://docs.npmjs.com/cli/v11/using-npm/config/#offline)
- **Composer.** For a locked public project, set `COMPOSER_CACHE_DIR` to a new
  directory and run `composer install --download-only --no-plugins --no-scripts`
  in disposable intake. Stage the reviewed cache and run
  `COMPOSER_DISABLE_NETWORK=1 composer install --no-plugins --no-scripts`
  with the copied cache in the guest. The disconnected NIC enforces offline
  operation even if package tooling attempts a request.
  [Composer CLI](https://getcomposer.org/doc/03-cli.md)
- **Python.** For fully pinned, hashed requirements with compatible wheels,
  run `python -m pip download --only-binary=:all: --require-hashes -r requirements.txt -d wheelhouse`
  in intake. Inside a guest virtual environment, install with
  `python -m pip install --no-index --find-links=wheelhouse --only-binary=:all: --require-hashes -r requirements.txt`.
  If wheels are unavailable, plan a separate guest build.
  [pip download](https://pip.pypa.io/en/stable/cli/pip_download/) · [pip secure installs](https://pip.pypa.io/en/stable/topics/secure-installs/)

For other stacks, use the package manager's supported offline cache or a
project-provided artifact bundle. For a multi-service project, stage approved
OCI images and record their digests before importing into the guest's engine.
For private dependencies, prefer an authorised artifact bundle over copying any
cache generated with credentials. If required artifacts cannot be staged or
verified, record the gap and use the restricted connected workflow only after
its egress checks pass.

## Manual workflow

1. **Prepare once.** On a NixOS desktop whose system configuration you own,
   enable `virtualisation.libvirtd.enable` and `programs.virt-manager.enable`
   in that configuration. Use its normal `nixos-rebuild build` and `switch`
   commands with the existing flake arguments if applicable. To use the
   documented `libvirtd` group access, opt in the designated local account
   through its NixOS user configuration and sign in again after activation.
   Verify KVM availability and run `virsh -c qemu:///system list --all`.
   In virt-manager install the verified guest ISO, update the clean guest,
   install the base tools, and power off. Remove its network interface,
   installer media and sharing devices. In the domain's SPICE graphics XML,
   set `<clipboard copypaste='no'/>` and `<filetransfer enable='no'/>`,
   then verify the local console and disabled sharing. Keep the template
   powered off as `clean-dev`. [NixOS virt-manager setup](https://wiki.nixos.org/wiki/Virt-manager) · [SPICE graphics settings](https://libvirt.org/formatdomain.html#graphical-framebuffers)
2. **Start a project.** Clone the powered-off `clean-dev` in virt-manager,
   with a unique name and its own writable disk. Confirm the clone has no
   virtual network adapter or host sharing before booting. For offline intake,
   create a private directory with `media_dir=$(mktemp -d)` and an empty
   input directory with `mkdir "$media_dir/input"`. Put only selected
   authorised inputs in it, such as a source archive or Git bundle, package
   artifacts and hashes. Create the ISO on the host with
   `(umask 077 && xorriso -as mkisofs -iso-level 3 -r -o "$media_dir/intake.iso" "$media_dir/input")`.
   Import it into an authorised libvirt storage location, attach it as a
   virtual CD-ROM, copy the inputs inside the guest and eject the ISO. Keep
   host permissions scoped to the VM's media file. In the guest, clone a Git
   bundle with `git clone /path/to/source.bundle assignment`. If the employer
   supplied only a source archive, unpack it in the guest and use `git init`
   plus an initial commit of the selected source files before editing. Record
   the starting revision with `BASE_COMMIT=$(git rev-parse HEAD)` and keep the
   SHA in the assignment note for later sessions.
   [xorrisofs manual](https://manpages.debian.org/unstable/xorriso/xorrisofs.1.en.html) · [Git bundle](https://git-scm.com/docs/git-bundle)
3. **Work in the guest.** Inspect the repository and select the toolchain and
   services above. Start at the guest console or open VS Code in Restricted
   Mode. Review any project task or build script before running it. Use
   pre-staged dependencies or stop and gather missing artifacts in clean
   intake. Where an external endpoint is essential during the run, use the
   restricted mode only once its checks below have passed. Continue editing,
   running tests and browsing the app entirely in the guest.
4. **Export the answer.** Compare the result against the recorded start and
   prepare a patch containing only intended changes. For a Git project,
   commit the selected files in the guest and use
   `git diff --no-ext-diff --no-textconv --binary "$BASE_COMMIT" HEAD -- > /tmp/assignment.patch`.
   Power the guest off. For a normal unencrypted QCOW2 guest, an example
   read-only extraction into an empty private staging directory is
   `guestfish --ro --format=qcow2 -a "$GUEST_DISK" -i download /tmp/assignment.patch "$EXPORT_DIR/assignment.patch"`.
   Set `GUEST_DISK` to the clone's host-managed disk path and `EXPORT_DIR` to
   that new directory. Use a maintained libguestfs installation and authorised
   read access so the guest's filesystem stays out of the host kernel.
   Leave the patch unopened on the host. Pass it and the original source
   into a fresh offline clone on read-only media. Review paths, content,
   file modes, binaries and secrets, then use `git apply --check assignment.patch`
   at the recorded Git revision. For an archive, use the same selected
   baseline source files in the review clone. Submit through the agreed
   channel after review.
   [Git diff](https://git-scm.com/docs/git-diff) · [Git apply](https://git-scm.com/docs/git-apply) · [guestfish](https://libguestfs.org/guestfish.1.html) · [libguestfs security](https://libguestfs.org/guestfs-security.1.html)
5. **Return to normal.** Once the deliverable is confirmed, shut down the
   project VM, delete its definition and only the verified project-owned
   disk and writable state, including any per-guest firmware or TPM state.
   Retain the clean base for the next project. Clean up per-project intake
   media, exports and any temporary credential or network policy according
   to the assignment's retention rules. To remove this setup entirely, turn
   off the host opt-in and remove its management grant through the owning
   system configuration, rebuild and sign in again. Preserve authorised
   exports and confirm storage paths before deleting a base. A NixOS
   generation rollback restores system configuration and needs a separate
   decision about guest disks and persistent libvirt state.

## Implementation and acceptance

Build and prove the manual offline workflow first. Then automate base rebuild,
clone creation, status, read-only export and explicit disposal of a selected
clone. Keep the libvirt configuration as the source of the effective devices
and the per-project record as the source of owned storage paths. Never infer
deletion targets from project files or from a domain name alone. Add connected
mode only after its separate egress checks pass.

- [ ] **Host lifecycle.** On an eligible NixOS desktop, record the starting
  generation, build opt-in and opt-out configurations, and perform an
  owner-supervised test and rollback. Verify KVM is used, the authorised
  operator can open the local console and removing the grant takes effect
  after re-login. Check that an existing, unrelated VM is untouched.
- [ ] **Rebuild and reset.** Build the base on a clean host from the recorded
  inputs. Capture versions and time to start. Write a benign sentinel to
  the project disk, delete the clone, then boot a new clone. Verify the
  sentinel is absent, the base digest is unchanged and per-guest writable
  state is unique. Simulate interrupted setup and verify only the exact
  project resources are eligible for cleanup.
- [ ] **Protect host and network.** Inspect defined and running domain
  devices, host mounts and console settings, and confirm the offline guest
  has no usable NIC before and after reboot. Verify no shared clipboard,
  files, devices or forwarded agents are available. If restricted networking
  is implemented, use benign endpoints you control to prove the allowlist
  succeeds while host, LAN, VPN, metadata and unapproved internet destinations
  fail. Check DNS and IPv4/IPv6, including after reboot and policy failure.
- [ ] **Reproduce real shapes.** Start from new clones for representative
  fixtures covering locked Node, PHP with a database, a Python or compiled
  toolchain and a multi-service project. Verify install, build, test and
  offline app access where applicable. Use a fixture with a harmless
  install-script sentinel to prove the initial script-disabled install
  skips it. Document a fixture that requires connected access and the
  resulting decision.
- [ ] **Recover only the deliverable.** Demonstrate read-only export and
  review against the source revision with a synthetic patch and seeded
  unwanted files. The reviewed patch applies in a fresh guest, contains
  only the expected change, and survives disposal of the project VM.
  Measure the time from clone to task-ready and from export to reset,
  and include the results with the host and guest configuration revision.
