---
documentation:
  schema_version: 1
  id: T-0075
  kind: ticket
  status: in_progress
  summary: "Declarative Niri clipboard sanitisation"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0075: Declarative Niri clipboard sanitisation

Status: in progress. The owner confirmed on 2026-12-31 that ChatGPT tracking must be removed and that clipboard history should never save the tagged version.

## Current approach

Clean the link at the source before the first clipboard write. A paste filter is too late for history and a desktop watcher can replace a newer copy. Keep Vicinae as the existing history provider. The earlier watcher proposal below is retained for context only.

Start with the exact URL query field `utm_source=chatgpt.com`. Preserve other fields, fragments and encoding. Check ordinary selections, link targets, the response Copy button and the browser’s Copy link address separately. Use synthetic links and check the first paste and Alt+V for both plain text and rich links. A path that still stores the tagged version remains open. The separate Mermaid marker cases below also remain open.

The browser trial belongs with the [userscripts](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30), outside the managed desktop setup. Disable the trial script and reload the tab to undo it. Never rewrite saved history, log copied content or read the system clipboard.

Opened 2026-12-16. The owner wants ordinary copy/paste to automatically remove
ChatGPT-generated Mermaid anchors and tracking parameters, including when they
occur inside multiline text. Preserve normal clipboard and clipboard-history
workflows. No new permanent clipboard manager or shell choice is requested.

## Browser trial, 2026-12-31

The standalone userscript `chatgpt-clean-copy-trial.user.js` is outside this repository and has not been installed. Version `2026.12.31.3` passed 76 Firefox fixture checks and 9,330 combinations of exact, repeated, empty and unrelated query fields in Node. The previous version left a Mermaid marker in HTML when formatting split it across two nodes. The fix checks the whole line and deletes matching characters from the detached copy. It also preserves a longer value such as `chatgpt.com.example` across formatting.

**Brave and Firefox in disposable Niri guests.** A local page loaded the script directly in both browsers. Firefox 162.0.1 ran from its Nix store path because the guest profile omitted it. The first paste after Ctrl+C had the clean link in plain text and HTML. A button using `writeText` and the browser's Copy link address both gave the expected clean text. A split marker disappeared from both formats. Alt+V showed the four expected entries. A search for `utm` returned no results. In a separate Brave run, searching for the older button entry and pressing Enter pasted its clean text. The DMS welcome panel appeared during earlier keyboard runs. The final runs stopped DMS in the guests. No laptop clipboard or history was read.

**Menu tradeoff.** Copy link address bypassed the copy event and kept the tracking field in the old version. The trial briefly changes the link target while the browser builds its menu. The original target was back by the first paste in both browsers. Other menu actions such as opening a new tab can also receive the clean URL.

### First paste and history recall

In fresh Niri guests with Dux running, load the same script directly on a local test page in Brave and Firefox 162.0.2. Use only synthetic data.

1. Select `https://example.org/path?q=1&utm_source=chatgpt.com#ok` and press Ctrl+C. The first Ctrl+Shift+V in Ghostty delivered exactly `https://example.org/path?q=1#ok` to a test input reader.
2. Copy the same URL with a `button` prefix and a space through `writeText`. Paste into a new VS Code text file and save. Both files contained the prefix and the cleaned URL.
3. Copy the selection again, then search for `button` in Alt+V. In both browsers the older entry pasted as clean plain text.

**Rapid copies.** In each browser, run 12 pairs of consecutive Ctrl+C operations followed immediately by Ctrl+V into a rich text field. All 24 pastes across both browsers retained the second URL’s sequence number and `#seed` in both text and link destination, with `utm_source` removed. From the last copy event to editor input, median and nearest-rank P95 were 76.5 and 117 ms in Firefox and 82 and 102 ms in Brave. These times include simulated keystrokes and focus changes. With 12 samples per browser the P95 is the maximum. Filter overhead remains unmeasured.

**History exclusions.** In a separate guest, use `wl-copy` for two ordinary words, a third dummy word marked `--sensitive` between them and a 160 × 100 PNG. Vicinae 0.31.2 showed three items, including the image preview. Search found the ordinary control and no match for the sensitive word. This checks the hint only. It cannot prove which hints other applications send or rule out a transient write.

**Image recall and pins.** In a disposable guest, copy a 160 × 100 PNG and then a word. Press Alt+V, Down and Enter. The PNG returned by `wl-paste` matched the original byte for byte. Take no screenshots between copying and selecting by position. An earlier Niri screenshot taken with `--path` appeared in history and changed the order.

In another guest, copy `pineapple`, search for it in Alt+V, press Ctrl+B and select Pin. Copy `peach` and restart the guest’s `vicinae.service`. The pinned word stayed first, its menu offered Unpin and selecting it returned exactly `pineapple`.

**Still open.** Test the userscript on ChatGPT after installation, including its response Copy button. Verify the first paste, image recall, pinned entries and sensitive exclusions on the laptop using disposable content. Confirm the history provider before closing G06.

## Scope and evidence

Reviewed repository main at `b5820a4a` on 2026-12-16.
This is source evidence, not an inventory of the running physical session.

- [Niri Home Manager profile](../../../../nix/hosts/linux-niri/home.nix)
  imports [Vicinae](../../../../nix/modules/home/vicinae.nix);
  [Niri KDL](../../../../nix/hosts/linux-niri/config.kdl) binds Alt+V to its history.
- [Dux](../../../../nix/hosts/linux-niri/dux.nix) explicitly
  disables Dux clipboard history. ADR-0013 and ADR-0049 retain Vicinae; the permanent history owner (G06) is still open.
- [Workflow apps](../../../../nix/hosts/linux-niri/workflow-apps.nix) stages
  wl-clipboard, but the link-farm output is not an installed package profile.
  Declare it in the sanitiser's runtime closure rather than assuming PATH.
- [Nixpkgs lock](../../../../nix/flake.lock) points to
  `b758f1622588b4d5ce019971748a68be80e5943c`: Niri 26.04, Vicinae 0.30.0,
  wl-clipboard 2.3.0, Dux 2.1.2, Noctalia 5.5.0, Elephant 2.22.0. The Vicinae
  Home Manager input supplies the module, not the binary. The 0.30.1
  comment/observations elsewhere do not establish the effective Niri package;
  verify the actual running versions before activation.
- The existing [clipcopy script](../../../../home/dot_local/bin/executable_clipcopy)
  is a portable stdin-to-clipboard adapter. Keep its raw-copy contract;
  changing it alone would miss graphical application copies.

Related decisions: [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md),
[ADR-0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md),
[ADR-0046](../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md) (one owner per component),
[ADR-0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md),
[ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md).
The shell trial order and launcher comparison remain unchanged.

This ticket is the only full record of the proposal; ADR-0027 links here. It is
specific to Niri and changes no Windows or macOS decision. The
[Niri desktop register](../../../platforms/nixos/niri-desktop-register.md) tracks
gap G06, which this ticket does not close.

## Original options and proposed design

| Option | Findings |
| --- | --- |
| Vicinae-native custom command | The pinned [preferences](https://github.com/vicinaehq/vicinae/blob/v0.30.0/src/server/src/builtins/clipboard/clipboard-preferences.hpp) and [public clipboard API](https://github.com/vicinaehq/vicinae/blob/v0.30.0/src/typescript/api/src/api/clipboard.ts) expose history controls and explicit read/write operations, not a documented automatic content-transform hook. A manual command is useful but insufficient for automatic copy. |
| Elephant or shell history | Elephant [v2.22.0 clipboard provider](https://github.com/abenz1267/elephant/tree/v2.22.0/internal/providers/clipboard) edits saved items and uses wl-paste watch; no automatic rule hook identified. [Noctalia 5.5.0](https://docs.noctalia.dev/noctalia/v5.5.0/configuration/shell/) provides clipboard history settings, not a documented equivalent. Neither is selected as permanent owner. |
| CopyQ | [Automatic commands](https://copyq-docs.readthedocs.io/en/latest/writing-commands-and-adding-functionality.html) support regex matching and clipboard transformations, but adding another history manager or changing the owner conflicts with the existing trial policy. Do not install for this ticket. |
| wl-clipboard + stateless Python standard-library filter | Earlier Niri proposal: use the data-control event watcher, no polling and no second history database. Plain-text changes only; independent of the history frontend. Test limitations below before selecting/activating. |
| Source-level browser sanitisation | Alternative if cleaning before clipboard publication or preserving rich text is required. Scope to ChatGPT, verify both selected-content copy and programmatic Copy buttons; not a system-wide replacement. |

Propose a Home Manager module named `clipboard-sanitiser.nix` in
`nix/modules/home/`, imported only by the integrated `linux-niri` profile.
Package a small pure filter and a separate clipboard adapter in
`clipboard-sanitise.py` under `nix/modules/home/scripts/` with absolute pinned
Python and wl-clipboard paths. Expose a manual stdin mode for testing and
intentional clean copies. Do not silently alter `clipcopy` or other platforms.

The optional user service should be session-bound (`graphical-session.target`
or the verified Niri-specific target, with matching stop lifecycle), restart
on failure with backoff, require a valid Niri/Wayland session, and not start in
GNOME, WSL, macOS, at boot, or across logout. Avoid privileged input devices,
network access, clipboard storage, and content-bearing logs. Start with the
service disabled until guest acceptance; enable the approved Niri profile
after the owner reviews results. No new launcher or background history daemon.

Example proposed configuration (not implemented):

```nix
myConfig.clipboardSanitiser = {
  enable = true;
  removeChatGPTMermaidAnchors = true;
  removeTrackingParameters = [ "utm_source=chatgpt.com" ];
  ignoreSensitive = true;
  preserveRichText = true;
};
```

Prefer structured, exact rules over arbitrary global removal. The initial
pure filter must be idempotent, preserve bytes/Unicode/line endings outside
matches, and handle URL query delimiters correctly. Add bounded text size,
runtime timeout and explicit opt-in for any plain-text conversion of rich
clipboard selections. Use `wl-paste --watch` only as a candidate event
transport; recheck current data/metadata immediately before writing, skip
non-text and sensitive offers (including the password-manager hint) and
unchanged content, and coalesce/serialize competing events. Never clear the
clipboard on a failed read, invalid rule, interrupted process or write failure.

## Initial fixtures

| Input | Expected result |
| --- | --- |
| `before #chatgpt-mermaid-r_28j after` | `before  after` (other whitespace unchanged) |
| `before \#chatgpt-mermaid-*r_28j* after` | `before  after` |
| `https://example.com?utm_source=chatgpt.com` | `https://example.com` |
| `https://example.com?utm_source=chatgpt.com&id=42` | `https://example.com?id=42` |
| `https://example.com?id=42&utm_source=chatgpt.com&view=full#section` | `https://example.com?id=42&view=full#section` |
| `https://example.com?id=42&utm_source=chatgpt.com#section` | `https://example.com?id=42#section` |
| `https://example.com?utm_source=chatgpt.com.evil` | Unchanged |
| `https://example.com?utm_source=other&id=42` | Unchanged |

Include repeated occurrences, Markdown links, literal escape/star variants,
non-matching Mermaid identifiers, URL fragments, first/middle/last/sole
parameters, encoded parameters (do not decode or re-encode unrelated data),
multi-line/CRLF, trailing newlines, Unicode and no-match cases. Avoid global
whitespace trimming. Distinguish the exact requested anchor format from
ordinary headings or code that merely contain `chatgpt-mermaid`.

## Acceptance and rollout

Apply the safety, format and history checks to every copy path. The service and watcher checks below apply only if that earlier design is reconsidered.

- [ ] **P0 — non-destructive:** pure filtering is deterministic and idempotent.
  Without an exact match no clipboard write occurs. Images, files, unsupported
  types, password-manager/sensitive offers and empty/clear events remain
  untouched. Clipboard text, including synthetic password fixtures, is never
  logged, transmitted or persisted by the sanitiser. Sensitive hints are
  best-effort; their absence does not establish non-sensitive content.
- [ ] **P0 — ownership/race:** serialize or coalesce handlers; exercise rapid A/B
  copies, content changes during the filter, repeated/self-generated events,
  clipboard clear and failure. Never knowingly overwrite a newer selection.
  A read-then-write CLI recheck is not an atomic compare-and-set; if stress
  testing finds clobbering or strict no-lost-copy semantics are required,
  do not activate the watcher. Evaluate a more appropriate transport or
  source-level sanitisation before proceeding.
- [ ] **P0 — format:** preserve unchanged MIME offers exactly. Default to
  skipping rich/multi-format selections where safe preservation cannot be
  proven; do not offer mixed inconsistent text/HTML. Try actual ChatGPT
  selected-text copy, Copy-response and copied URLs in Brave/Firefox,
  then paste into VS Code, Ghostty and a GUI editor. If the desired copy
  paths are skipped, document the gap and use a verified source-side
  approach or approved explicit plain-text conversion; do not claim all
  clipboard copies are covered.
- [ ] **P1 — history:** verify Alt+V and ordinary history, image history,
  pinned entries, sensitive exclusions, original/cleaned entry duplication,
  and copying from history. Confirm exactly one history provider, no extra
  history database, and no feedback loop. Independent listeners can
  observe the raw selection before sanitisation; no promise that the
  original entry is never indexed.
- [ ] **P1 — lifecycle:** verify Niri-only unit scope, correct pinned executables,
  login/logout, service restart, suspend/resume, failure recovery and
  disable/rollback. An immediate paste may precede asynchronous filtering;
  quantify copy-to-clean latency and test fast paste, not just delayed paste.
- [ ] **P1 — performance:** compare event-to-clean latency (median/P95), idle
  RSS/CPU, process launches per changed/unchanged copy and journal metadata
  on the existing guest. No polling, no second history store and no
  significant regression to normal clipboard operations.
- [ ] Add pure-filter and stubbed-watcher tests in a new
  `clipboard-sanitiser.bats` suite under `tests/bash/`. Retain the existing
  clipcopy tests, then extend the
  [graphical guest checks](../../../../nix/tests/niri-graphical.py) and
  applicable session/ownership checks. Save only synthetic fixture data.
- [ ] Run affected Bats suites, repository validation hooks,
  `nix flake check ./nix`, integrated Niri toplevel build, and the applicable
  authenticated session/graphical tests. Record outcomes before landing code;
  test the physical host before declaring live acceptance.
- [ ] Provide a documented service stop and declarative disable, preserving
  Vicinae history/settings and the prior NixOS generation. Reconcile G06
  only when its separate owner-selection evidence is complete.

At proposal time, no implementation, build, activation, live clipboard tests or permanent
owner selection has been performed for this ticket. The previous standalone
regex sketch passed eight isolated sample checks, not these integration gates.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| G06 | P0 | No final clipboard history provider | The owner chooses one, and duplicates are removed | [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) |
