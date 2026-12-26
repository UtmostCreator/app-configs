---
documentation:
  schema_version: 1
  id: TPL-0044
  kind: reference
  status: active
  summary: "What a Bash test can reach on this computer, and what enforces each limit"
  review:
    approval_ref: unknown
    summary_by: agent
---

# The test box

**Can a broken test or script damage this computer?** On Linux the kernel refuses it.
On macOS only part of that protection exists; see the last column.

The Bash tests run only through `bash ops/run-bats.sh`. It starts itself again in a box:
[bubblewrap](https://github.com/containers/bubblewrap) on Linux, `sandbox-exec` on macOS.
If the box cannot start, no test runs, on GitHub too. Plain `bats` refuses
before the first test. No setting of the runner turns this off.

**How does the runner know that it is in the box?** On Linux it asks the kernel, each
time: no rights and no way to gain them, the filter on system calls, no network, `/run`
and your home covered, process numbers of its own, no file open from outside, and nothing
writable in reach except the scratch folders. No file, name or
variable is enough. If its own box does not pass, it stops and says why. On macOS it
tries two things that the sandbox refuses: to write to your home, and to start another one.

| Guarantee | Linux: enforced by | macOS |
| --- | --- | --- |
| No write to your home, the repository, `/etc`, `/var` or the Nix store | Kernel: the disk is mounted read-only | Sandbox, for your home, Homebrew, `/etc`, `/Library`, `/Applications` and `/usr/local` |
| Your own files cannot be read | Kernel: empty folders cover your home, wherever it is, and every folder at the top of the disk that is not of the system, such as `/home`, `/mnt` or `/data`. Only the repository and the program folders on `PATH` show. What you can read in the system folders (`/etc`, `/var`, `/usr`, `/opt`), such as `/etc/hosts` or a disk mounted there, stays readable | No |
| No Nix service, SSH agent, systemd, D-Bus or Docker | Kernel: empty folders cover the places of their sockets, and an empty file covers every other socket that is open when the run starts, except one case under "What is left" | No |
| No network | Kernel: a network of its own with only `lo`, and a filter that refuses vsock, which ignores that network | No |
| No other programs of this computer | Kernel: process numbers of its own, and a filter that refuses a new view of the control groups. With one, a test could stop your session | No |
| No extra rights | Kernel: no capabilities, and `sudo` cannot gain any (`NoNewPrivs`) | Only `sudo`, `launchctl` and `softwareupdate` are refused |
| No open files of the caller | The runner closes them before it starts the box. Output that goes to a file passes through a pipe, so a test cannot read or change earlier lines. A terminal is passed on as it is | Closed too, but a log file is passed on |
| No settings or secrets of the caller | The box gets a short list of variables, in `tests/lib/isolation.sh`. A filter refuses the keys of your session | No |

A test can write to its scratch folder, `/tmp`, `/var/tmp` and `/dev` of the box. They
vanish afterwards. A box that a test starts inside this one cannot reach more than it does.

## Nix

Nix in the box has a store of its own in the scratch folder. That is a setting, and a
script can ignore it. The protection does not rest on it: the real store is mounted
read-only and the Nix service that could write to it is not in the box. So a script that
asks for the real store gets an error.

## Help, not protection

- The stand-ins that block `brew`, `nixos-rebuild` and others only give a clear message
  when a test forgot its own. A script can go around them with a full path.
- The check in some scripts that a test uses a scratch folder.
- The comparison of Homebrew and the repository before and after a run.

## What is left

- This protects against a mistake in a test or a script, not against a person who starts
  the runner with changed tools: a false `bwrap`, or Bash functions of their own.
- The runner does not check what is in the filter, shared memory between programs, or a
  service that somebody puts back below `/run`. Its own box is safe there because of how it
  is started; `tests/bash/test-isolation.bats` checks the filter and the services.
- A test can use the processor, memory and disk space of its scratch folder.
- A fault in the Linux kernel could let a test out. A virtual machine would be stronger.
- The part that runs outside the box reads one line of numbers and the test report from
  the scratch folder, never through a link. A test could make them say something untrue.
- Plain `bats` runs lines outside a `@test` before it refuses, and `--setup-suite-file`
  skips the refusal. Always use `bash ops/run-bats.sh`.
- A socket that a service opens in a readable folder after the run started, or from a
  container, is not covered. Nor is one in a system folder that its service opened with a
  relative name: the kernel does not say where it is.
- What you type can be read by a test when the run is in a terminal.
- On macOS: every line above that says "No".

`tests/bash/test-isolation.bats` checks the Linux column, also with settings that try to go
around it. It uses made-up folders, never a real clean-up. The filter is
`isolation_seccomp` in `tests/lib/isolation.sh`, for x86-64 and ARM64; on another processor
no test runs.
