# The libraries of the Windows setup, loaded and unpacked on a real Windows, closed in the middle and started again. No disc and no game data.
# Exercise the verified ps2nr SDK. Seed an incomplete library to reproduce an interrupted earlier setup.
# Git for Windows supplies the shell; Windows supplies tar. This check runs without a game disc.
param(
    [Parameter(Mandatory = $true)][string]$Work            # a new folder
)
$ErrorActionPreference = 'Stop'
$checkout = Split-Path -Parent $PSScriptRoot
[void][IO.Directory]::CreateDirectory($Work)
$Work = (Resolve-Path -LiteralPath $Work).Path
$summary = $env:GITHUB_STEP_SUMMARY
$setup = [IO.Directory]::CreateDirectory((Join-Path $Work 'player data\cache\setup')).FullName
$toolchain = Join-Path $setup 'portable'
$table = New-Object 'System.Collections.Generic.List[string]'
$faults = New-Object 'System.Collections.Generic.List[string]'
function Write-Table {
    $text = @('| Version | Case | Result |', '| --- | --- | --- |') + $table.ToArray()
    [IO.File]::WriteAllLines((Join-Path $Work 'result.md'), [string[]]$text)
    if ($summary) { [IO.File]::AppendAllText($summary, ($text -join "`n") + "`n") }
}
trap { Write-Table; break }  # what was found until then is worth reading too
function Note([string]$Version, [string]$Case, [string]$Result) {
    $table.Add("| $Version | $Case | $Result |")
    Write-Host "RESULT  $Version | $Case | $Result"
}

# Ends a program with everything it started, at once: unpacking takes less time than starting taskkill.
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public sealed class SetupJob : IDisposable {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr security, string name);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateJobObject(IntPtr job, uint code);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
    IntPtr job;
    public SetupJob(IntPtr process) {
        job = CreateJobObject(IntPtr.Zero, null);
        if (job == IntPtr.Zero || !AssignProcessToJobObject(job, process)) throw new Win32Exception();
    }
    public void End() { if (!TerminateJobObject(job, 9)) throw new Win32Exception(); }
    public void Dispose() { CloseHandle(job); }
}
'@

# Runs a program and keeps what it writes. -StopWhen: ends the whole process tree as soon as the condition holds.
function Invoke-Watched([string]$Program, [string]$Arguments, [string]$Folder, [scriptblock]$StopWhen) {
    $log = Join-Path $Work ('log-' + [Guid]::NewGuid().ToString('N') + '.txt')
    $start = New-Object Diagnostics.ProcessStartInfo 'cmd.exe', "/d /s /c `"set /p go= & `"$Program`" $Arguments > `"$log`" 2>&1`""
    $start.UseShellExecute = $false
    $start.WorkingDirectory = $Folder
    $start.RedirectStandardInput = $true
    $process = [Diagnostics.Process]::Start($start)
    $job = New-Object SetupJob $process.Handle
    # cmd waits for this line, so everything it starts belongs to the job.
    $process.StandardInput.WriteLine('go')
    $process.StandardInput.Close()
    $stopped = $false
    while (!$process.HasExited) {
        if ($StopWhen -and (& $StopWhen)) {
            $job.End()
            $stopped = $true
            break
        }
        if (!$StopWhen) { [void]$process.WaitForExit(200) }
    }
    $process.WaitForExit()
    $job.Dispose()
    if ($stopped) { Start-Sleep -Milliseconds 500 }
    $stream = New-Object IO.FileStream $log, 'Open', 'Read', 'ReadWrite, Delete'
    $reader = New-Object IO.StreamReader $stream
    try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
    return [pscustomobject]@{ Code = $process.ExitCode; Stopped = $stopped; Text = $text }
}

$bash = Join-Path $Work 'shell\usr\bin\bash.exe'
function Start-Libraries([string]$Sources, [scriptblock]$StopWhen) { Invoke-Watched $bash 'scripts/setup.sh --native-only' $Sources $StopWhen }
function Remove-Libraries([string]$Sources) {
    $root = [IO.Directory]::CreateDirectory((Join-Path $Sources 'third_party')).FullName
    foreach ($folder in [IO.Directory]::GetDirectories($root)) {
        if ((Split-Path -Leaf $folder) -notmatch '^\.?(wgpu-native|sdl2|dxc)') { continue }
        for ($try = 1; [IO.Directory]::Exists($folder); $try++) {
            # A virus scanner can hold new files for a moment.
            try { [IO.Directory]::Delete($folder, $true) } catch { if ($try -ge 50) { throw }; Start-Sleep -Milliseconds 100 }
        }
    }
}
function Get-Libraries([string]$Sources) {
    $root = Join-Path $Sources 'third_party'
    @(foreach ($name in 'wgpu-native', 'sdl2', 'dxc') {
        $folder = Join-Path $root $name
        if ([IO.Directory]::Exists($folder)) {
            foreach ($file in [IO.Directory]::GetFiles($folder, '*', 'AllDirectories')) { "$($file.Substring($root.Length)) $((Get-FileHash -LiteralPath $file).Hash)" }
        }
    }) | Sort-Object
}
# How many files are missing, too many or different.
function Get-Differences([string]$Sources) {
    $left = New-Object 'System.Collections.Generic.HashSet[string]' (,[string[]]$whole)
    $left.SymmetricExceptWith([string[]]@(Get-Libraries $Sources))
    return $left.Count
}
# Links a small program of the pinned sources with the library, as the game is linked.
function Test-Link([string]$Sources) {
    $probe = Join-Path $Sources 'build\tools\ps2hwprobe.exe'
    if ([IO.File]::Exists($probe)) { [IO.File]::Delete($probe) }
    $cmake = Invoke-Watched $bash "-c `"cmake build/tools > /dev/null && ninja -j 3 -C build/tools ps2hwprobe`"" $Sources
    if ($cmake.Code -eq 0 -and [IO.File]::Exists($probe)) { return 'links' }
    $line = @($cmake.Text -split "`r?`n" | Where-Object { $_ -match '(?i)error' })[0]
    return "DOES NOT LINK: $line"
}
# What the next start makes of it.
function Test-NextStart([string]$Version, [string]$Case, [string]$Sources, [bool]$MustWork) {
    $next = Start-Libraries $Sources
    $difference = Get-Differences $Sources
    $link = Test-Link $Sources
    $good = $next.Code -eq 0 -and !$difference -and $link -eq 'links'
    Note $Version $Case ("next start: exit code $($next.Code), " + $(if ($difference) { "$difference differences in the libraries" } else { 'libraries complete' }) + ", $link")
    if ($MustWork -and !$good) { $faults.Add("$Version, $Case") }
}

$git = (Get-Command git.exe -ErrorAction Stop | Select-Object -First 1).Source
Push-Location (Join-Path $checkout 'scripts')
try {
    & python -B -c "import sys, ps2nr_sdk; ps2nr_sdk.prepare(sys.argv[1])" $setup
    if ($LASTEXITCODE) { throw 'SDK verification failed' }
} finally { Pop-Location }
$new = @([IO.Directory]::GetDirectories($setup, 'ps2-native-recomp-*'))
if ($new.Count -ne 1) { throw 'Expected one SDK folder' }
$new = $new[0]
$env:PS2_JOBS = '3'
$env:GIT_CEILING_DIRECTORIES = $setup
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
& {
    [void][IO.Directory]::CreateDirectory((Join-Path $toolchain 'downloads'))  # as its Main does before the first tool
    . (Join-Path $new 'scripts\portable.ps1') -Dir $toolchain
    foreach ($tool in $tools) {
        if ($tool.Name -in 'llvm-mingw', 'cmake', 'ninja') { Write-Host $tool.Title; Install-Tool $tool }
    }
}
# The players' shell has no unzip, so the scripts take Windows' tar.
$folder = Split-Path -Parent $git
while ($folder -and ![IO.File]::Exists((Join-Path $folder 'usr\bin\bash.exe'))) { $folder = Split-Path -Parent $folder }
if (!$folder) { throw 'Git for Windows is not where this test looks for it.' }
$usr = Join-Path $folder 'usr'
[void][IO.Directory]::CreateDirectory((Join-Path $Work 'shell'))
Copy-Item -LiteralPath $usr -Destination (Join-Path $Work 'shell\usr') -Recurse
Copy-Item -LiteralPath (Join-Path $folder 'etc') -Destination (Join-Path $Work 'shell\etc') -Recurse  # says where /tmp is
[void][IO.Directory]::CreateDirectory((Join-Path $Work 'shell\tmp'))
foreach ($name in 'unzip.exe', 'tar.exe', 'curl.exe') { Remove-Item -LiteralPath (Join-Path $Work "shell\usr\bin\$name") -Force -ErrorAction SilentlyContinue }
$python = Split-Path -Parent (Get-Command python.exe -ErrorAction Stop | Select-Object -First 1).Source
$env:Path = "$toolchain\llvm-mingw\bin;$toolchain\cmake\bin;$toolchain\ninja;$python;$(Split-Path -Parent $bash);$env:SystemRoot\System32"
$env:MSYSTEM = 'MINGW64'
foreach ($name in 'CC', 'CXX') { [Environment]::SetEnvironmentVariable($name, $null, 'Process') }
$programs = (Invoke-Watched $bash "-c `"command -v tar curl clang++ cmake ninja; command -v unzip || echo no unzip`"" $Work).Text.Trim() -split "`r?`n"
Note 'ps2nr' 'programs' ($programs -join ', ')
if (@($programs | Where-Object { $_ -match '/(tar|curl|clang\+\+|cmake|ninja)(\.exe)?$' }).Count -ne 5 -or $programs[-1] -ne 'no unzip') { throw 'The programs are not the ones a player has.' }
$clock = [Diagnostics.Stopwatch]::StartNew()
$clean = Start-Libraries $new
if ($clean.Code) { Write-Host $clean.Text; throw 'SDK library setup failed' }
$whole = @(Get-Libraries $new)
if (!$whole.Count -or (Test-Link $new) -ne 'links') { throw 'Incomplete reference installation' }
Note 'ps2nr' 'clean setup' "$([int]$clock.Elapsed.TotalSeconds) s, $($whole.Count) files"

$cases = @(
    @('closed while loading wgpu-native', 'wgpu-native\wgpu.zip', 1MB),
    @('closed while unpacking wgpu-native', 'wgpu-native\lib\libwgpu_native.a', 1MB),
    @('closed while loading SDL2', 'sdl2\sdl2.zip', 1MB),
    @('closed while unpacking SDL2', 'sdl2\SDL2-2.32.10\x86_64-w64-mingw32\lib\libSDL2.a', 100KB),
    @('closed while copying SDL2', 'sdl2\lib\libSDL2.a', 1),
    @('closed while loading DXC', 'dxc\dxc.zip', 1MB),
    @('closed while unpacking DXC', 'dxc\unpacked\bin\x64\dxcompiler.dll', 1MB),
    @('closed while copying DXC', 'dxc\dxcompiler.dll', 1)
)
function Stop-Inside([string]$Sources, [object[]]$Case, [bool]$Private) {
    # A fast computer unpacks in well under a second, so a try can come too late.
    for ($try = 1; $try -le 6; $try++) {
        Remove-Libraries $Sources
        $name, $rest = $Case[1] -split '\\', 2
        $root = Join-Path $Sources 'third_party'
        $size = $Case[2]
        $condition = {
            $folders = if ($Private) { [IO.Directory]::GetDirectories($root, ".$name-new-*") } else { ,(Join-Path $root $name) }
            foreach ($folder in $folders) {
                $info = New-Object IO.FileInfo (Join-Path $folder $rest)
                if ($info.Exists -and $info.Length -ge $size) { return $true }
            }
            return $false
        }.GetNewClosure()
        $run = Start-Libraries $Sources $condition
        if ($run.Stopped -and (Get-Differences $Sources)) { return $true }
    }
    return $false
}
Remove-Libraries $new
$half = [IO.Directory]::CreateDirectory((Join-Path $new 'third_party\wgpu-native')).FullName
[void][IO.Directory]::CreateDirectory((Join-Path $half 'lib'))
[IO.File]::WriteAllText((Join-Path $half 'lib\libwgpu_native.a'), 'incomplete')
[IO.File]::WriteAllText((Join-Path $half 'wgpu.zip'), 'partial download')
$env:PS2_PROGRESS = '1'
$env:PS2_KEEP_DOWNLOADS = '1'
Test-NextStart 'this version' 'in the folder with half a library' $new $true

# 3. The same interruptions with this version. Kept downloads would hide the loading, so they are off here.
$env:PS2_KEEP_DOWNLOADS = $null
foreach ($case in $cases) {
    if (Stop-Inside $new $case $true) { Test-NextStart 'this version' $case[0] $new $true }
    else { Note 'this version' $case[0] 'not caught in six tries'; $faults.Add($case[0]) }
}
$env:PS2_KEEP_DOWNLOADS = '1'
Remove-Libraries $new
[void](Start-Libraries $new)
Remove-Libraries $new
$again = Start-Libraries $new
$kept = [regex]::Matches($again.Text, 'already downloaded').Count
Note 'this version' 'libraries once more, downloads kept' "$kept of 3 taken from the kept downloads, $(Test-Link $new)"
if ($again.Code -or $kept -ne 3 -or (Get-Differences $new) -or (Test-Link $new) -ne 'links') { $faults.Add('downloads not kept') }

if (!$faults.Count) { Write-Table }
if ($faults.Count) { throw "FAILED: $($faults -join '; ')" }
Write-Host 'PASSED'
