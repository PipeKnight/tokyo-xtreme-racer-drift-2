[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Disc,
    [switch]$ChaseCamera,
    [switch]$WithSetup,
    [string]$SetupDirectory,
    [string]$ToolsDirectory,
    [ValidateRange(1,4)][int]$RenderScale = 1,
    [ValidateSet('classic','racing-triggers','wheel')][string]$ControllerLayout = 'classic',
    [ValidateSet('English','Russian')][string]$DiscLanguage = 'English'
)

$ErrorActionPreference = 'Stop'
# Fixed guest button events do not exercise host controller hardware.
$root = Split-Path -Parent $PSScriptRoot
$session = Join-Path $root ('local/qa/' + [guid]::NewGuid().ToString('N'))
$frames = @(2430,5620,6950,8320,8350,8380,8400,8480,8550,8630,9270,9450,9600,10500,12060)
$options = @{
    Disc = $Disc
    DataDirectory = $session
    Mode = 'Play'
    Headless = $true
    Direct = !$WithSetup
    TestClock = 1700000000
    FrameLimit = ($frames[-1] + 30)
    CaptureFrame = $frames
    RenderScale = $RenderScale
    ControllerLayout = $ControllerLayout
    Press = ('500:start:15 960:start:15 1660:start:12 2220:right:10 2500:cross:12 2840:cross:12 3230:cross:10 3620:right:10 3790:right:10 4100:cross:10 4550:cross:10 4940:cross:12 5300:cross:12 5760:cross:10 6200:cross:12 6590:left:10 6780:left:10 7030:cross:12 7550:cross:12 8050:cross:12 8600:cross:3000 11650:square:300' -split ' ')
}
if ($ChaseCamera) {
    $options.Press = @($options.Press | ForEach-Object {
        if ($_ -eq '8600:cross:3000') { '8255:triangle:10' }
        $_
    })
}
if ($SetupDirectory) { $options.SetupDirectory = $SetupDirectory }
if ($ToolsDirectory) { $options.ToolsDirectory = $ToolsDirectory }
$options.DiscLanguage = $DiscLanguage
if ($WithSetup) {
    # Never label a live-compilation fallback as a warmed test.
    $options.WarningAction = 'Stop'
}
Write-Host "Fresh test profile: $session"
& (Join-Path $PSScriptRoot 'Run-Windows.ps1') @options
$logs = @(Get-ChildItem -LiteralPath "$session/logs" -Filter '*.stderr.log' -File)
if ($logs.Count -ne 1 -or !(Select-String -LiteralPath $logs[0].FullName -SimpleMatch "stopped after $($options.FrameLimit) frames" -Quiet)) {
    throw 'The guest did not reach the requested frame limit.'
}
$waits = @(Select-String -LiteralPath $logs[0].FullName -Pattern '\[ee-live .*game waits')
$mode = if ($WithSetup) { 'setup requested' } else { 'cold profile' }
Write-Host "Blocking EE compilations during play ($mode): $($waits.Count)"
foreach ($n in $frames) {
    $file = Join-Path "$session/frames" ('frame_{0:D5}.ppm' -f $n)
    if (!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-Item -LiteralPath $file).Length -lt 16) {
        throw "Missing or incomplete capture at frame $n"
    }
}
if ($RenderScale -le 2) {
    $location = if ($SetupDirectory) { $SetupDirectory } else { Join-Path $root 'local/setup' }
    $tools = if ($ToolsDirectory) { $ToolsDirectory } else { Join-Path $location 'portable' }
    & (Join-Path $tools 'python/python.exe') -B -I (Join-Path $PSScriptRoot 'Check-Hakone.py') "$session/frames"
    if ($LASTEXITCODE) { throw "Review visibility in $session/frames." }
}
Write-Output "Capture complete. Review Record Challenge, Garaiya, Hakone downhill, foliage at frames 8320 to 8630, rail contact at 9270 and 9600, and braking in $session/frames."
