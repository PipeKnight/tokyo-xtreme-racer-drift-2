[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Disc,
    [switch]$ChaseCamera,
    [switch]$TimeAttack,
    [switch]$FenceCamera,
    [switch]$WithSetup,
    [switch]$MeasurePacing,
    [switch]$RecordGameAudio,
    [ValidateSet('Auto','On','Off')][string]$VSync = 'Auto',
    [ValidatePattern('^[0-9]{3,4}x[0-9]{3,4}$')][string]$WindowSize = '1280x720',
    [switch]$VirtualWheel,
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
if ($TimeAttack -and $FenceCamera) { throw 'Choose one steering route per run.' }
if ($FenceCamera) {
    $options.Press = @($options.Press | Where-Object { [int]($_.Split(':')[0]) -le 8050 })
    $options.Press += '8255:triangle:10','8600:cross:800'
    $values = ('92 99 99 99 99 99 99 99 99 99 101 100 154 156 157 154 154 154 154 154 154 154 154 154 157 157 156 159 157 157 161 159 159 162 167 163 163 156 129 126 154 154 154 154 154 154 128 129 126 128 128 100 97 96 99 99 99 99 93 96 96 94 91 90 95 96 157 157 155 174 180 181 191 184 199 200 180 154 164 160' -split ' ')
    $options.Axis = @(for ($i = 0; $i -lt $values.Count; ++$i) {
        '{0}:lx:{1}:10' -f (8600 + 10 * $i), $values[$i]
    })
    $frames = @($frames | Where-Object { $_ -le 8630 }) + (9286..9296)
    $options.CaptureFrame = $frames
    $options.FrameLimit = $frames[-1] + 30
}
elseif ($TimeAttack) {
    # Time Attack always uses the chase camera.
    $samples = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'hakone-steering.txt') -Raw).Trim() -split '\s+'
    if ($samples.Count -ne 1510) { throw 'The steering fixture is incomplete.' }
    # Ten guest frames per left-stick sample. Collapse holds to fit Windows command line limits.
    $options.Axis = @(for ($i = 0; $i -lt $samples.Count; $i = $end) {
        $end = $i + 1
        while ($end -lt $samples.Count -and $samples[$end] -eq $samples[$i]) { ++$end }
        if ($samples[$i] -ne '128') { '{0}:lx:{1}:{2}' -f (8600 + 10 * $i), $samples[$i], (10 * ($end - $i)) }
    })
    $options.Press = @($options.Press | Where-Object { [int]($_.Split(':')[0]) -le 8050 })
    $options.Press += ('8255:triangle:10 8600:cross:15100 24100:cross:12 24500:right:10 24630:right:10 24900:cross:12 25820:cross:12 26400:up:12 26530:cross:12 28200:cross:12 30150:right:10 30270:right:10 30500:cross:12 31150:up:12 31260:cross:12 32750:triangle:10 33250:triangle:10 33800:triangle:10 34400:triangle:10 34900:cross:12 35400:up:12 35530:cross:12 36750:cross:12 37500:up:12 37630:cross:12 39300:cross:12' -split ' ')
    $frames += 15000,18000,21000,22700,23600,24750,25700,26200,27700,30000,30900,32000,34300,36000,37400,39000,40600
    $options.CaptureFrame = $frames
    $options.FrameLimit = $frames[-1] + 30
}
elseif ($ChaseCamera) {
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
if ($RecordGameAudio -and !$MeasurePacing) { throw 'Use -RecordGameAudio with -MeasurePacing.' }
if ($MeasurePacing -and $VirtualWheel) { throw 'The virtual wheel test uses uncapped frame capture. Run pacing separately.' }
if ($MeasurePacing) {
    $options.Headless = $false
    $options.Remove('CaptureFrame')
    $options.MeasurePacing = $true
    $options.RecordGameAudio = $RecordGameAudio
    $options.WindowSize = $WindowSize
    $options.VSync = $VSync
}
if ($VirtualWheel) {
    if ($TimeAttack -or $FenceCamera -or $ChaseCamera) { throw 'Run the virtual wheel route separately.' }
    & (Join-Path $PSScriptRoot 'Test-VirtualWheel.ps1') -Options $options -Drive 8600 -Brake 8940 -End 9360
    return
}
& (Join-Path $PSScriptRoot 'Run-Windows.ps1') @options
$logs = @(Get-ChildItem -LiteralPath "$session/logs" -Filter '*.stderr.log' -File)
if ($logs.Count -ne 1 -or !(Select-String -LiteralPath $logs[0].FullName -SimpleMatch "stopped after $($options.FrameLimit) frames" -Quiet)) {
    throw 'The guest did not reach the requested frame limit.'
}
$waits = @(Select-String -LiteralPath $logs[0].FullName -Pattern '\[ee-live .*game waits')
$mode = if ($WithSetup) { 'setup requested' } else { 'cold profile' }
Write-Host "Blocking EE compilations during play ($mode): $($waits.Count)"
if ($MeasurePacing) {
    $timings = @((Get-ChildItem -LiteralPath "$session/logs" -Filter '*.frames.csv' -File))
    $sound = @(Select-String -LiteralPath $logs[0].FullName -Pattern '^\[audio\] the device got ')
    if ($timings.Count -ne 1 -or $timings[0].Length -lt 100 -or !$sound.Count -or
        (Select-String -LiteralPath $logs[0].FullName -Pattern 'PS2_NO_LIMIT is set|PS2_NO_LIMIT=1')) {
        throw 'Missing frame timing or audio summary, or speed limiter disabled.'
    }
    if ($RecordGameAudio) {
        $wav = @(Get-ChildItem -LiteralPath "$session/logs" -Filter '*.heard.wav' -File)
        if ($wav.Count -ne 1 -or $wav[0].Length -le 44) { throw 'Game audio was not captured.' }
        Write-Host "Local game audio: $($wav[0].FullName)"
    }
    Write-Host $sound[-1].Line
    Write-Output "Frame times: $($timings[0].FullName)"
    Write-Output 'Timing run only. Repeat without -MeasurePacing for images and save verification.'
    return
}
foreach ($n in $frames) {
    $file = Join-Path "$session/frames" ('frame_{0:D5}.ppm' -f $n)
    if (!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-Item -LiteralPath $file).Length -lt 16) {
        throw "Missing or incomplete capture at frame $n"
    }
}
if ($RenderScale -le 2) {
    $location = if ($SetupDirectory) { $SetupDirectory } else { Join-Path $root 'local/setup' }
    $tools = if ($ToolsDirectory) { $ToolsDirectory } else { Join-Path $location 'portable' }
    $python = Join-Path $tools 'python/python.exe'
    if ($PSVersionTable.PSVersion.Major -le 5) { $python = [Management.Automation.WildcardPattern]::Escape($python) }
    $checks = @("$session/frames")
    if ($FenceCamera) { $checks += '--fence-camera' }
    if ($TimeAttack) { $checks += '--opening' }
    & $python -B -I (Join-Path $PSScriptRoot 'Check-Hakone.py') @checks
    if ($LASTEXITCODE) { throw "Review visibility in $session/frames." }
}
if ($FenceCamera) {
    Write-Output "Review the right turn and guardrails at frames 9286 to 9296 in $session/frames."
    return
}
if ($TimeAttack) {
    $cards = @(Get-ChildItem -LiteralPath $session -Filter 'txrd2-*.ps2' -File)
    if ($cards.Count -ne 1 -or !(Select-String -LiteralPath $logs[0].FullName -SimpleMatch 'card file written' -Quiet)) {
        throw 'No saved test card. Review the system and replay prompts.'
    }
    # Keep two independent copies so that neither reboot can change the other test.
    $options.Remove('Axis')
    $options.Direct = $true
    foreach ($mode in 'ranking','replay') {
        $reload = [IO.Directory]::CreateDirectory((Join-Path $session $mode)).FullName
        $copy = Join-Path $reload $cards[0].Name
        Copy-Item -LiteralPath $cards[0].FullName -Destination $copy
        $options.DataDirectory = $reload
        if ($mode -eq 'ranking') {
            $options.Press = ('500:start:15 960:start:15 1660:start:12 2220:right:10 2500:cross:12 2840:cross:12 3630:up:12 3780:cross:12' -split ' ')
            $options.CaptureFrame = @(2140,3160,3730,4510)
        } else {
            $options.Press = ('500:start:15 960:start:15 1660:start:12 2220:left:10 2350:left:10 2550:cross:12 3200:right:10 3430:cross:12 4230:cross:12 4710:up:12 4840:cross:12 5640:cross:12' -split ' ')
            $options.CaptureFrame = @(3310,4130,5560,7130,8500,9510)
        }
        $options.FrameLimit = $options.CaptureFrame[-1] + 30
        & (Join-Path $PSScriptRoot 'Run-Windows.ps1') @options
        $files = @(Get-ChildItem -LiteralPath "$reload/logs" -Filter '*.stderr.log' -File)
        if ($files.Count -ne 1 -or
            !(Select-String -LiteralPath $files[0].FullName -SimpleMatch "stopped after $($options.FrameLimit) frames" -Quiet) -or
            !(Select-String -LiteralPath $files[0].FullName -Pattern '[1-9][0-9]* page reads, 0 page writes' -Quiet) -or
            (Get-FileHash -LiteralPath $copy).Hash -ne (Get-FileHash -LiteralPath $cards[0].FullName).Hash) {
            throw "Expected a clean restart with read-only card activity in $mode."
        }
        foreach ($n in $options.CaptureFrame) {
            $frame = Join-Path "$reload/frames" ('frame_{0:D5}.ppm' -f $n)
            if (!(Test-Path -LiteralPath $frame -PathType Leaf) -or (Get-Item -LiteralPath $frame).Length -lt 16) {
                throw "Missing $mode capture at frame $n"
            }
        }
    }
    if ($RenderScale -le 2 -and $DiscLanguage -eq 'English') {
        & $python -B -I (Join-Path $PSScriptRoot 'Check-Hakone.py') "$session/frames" --saved-times
        if ($LASTEXITCODE) { throw "Review saved times under $session." }
    }
    Write-Output "Check sector times, restored ranking and replay playback under $session."
    return
}
Write-Output "Capture complete. Review Record Challenge, Garaiya, Hakone downhill, foliage at frames 8320 to 8630, rail contact at 9270 and 9600, and braking in $session/frames."
