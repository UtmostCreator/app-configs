# Tests for ops\windows\terminal.ps1. Plain PowerShell 5.1, no Pester.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\windows\terminal.tests.ps1
# The folders point at a temporary directory, so nothing here changes the real profile.
$ErrorActionPreference = 'Stop'

$TestsDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ScriptPath = (Resolve-Path (Join-Path $TestsDir '..\..\ops\windows\terminal.ps1')).Path
. $ScriptPath

$script:HostOut = New-Object 'System.Collections.Generic.List[string]'
function Write-Host { [void]$script:HostOut.Add(($args -join ' ')) }
$script:Root = ''
$script:HasFont = $true
$script:Programs = @('pwsh', 'starship')
function Get-Roots { return @{ Documents = (Join-Path $script:Root "Doc's"); Local = (Join-Path $script:Root 'Local'); Home = $script:HomeDir; Msys = (Join-Path $script:Root 'msys64') } }
$script:HomeDir = ''
$script:MsysCalls = New-Object 'System.Collections.Generic.List[string]'
$script:MsysExit = 0
function Invoke-Msys { param([string]$Command) $script:MsysCalls.Add($Command); if ($script:MsysExit -eq 0 -and $Command -match 'needed fish') { Add-File (Get-Paths).FishExe 'x' }; return $script:MsysExit }
function Add-File { param([string]$Path, [string]$Text) [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path)); [IO.File]::WriteAllText($Path, $Text) }
function Test-Font { param([string]$Face) return $script:HasFont }
function Test-Program { param([string]$Name) return ($script:Programs -contains $Name) }

$script:Pass = 0
$script:Fail = 0
function Test-Case {
    param([string]$Name, [scriptblock]$Body)
    $script:HostOut.Clear()
    $script:HasFont = $true
    $script:Programs = @('pwsh', 'starship')
    $script:Root = Join-Path ([IO.Path]::GetTempPath()) ('terminal-tests-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $script:Root)
    $script:HomeDir = Join-Path $script:Root 'home dir'
    $script:MsysCalls.Clear(); $script:MsysExit = 0
    try { & $Body; $script:Pass++; [Console]::WriteLine("PASS $Name") }
    catch { $script:Fail++; [Console]::WriteLine("FAIL $Name :: $($_.Exception.Message)") }
    finally { Remove-Item -LiteralPath $script:Root -Recurse -Force }
}
function Assert-True { param($Cond, [string]$Msg) if (-not $Cond) { throw $Msg } }
function Assert-Eq { param($Actual, $Expected, [string]$Msg) if ($Actual -cne $Expected) { throw "$Msg (expected '$Expected', got '$Actual')" } }
function Assert-Throws { param([scriptblock]$Body, [string]$Msg) $t = $false; try { [void](& $Body) } catch { $t = $true }; if (-not $t) { throw $Msg } }
function Get-Tree { return (@(Get-ChildItem -LiteralPath $script:Root -Recurse -File | Sort-Object FullName | ForEach-Object { "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)" }) -join "`n") }
function Set-UserProfile { param([string]$Text) $f = (Get-Paths).UserProfile; [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $f)); [IO.File]::WriteAllText($f, $Text) }

Test-Case 'the report writes nothing and says so' {
    Assert-Eq (Invoke-Terminal) 0 'exit'
    Assert-Eq (Get-Tree) '' 'files written'
    Assert-True (($script:HostOut -join "`n") -match 'nothing changed \(5 to write\)') 'report line'
}

Test-Case '-Apply writes five files, and a second -Apply changes nothing' {
    Assert-Eq (Invoke-Terminal -Apply) 0 'exit'
    $first = Get-Tree
    Assert-Eq @($first -split "`n").Count 5 'file count'
    $script:HostOut.Clear()
    Assert-Eq (Invoke-Terminal -Apply) 0 'second exit'
    Assert-Eq (Get-Tree) $first 'second run changed a file'
    Assert-True (($script:HostOut -join "`n") -match 'nothing to change') 'second run message'
    Assert-True (-not (($script:HostOut -join "`n") -match 'wrote:')) 'second run wrote'
}

Test-Case '-Undo gives back the exact own profile and leaves no files behind' {
    $own = "# mine`r`nSet-Alias ll Get-ChildItem`r`n"
    Set-UserProfile $own
    [void](Invoke-Terminal -Apply)
    $f = (Get-Paths).UserProfile
    $applied = [IO.File]::ReadAllText($f)
    Assert-True $applied.StartsWith($own) 'own lines changed'
    Assert-Eq ([regex]::Matches($applied, 'app-configs terminal >>>')).Count 1 'one block'
    Assert-Eq (Invoke-Terminal -Undo) 0 'exit'
    Assert-Eq ([IO.File]::ReadAllText($f)) $own 'own profile'
    Assert-Eq @(Get-ChildItem -LiteralPath $script:Root -Recurse -File).Count 1 'files left'
}

Test-Case '-Undo removes a profile that held only the block, and is safe to repeat' {
    [void](Invoke-Terminal -Apply)
    [void](Invoke-Terminal -Undo)
    Assert-Eq (Get-Tree) '' 'files left'
    Assert-Eq (Invoke-Terminal -Undo) 0 'second undo'
}

Test-Case '-Undo keeps other files in the shared app-configs folder' {
    [void](Invoke-Terminal -Apply)
    $other = Join-Path (Get-Roots).Local 'app-configs\keep.txt'
    [IO.File]::WriteAllText($other, 'x')
    [void](Invoke-Terminal -Undo)
    Assert-True (Test-Path -LiteralPath $other) 'another file was removed'
}

Test-Case 'damaged markers stop the run before anything is written' {
    Set-UserProfile "$BlockStart`r`n. 'x'`r`n"
    $before = Get-Tree
    Assert-Throws { Invoke-Terminal -Apply } 'apply accepted a start without an end'
    Assert-Throws { Invoke-Terminal -Undo } 'undo accepted a start without an end'
    Set-UserProfile "$BlockEnd`r`n$BlockStart`r`n"
    Assert-Throws { Invoke-Terminal -Apply } 'apply accepted swapped markers'
    Set-UserProfile "$BlockStart`r`n. 'x'`r`n"
    Assert-Eq (Get-Tree) $before 'something was written'
}

Test-Case 'an own profile without a final line break, and with non-ASCII text, survives' {
    $own = '$x = "caf' + [char]0xE9 + '"'
    Set-UserProfile $own
    [void](Invoke-Terminal -Apply)
    Assert-True ([IO.File]::ReadAllText((Get-Paths).UserProfile).StartsWith("$own`r`n$BlockStart")) 'joined lines'
    [void](Invoke-Terminal -Undo)
    Assert-Eq ([IO.File]::ReadAllText((Get-Paths).UserProfile).TrimEnd()) $own 'own text'
}

Test-Case 'the fragment is valid JSON, adds fish, targets PowerShell 7 and names the font only when installed' {
    $j = New-FragmentText $true | ConvertFrom-Json
    Assert-Eq $j.profiles[1].updates '{574e775e-4f2a-5b96-ac1e-a2962a402336}' 'profile'
    Assert-Eq $j.profiles[1].colorScheme $j.schemes[0].name 'scheme name'
    Assert-Eq $j.profiles[1].font.face 'JetBrainsMono Nerd Font' 'font'
    foreach ($c in 'background', 'foreground', 'black', 'red', 'green', 'yellow', 'blue', 'purple', 'cyan', 'white',
        'brightBlack', 'brightRed', 'brightGreen', 'brightYellow', 'brightBlue', 'brightPurple', 'brightCyan', 'brightWhite') {
        Assert-True ($j.schemes[0].$c -match '^#[0-9A-F]{6}$') "colour $c"
    }
    $n = New-FragmentText $false | ConvertFrom-Json
    foreach ($x in 0, 1) { Assert-True (-not $n.profiles[$x].PSObject.Properties['font']) 'font named although it is missing' }
}

Test-Case 'the real shared Starship config converts: no Python part, the rest kept' {
    $src = [IO.File]::ReadAllText($StarshipSource)
    $out = ConvertTo-WindowsStarship $src
    Assert-True ($out -notmatch 'custom|python3') 'Python part left'
    foreach ($t in '[directory]', '[git_branch]', '[git_status]', '[palettes.nord]', '$character"""') { Assert-True $out.Contains($t) "$t lost" }
    Assert-Throws { ConvertTo-WindowsStarship "format = 'x'`n" } 'a changed shape was accepted'
    Assert-Throws { ConvertTo-WindowsStarship ($src + "`n[custom.other]`ncommand = 'sh'`n") } 'another custom module was accepted'
}

Test-Case 'the profile text parses and starts nothing in Windows PowerShell 5.1' {
    $errors = $null
    [void][Management.Automation.Language.Parser]::ParseInput((New-ProfileText), [ref]$null, [ref]$errors)
    Assert-Eq $errors.Count 0 'parse errors'
    $f = Join-Path $script:Root 'p.ps1'
    [IO.File]::WriteAllText($f, (New-ProfileText) + "`r`nthrow 'ran past the version check'")
    . $f
}

Test-Case 'missing programs and font are named; an own Starship line is noted' {
    $script:Programs = @(); $script:HasFont = $false
    Set-UserProfile "Invoke-Expression (&starship init powershell)`r`n"
    [void](Invoke-Terminal)
    $text = $script:HostOut -join "`n"
    foreach ($w in 'missing: pwsh', 'missing: starship', 'missing: JetBrainsMono Nerd Font', 'remove that line, or it loads twice') { Assert-True $text.Contains($w) "no '$w'" }
}

$WtSample = "{`r`n    // a comment stays`r`n    `"defaultProfile`": `"{61c54bbd-c2c6-5271-96e7-009a87ff44bf}`",`r`n    `"profiles`": { `"list`": [] }`r`n}`r`n"

Test-Case 'fish becomes the default, nothing else in the settings changes, and -Undo restores it' {
    $p = Get-Paths
    Add-File $p.FishExe 'x'; Add-File $p.WtSettings $WtSample
    [void](Invoke-Terminal -Apply)
    Assert-Eq ([IO.File]::ReadAllText($p.WtSettings)) $WtSample.Replace('{61c54bbd-c2c6-5271-96e7-009a87ff44bf}', $FishGuid) 'settings'
    [void](Invoke-Terminal -Apply)
    Assert-Eq ([IO.File]::ReadAllText($p.Previous)) '{61c54bbd-c2c6-5271-96e7-009a87ff44bf}' 'a second run lost the earlier default'
    [void](Invoke-Terminal -Undo)
    Assert-Eq ([IO.File]::ReadAllText($p.WtSettings)) $WtSample 'settings after undo'
    Assert-True (-not (Test-Path -LiteralPath $p.Fish)) 'fish settings left'
}

Test-Case '-Undo keeps a default the owner chose later, and stops when the earlier one is unknown' {
    $p = Get-Paths
    Add-File $p.FishExe 'x'; Add-File $p.WtSettings $WtSample
    [void](Invoke-Terminal -Apply)
    $later = $WtSample.Replace('{61c54bbd-c2c6-5271-96e7-009a87ff44bf}', '{later}')
    [IO.File]::WriteAllText($p.WtSettings, $later)
    [void](Invoke-Terminal -Undo)
    Assert-Eq ([IO.File]::ReadAllText($p.WtSettings)) $later 'a later choice was overwritten'
    [IO.File]::WriteAllText($p.WtSettings, $WtSample.Replace('{61c54bbd-c2c6-5271-96e7-009a87ff44bf}', $FishGuid))
    Assert-Throws { Invoke-Terminal -Undo } 'undo left fish as a default that no longer exists'
}

Test-Case 'without MSYS2 the default stays, and nothing is installed' {
    $p = Get-Paths
    Add-File $p.WtSettings $WtSample
    [void](Invoke-Terminal -Apply)
    Assert-Eq ([IO.File]::ReadAllText($p.WtSettings)) $WtSample 'settings changed'
    Assert-Eq $script:MsysCalls.Count 0 'pacman ran'
    Assert-True (($script:HostOut -join "`n") -match 'missing: MSYS2 with fish') 'not reported'
}

Test-Case 'MSYS2 without fish: the report installs nothing, -Apply installs only fish, a failure stops' {
    $p = Get-Paths
    Add-File $p.MsysBash 'x'; Add-File $p.WtSettings $WtSample
    [void](Invoke-Terminal)
    Assert-Eq $script:MsysCalls.Count 0 'the report ran pacman'
    $script:MsysExit = 1
    Assert-Throws { Invoke-Terminal -Apply } 'a failed install was accepted'
    Assert-Eq ([IO.File]::ReadAllText($p.WtSettings)) $WtSample 'settings changed after a failure'
    $script:MsysExit = 0
    [void](Invoke-Terminal -Apply)
    Assert-Eq $script:MsysCalls[$script:MsysCalls.Count - 1] 'pacman --noconfirm -Syuu && pacman --noconfirm -S --needed fish' 'packages'
    Assert-Eq (Get-DefaultProfile ([IO.File]::ReadAllText($p.WtSettings))) $FishGuid 'default'
}

Test-Case 'the fish profile starts without a login shell or MSYSTEM, and quotes a home with spaces' {
    $script:HomeDir = 'C:\Users\A B'
    $j = New-FragmentText $true | ConvertFrom-Json
    Assert-Eq $j.profiles[0].guid $FishGuid 'guid'
    Assert-True $j.profiles[0].commandline.EndsWith('\usr\bin\env.exe" TERM=xterm-256color "HOME=/c/Users/A B" /usr/bin/fish') $j.profiles[0].commandline
    Assert-True ((New-FishText 'C:\a b\s.toml') -cmatch "(?m)^    set -gx STARSHIP_CONFIG 'C:/a b/s.toml'$") 'Starship path'
    Assert-True ((New-FishText 'C:\x') -notmatch "`r|@TOML@") 'line ends or placeholder'
}

Test-Case 'usage: -Apply with -Undo is refused with 2' {
    Assert-Eq (Invoke-Terminal -Apply -Undo) 2 'exit'
    Assert-Eq (Get-Tree) '' 'files written'
}

Test-Case 'the script is ASCII and never installs or elevates' {
    $src = [IO.File]::ReadAllText($ScriptPath)
    Assert-True ($src -notmatch '[^\x00-\x7F]') 'non-ASCII'
    Assert-True ($src -notmatch '(?m)^\s*(&\s*)?winget|RunAs|HKLM:|HKCU:|Set-ExecutionPolicy') 'installs, elevates or writes the registry'
}

[Console]::WriteLine("$($script:Pass) passed, $($script:Fail) failed")
if ($script:Fail) { exit 1 }
exit 0
