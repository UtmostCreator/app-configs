---
documentation:
  schema_version: 1
  id: DOC-0155
  kind: research
  status: recorded
  summary: "LibreOffice, ONLYOFFICE and Microsoft Office compared from published sources, with preview tools"
  relations:
    related: [ADR-0071]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Office suites and preview tools compared

[ADR-0071](../architecture/decisions/0071-office-suites-by-profile.md) holds the proposal, the gates and the safety limits. This text was moved from that record on 2026-12-23.

Evidence labels: **V** = read from a vendor page or package metadata on 2026-12-22; **R** = secondary report; **U** = unverified. Nothing here was installed or measured.

## Detailed comparison

| Aspect | LibreOffice | ONLYOFFICE Desktop Editors | Microsoft Office |
| --- | --- | --- | --- |
| Version checked | 26.8.3 (V) | 10.0.0 (V) | Microsoft 365 Apps; Office 2024 is the one-time purchase (V) |
| Licence | MPL-2.0 and LGPL-3.0+ (V) | AGPL-3.0 (V) | Proprietary; subscription or one-time purchase (V) |
| Linux | Kernel 4.18+, glibc 2.27+ (V) | 64-bit, kernel 3.8+; arm64 since 9.2.1 (V) | No desktop version. Office on the web needs a connection |
| macOS | 11+, Intel and Apple silicon (V) | 10.13+, Intel and Apple silicon (V) | Three most recent versions (R); the cask needs macOS 15+ (V) |
| Windows | 10 and 11 (V) | 7 to 11 x64, 11 Arm64 (V) | 11; Windows 10 is no longer supported (R) |
| Nix package at the pinned revision | `libreoffice` 26.8.3.1, Linux only (V) | `onlyoffice-desktopeditors` 10.0.0, Linux only (V) | None |
| Homebrew cask | `libreoffice` (V) | `onlyoffice`, self-updating (V) | `microsoft-office`, self-updating; not used (V) |
| winget id (winstall.app listing) | `TheDocumentFoundation.LibreOffice` (V) | `ONLYOFFICE.DesktopEditors` (V) | `Microsoft.Office`, which is Microsoft 365 Apps for enterprise; not used (V) |
| Full Nix closure, before sharing | 2.7 GiB (V) | 1.9 GiB (V) | Not applicable |
| Stated minimum RAM | 256 MB, 512 MB recommended (V) | 2 GB (V) | U |
| Niri and Wayland | Native Wayland expected (U) | Reported to run through XWayland, with an older report of slowness (R); Niri config has `xwayland-satellite` | Not applicable |
| Native format | ODF; imports and exports OOXML | OOXML | OOXML |
| DOCX, XLSX and PPTX fidelity | Unmeasured. 26.8.1 and 26.8.3 fixed several OOXML faults (R) | Unmeasured. The best-fidelity claim is the vendor's own (R) | Reference |
| ODF files | Native, strongest | Supported; quality U | Supported; quality U |
| Legacy DOC, XLS, PPT | Broad import and export | Opens; save path U | Native |
| Interface | Menus or optional tabbed layout | Ribbon-like, closest to Microsoft Office | The original ribbon |
| Advanced Excel (Power Query, Power Pivot, data model) | No equivalent assumed; U | No equivalent assumed; U | Full on Windows; parts are missing on macOS (U) |
| VBA macros | Partial: "not complete" by its own help (V) | Not run natively; JavaScript macros, with a VBA converter since 9.0 (R) | Full on Windows and macOS |
| Macro safety | Security levels; default to confirm in the trial (U) | 10.0 fixed two macro sandbox bypasses, so older versions are unsafe (V) | On Windows, blocks macros in files from the internet; this does not cover macOS (V) |
| Command-line conversion | **Yes**: `soffice --headless --convert-to pdf` (V) | Not documented for the desktop app; Document Builder is a separate product (R) | Microsoft neither recommends nor supports unattended automation (V) |
| AI features | None built in (R) | Not in the default package since 10.0. The add-on can run PowerShell and Bash, so do not install it (V) | Copilot and connected experiences; employer policy decides |
| Telemetry | Opt-in expected (U) | U | Optional diagnostic data is on by default. Required service data is sent even at the lowest level (V) |
| Live co-editing | No | Through a connected server | Through OneDrive or SharePoint |
| Extra maintenance | Lowest: one Nix package | Track security releases closely | Employer |

## Other suites considered

| Suite | Why it is not a finalist |
| --- | --- |
| Collabora Office | LibreOffice technology with a newer interface. Desktop version is about a year old; nixpkgs has 25.04 while upstream is at 26.04. Revisit in 2027 |
| FreeOffice, SoftMaker Office | Proprietary; blocked by the current nixpkgs settings. Only if both finalists fail |
| WPS Office | Proprietary, and needs a privacy review first |
| Apple iWork | macOS only, and must export to Office formats |
| Apache OpenOffice | Limited modern Office-format saving; LibreOffice covers the same ground |
| Calligra | No established parity across the three systems |
| Google Docs, Office on the web | Not offline |

## Preview tools

| Tool | OS | Needs | Assessment |
| --- | --- | --- | --- |
| Quick Look | macOS | Nothing | Built in; use it first. Office previews are basic (R) |
| [QuickLook](https://github.com/QL-Win/QuickLook/wiki/Available-Plugins) with OfficeViewer | Windows | Plugin | Works without Microsoft Office (V). Personal only; needs an owner decision |
| [PowerToys Peek](https://learn.microsoft.com/en-us/windows/powertoys/peek) | Windows | Possibly Office | Supports Office documents; the page does not say whether Office is required (V) |
| [Aurochs Office Viewer](https://marketplace.visualstudio.com/items?itemName=trkbt10.aurochs-office-viewer) | VS Code, all | Nothing | MIT, read-only, offline, also reads legacy formats and PDF (V). Very young: 1,350 installs, no ratings, 18 GitHub stars. Trial with dummy files |
| [Office Viewer](https://marketplace.visualstudio.com/items?itemName=imfing.office-viewer-vscode) | VS Code, all | Nothing | Claims offline rendering of DOCX, XLSX and PPTX; 7,122 installs, version 0.1.2 (V). Licence and source not confirmed |
| [office.yazi](https://github.com/macydnah/office.yazi) | Linux, macOS, Windows | **LibreOffice** and `pdftoppm` | MIT (V). Packaged as `yaziPlugins.office`. See the scope note in ADR-0071 |
| `pandoc` into `glow` | Linux, macOS, WSL | `pandoc` | Text only. pandoc 3.11 reads DOCX, XLSX, PPTX and ODT (V) |
| `doxx`, `xleak` | Linux, macOS, WSL | Nothing | About 50 MiB each; Word and Excel only; early 0.x versions |
| `rga` | Linux, macOS, WSL | `nix run nixpkgs#ripgrep-all` | Searches inside documents; which Office formats work is U |
| GNOME Sushi | Linux | Nautilus | Skip: the Niri install has no GNOME desktop (ADR-0047) |

## Sources

Read on 2026-12-22.

- **LibreOffice:** [system requirements](https://www.libreoffice.org/get-help/system-requirements/), [command-line parameters](https://help.libreoffice.org/latest/en-US/text/shared/guide/start_parameters.html), [VBA support](https://help.libreoffice.org/latest/en-US/text/sbasic/shared/vbasupport.html), [26.8.1 fixes](https://linuxiac.com/libreoffice-26-8-1-lands-with-40-fixes-across-the-office-suite/) (secondary), [26.8.3 fixes](https://windowsreport.com/libreoffice-fixes-excel-and-powerpoint-compatibility-issues-in-latest-update/) (secondary), [no AI in 26.8](https://itsfoss.com/news/libreoffice-26-8-release/) (secondary). The official 26.8 release notes blocked automated reading, so check them by hand.
- **ONLYOFFICE:** [system requirements](https://helpcenter.onlyoffice.com/desktop/installation/desktop-sys-reqs), [Windows install](https://helpcenter.onlyoffice.com/desktop/installation/desktop-install-windows.aspx), [licence and offline use](https://github.com/ONLYOFFICE/DesktopEditors), [changelog](https://github.com/ONLYOFFICE/DesktopEditors/blob/master/CHANGELOG.md), [Wayland request](https://feedback.onlyoffice.com/forums/966080-your-voice-matters/suggestions/50869367-add-native-wayland-support-on-the-desktop-linux-cl), [slowness report](https://community.onlyoffice.com/t/desktop-editors-poor-performance-wayland-ubuntu-24-04/9278).
- **Microsoft Office:** [activation and the 30-day rule](https://learn.microsoft.com/en-us/microsoft-365-apps/licensing-activation/overview-licensing-activation-microsoft-365-apps), [Microsoft 365 and Office 2024](https://support.microsoft.com/en-us/office/what-s-the-difference-between-microsoft-365-and-office-2024-ed447ebf-6060-46f9-9e90-a239bd27eb96), [system requirements](https://support.microsoft.com/en-us/office/system-requirements/system-requirements-for-microsoft-365-for-business-education-and-government-use), [privacy controls](https://learn.microsoft.com/en-us/microsoft-365-apps/privacy/overview-privacy-controls), [macro blocking](https://learn.microsoft.com/en-us/microsoft-365-apps/security/internet-macros-blocked), [unattended automation](https://learn.microsoft.com/en-us/office/client-developer/integration/considerations-unattended-automation-office-microsoft-365-for-unattended-rpa).
- **Packages:** nixpkgs revision `898d20eb25585b8c1943adfe41b3da52a14f4575` (the pinned lock), the Homebrew cask API and [winstall.app](https://winstall.app/).
