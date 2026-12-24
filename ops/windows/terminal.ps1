# fish as the default Windows Terminal shell on the personal Windows PC, with PowerShell 7
# as the fallback: suggestions, prompt and colours for both (ADR-0091).
# Run by hand; no other repo script, WSL or CI runs it. No administrator rights needed.
#
#   powershell -ExecutionPolicy Bypass -File ops\windows\terminal.ps1          # report only, changes nothing
#   powershell -ExecutionPolicy Bypass -File ops\windows\terminal.ps1 -Apply   # write the files below
#   powershell -ExecutionPolicy Bypass -File ops\windows\terminal.ps1 -Undo    # remove them again
#
# MSYS2, PowerShell 7 and Starship come from ops\windows\winget\home.json, which you import.
# The only thing -Apply installs is the fish package, inside MSYS2 (C:\msys64), when it is missing.
# Files it owns (overwritten by -Apply, deleted by -Undo):
#   %LOCALAPPDATA%\app-configs\terminal\profile.ps1     key bindings, suggestions, prompt
#   %LOCALAPPDATA%\app-configs\terminal\starship.toml   the shared prompt, without its Python part
#   %LOCALAPPDATA%\app-configs\terminal\previous-default.txt   the default profile before fish, for -Undo
#   %LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\app-configs\terminal.json   fish profile, colours, font
#   %USERPROFILE%\.config\fish\conf.d\app-configs.fish   PATH, prompt and theme for fish
# In files of yours it changes two things: one marked block in the PowerShell 7 profile, and
# the "defaultProfile" value in the Windows Terminal settings.
# Exit codes: 0 done, 1 failed, 2 usage error.
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Apply,
    [switch]$Undo
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$StarshipSource = Join-Path $RepoRoot 'home\dot_config\starship\starship.toml'
$FontFace = 'JetBrainsMono Nerd Font'
$FishGuid = '{8c1f6d0e-3b52-4a7e-9d15-6f2b7c94e0a1}'
$BlockStart = '# >>> app-configs terminal >>>'
$BlockEnd = '# <<< app-configs terminal <<<'

function Say { param([string]$Message) Write-Host "terminal: $Message" }

# Seam: the folders. Tests point them at a temporary directory.
function Get-Roots {
    return @{ Documents = [Environment]::GetFolderPath('MyDocuments'); Local = $env:LOCALAPPDATA; Home = $env:USERPROFILE; Msys = 'C:\msys64' }
}

# Seam: runs a command in MSYS2's own shell and returns its exit code.
function Invoke-Msys {
    param([string]$Command)
    & (Join-Path (Get-Roots).Msys 'usr\bin\bash.exe') -lc $Command | Out-Host
    return $LASTEXITCODE
}

# Installs fish inside MSYS2. A fresh MSYS2 needs two update rounds: the first can replace
# the running shell itself.
function Install-Fish {
    Say 'installing fish inside MSYS2 (about a minute)'
    [void](Invoke-Msys 'pacman --noconfirm -Syuu')
    if ((Invoke-Msys 'pacman --noconfirm -Syuu && pacman --noconfirm -S --needed fish') -ne 0) { throw 'pacman could not install fish; run the command again when you are online' }
}

# Seam: is a program installed? A new install is not on the PATH of an open window yet.
function Test-Program {
    param([string]$Name)
    if (Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue) { return $true }
    $known = @{
        pwsh     = @("$env:ProgramFiles\PowerShell\7\pwsh.exe", "$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe")
        starship = @("$env:ProgramFiles\starship\bin\starship.exe")
    }
    return [bool]($known[$Name] | Where-Object { Test-Path -LiteralPath $_ })
}

# Seam: is the font installed, for this user or for everyone?
function Test-Font {
    param([string]$Face)
    Add-Type -AssemblyName System.Drawing
    $fonts = New-Object System.Drawing.Text.InstalledFontCollection
    return [bool]($fonts.Families | Where-Object { $_.Name -eq $Face })
}

function Get-Paths {
    $r = Get-Roots
    $own = Join-Path $r.Local 'app-configs\terminal'
    return @{
        UserProfile = Join-Path $r.Documents 'PowerShell\Microsoft.PowerShell_profile.ps1'
        Own         = $own
        Settings    = Join-Path $own 'profile.ps1'
        Starship    = Join-Path $own 'starship.toml'
        Fragment    = Join-Path $r.Local 'Microsoft\Windows Terminal\Fragments\app-configs\terminal.json'
        Fish        = Join-Path $r.Home '.config\fish\conf.d\app-configs.fish'
        FishExe     = Join-Path $r.Msys 'usr\bin\fish.exe'
        MsysBash    = Join-Path $r.Msys 'usr\bin\bash.exe'
        Previous    = Join-Path $own 'previous-default.txt'
        WtSettings  = Join-Path $r.Local 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
    }
}

function New-ProfileText {
    return @'
# Written by ops/windows/terminal.ps1 (ADR-0091). Do not edit: -Apply overwrites this file.
# PowerShell 7 only, and only in a real console: suggestions fail when output is redirected.
if ($PSVersionTable.PSVersion.Major -lt 7 -or [Console]::IsOutputRedirected -or [Console]::IsInputRedirected) { return }

if (Get-Module PSReadLine) {
    # Grey suggestion while you type: Right arrow accepts it, F2 shows a list.
    try { Set-PSReadLineOption -PredictionSource HistoryAndPlugin -PredictionViewStyle InlineView } catch { }
    # Up and Down search the history for what is already typed.
    Set-PSReadLineOption -HistorySearchCursorMovesToEnd
    Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
}

if (Get-Command starship -CommandType Application -ErrorAction Ignore) {
    $env:STARSHIP_CONFIG = Join-Path $PSScriptRoot 'starship.toml'
    Invoke-Expression (& starship init powershell)
}
'@
}

# fish settings. No login shell and no MSYSTEM: programs started from fish inherit both, and
# Git Bash would then read the wrong setup. So the Unix tools are put on PATH here.
function New-FishText {
    param([string]$StarshipPath)
    $toml = $StarshipPath.Replace('\', '/').Replace("'", "\'")
    return (@'
# Written by ops/windows/terminal.ps1 (ADR-0091). Do not edit: -Apply overwrites this file.
# Your own settings belong in ~/.config/fish/config.fish.
set -gx PATH /usr/local/bin /usr/bin (string match -v -r '^/usr(/local)?/bin$' -- $PATH)
status is-interactive; or return

set -g fish_greeting
fish_config theme choose Nord 2>/dev/null
# Nord's own suggestion grey is hard to read on its background.
set -g fish_color_autosuggestion 7B88A1

if command -q starship
    set -gx STARSHIP_CONFIG '@TOML@'
    starship init fish | source
end
'@).Replace("`r`n", "`n").Replace('@TOML@', $toml) + "`n"
}

# The shared Starship config, without [custom.untracked]: that part runs python3, which
# this PC does not have. Throws when the shared file no longer has the expected shape.
function ConvertTo-WindowsStarship {
    param([string]$Text)
    $out = New-Object 'System.Collections.Generic.List[string]'
    $skip = $false; $inString = $false; $tables = 0; $uses = 0
    foreach ($line in ($Text -split "`r?`n")) {
        if (-not $inString -and $line -match '^\[') {
            $skip = $line -match '^\[custom\.untracked\]\s*$'
            if ($skip) { $tables++ }
        }
        if (([regex]::Matches($line, "'''")).Count % 2 -eq 1) { $inString = -not $inString }
        if ($skip) { continue }
        if ($line -match '^\$\{custom\.untracked\}\\$') { $uses++; continue }
        $out.Add($line)
    }
    $result = $out -join "`n"
    if ($tables -ne 1 -or $uses -ne 1 -or $inString -or $result -match 'custom\.') {
        throw 'the shared starship.toml changed: check its custom modules, then update ConvertTo-WindowsStarship'
    }
    return "# Written by ops/windows/terminal.ps1 from home/dot_config/starship/starship.toml. Do not edit.`n" + $result
}

# A Windows Terminal fragment: it adds a colour scheme and changes only the PowerShell 7
# profile. The user's settings.json is not touched and wins over it.
function New-FragmentText {
    param([bool]$WithFont)
    $r = Get-Roots
    $drive = $r.Home.Substring(0, 1).ToLowerInvariant()
    $unixHome = "/$drive" + $r.Home.Substring(2).Replace('\', '/')
    $fish = [ordered]@{
        guid = $FishGuid; name = 'fish'; colorScheme = 'Nord (app-configs)'; startingDirectory = '%USERPROFILE%'
        commandline = "`"$($r.Msys)\usr\bin\env.exe`" TERM=xterm-256color `"HOME=$unixHome`" /usr/bin/fish"
        icon = "$($r.Msys)\msys2.ico"
    }
    $ps7 = [ordered]@{ updates = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'; colorScheme = 'Nord (app-configs)' }
    if ($WithFont) { $ps7.font = [ordered]@{ face = $FontFace }; $fish.font = [ordered]@{ face = $FontFace } }
    $scheme = [ordered]@{
        name = 'Nord (app-configs)'; background = '#2E3440'; foreground = '#D8DEE9'
        cursorColor = '#D8DEE9'; selectionBackground = '#4C566A'
        black = '#3B4252'; red = '#BF616A'; green = '#A3BE8C'; yellow = '#EBCB8B'
        blue = '#81A1C1'; purple = '#B48EAD'; cyan = '#88C0D0'; white = '#E5E9F0'
        brightBlack = '#7B88A1'; brightRed = '#BF616A'; brightGreen = '#A3BE8C'; brightYellow = '#EBCB8B'
        brightBlue = '#81A1C1'; brightPurple = '#B48EAD'; brightCyan = '#8FBCBB'; brightWhite = '#ECEFF4'
    }
    return ([ordered]@{ profiles = @($fish, $ps7); schemes = @($scheme) } | ConvertTo-Json -Depth 5)
}

function Get-Block {
    param([string]$SettingsPath)
    $q = $SettingsPath.Replace("'", "''")
    return "$BlockStart`r`nif (Test-Path -LiteralPath '$q') { . '$q' }`r`n$BlockEnd`r`n"
}

# The profile text without the marked block. Throws when the markers do not pair up.
function Remove-Block {
    param([string]$Text)
    $s = ([regex]::Matches($Text, [regex]::Escape($BlockStart))).Count
    $e = ([regex]::Matches($Text, [regex]::Escape($BlockEnd))).Count
    if ($s -eq 0 -and $e -eq 0) { return $Text }
    $rx = New-Object regex ('(?s)' + [regex]::Escape($BlockStart) + '.*?' + [regex]::Escape($BlockEnd) + '(\r?\n)?')
    if ($s -ne 1 -or $e -ne 1 -or -not $rx.IsMatch($Text)) {
        throw "the app-configs markers in your PowerShell profile are damaged; remove that block by hand, then run again"
    }
    return $rx.Replace($Text, '', 1)
}

# The default profile named in the Windows Terminal settings, or '' when it cannot be told.
$DefaultRx = '(?m)^(?<a>\s*"defaultProfile"\s*:\s*")(?<id>[^"]*)(?<b>")'
function Get-DefaultProfile {
    param([string]$Text)
    $m = [regex]::Matches($Text, $DefaultRx)
    if ($m.Count -ne 1) { return '' }
    return $m[0].Groups['id'].Value
}
function Set-DefaultProfile {
    param([string]$Text, [string]$Id)
    return (New-Object regex $DefaultRx).Replace($Text, ('${a}' + $Id + '${b}'), 1)
}

function Read-Text { param([string]$Path) if (Test-Path -LiteralPath $Path) { return [IO.File]::ReadAllText($Path) } return '' }

# UTF-8 without a mark, which PowerShell 7 reads as UTF-8; an existing mark is kept.
function Write-Text {
    param([string]$Path, [string]$Text)
    $bom = $false
    if (Test-Path -LiteralPath $Path) {
        $b = [IO.File]::ReadAllBytes($Path)
        $bom = $b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF
    }
    [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path))
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($bom)))
}

function Invoke-Terminal {
    param([switch]$Apply, [switch]$Undo)
    if ($Apply -and $Undo) { Say 'usage: give -Apply or -Undo, not both'; return 2 }
    $p = Get-Paths
    $current = Read-Text $p.UserProfile
    $rest = Remove-Block $current

    if ($Undo) {
        if ($current -ne $rest) {
            if ($rest.Trim() -eq '') { Remove-Item -LiteralPath $p.UserProfile -Force } else { Write-Text $p.UserProfile $rest }
        }
        $wt = Read-Text $p.WtSettings
        $previous = (Read-Text $p.Previous).Trim()
        if ((Get-DefaultProfile $wt) -eq $FishGuid) {
            if ($previous) { Write-Text $p.WtSettings (Set-DefaultProfile $wt $previous) }
            else { throw 'fish is the default profile, but the earlier one is not recorded: choose another default in Windows Terminal, then run -Undo again' }
        }
        foreach ($f in $p.Settings, $p.Starship, $p.Fragment, $p.Fish, $p.Previous) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
        foreach ($d in $p.Own, (Split-Path -Parent $p.Fragment)) {
            if ((Test-Path -LiteralPath $d) -and -not (Get-ChildItem -LiteralPath $d -Force)) { Remove-Item -LiteralPath $d -Force }
        }
        Say 'undo: removed. MSYS2, fish, PowerShell 7, Starship and the font stay installed. Open a new window.'
        return 0
    }

    $hasFish = Test-Path -LiteralPath $p.FishExe
    if (-not $hasFish -and (Test-Path -LiteralPath $p.MsysBash)) {
        if ($Apply) { Install-Fish; $hasFish = Test-Path -LiteralPath $p.FishExe } else { Say 'would install: fish, inside MSYS2' }
    }
    $font = Test-Font $FontFace
    $body = $rest
    if ($body -ne '' -and -not $body.EndsWith("`n")) { $body += "`r`n" }
    $want = [ordered]@{
        $p.Settings    = New-ProfileText
        $p.Starship    = ConvertTo-WindowsStarship ([IO.File]::ReadAllText($StarshipSource))
        $p.Fish        = New-FishText $p.Starship
        $p.Fragment    = New-FragmentText $font
        $p.UserProfile = $body + (Get-Block $p.Settings)
    }
    $changes = 0
    foreach ($path in $want.Keys) {
        if ((Read-Text $path) -ceq $want[$path]) { Say "ok: $path"; continue }
        $changes++
        if ($Apply) { Write-Text $path $want[$path]; Say "wrote: $path" } else { Say "would write: $path" }
    }
    # fish becomes the default only when it is there: otherwise no window would open.
    $wt = Read-Text $p.WtSettings
    $default = Get-DefaultProfile $wt
    if (-not $hasFish) { Say 'missing: MSYS2 with fish, so the default shell stays as it is. Run: winget import -i ops\windows\winget\home.json, then -Apply again' }
    elseif ($default -eq '') { Say 'note: the Windows Terminal default was not found; choose fish in Settings > Startup > Default profile' }
    elseif ($default -eq $FishGuid) { Say 'ok: fish is the default profile' }
    else {
        $changes++
        if ($Apply) { Write-Text $p.Previous $default; Write-Text $p.WtSettings (Set-DefaultProfile $wt $FishGuid); Say 'set: fish is the default profile' }
        else { Say 'would set: fish as the default profile' }
    }
    foreach ($name in 'pwsh', 'starship') {
        if (-not (Test-Program $name)) { Say "missing: $name. Run: winget import -i ops\windows\winget\home.json" }
    }
    if (-not $font) { Say "missing: $FontFace, so some prompt icons show as boxes. Install it, then run -Apply again" }
    if ($rest -match '(?m)^\s*(Invoke-Expression|iex).*starship') { Say 'note: your own profile also starts Starship; remove that line, or it loads twice' }
    if (-not $Apply) { Say "report only: nothing changed ($changes to write). Add -Apply to write." }
    elseif ($changes) { Say 'done. Close every Windows Terminal window and open it again.' }
    else { Say 'done: nothing to change.' }
    return 0
}

if ($MyInvocation.InvocationName -ne '.') {
    try { exit (Invoke-Terminal @PSBoundParameters) }
    catch { Say "failed: $($_.Exception.Message)"; exit 1 }
}
