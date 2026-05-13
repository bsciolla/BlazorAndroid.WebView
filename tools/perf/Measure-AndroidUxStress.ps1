param(
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Debug",

    [string]$DeviceSerial = "",

    [int]$WaitSeconds = 25,

    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$artifactRoot = Join-Path $repoRoot "artifacts\perf"
New-Item -ItemType Directory -Force $artifactRoot | Out-Null

$adb = "adb"
$adbArgs = @()
if ($DeviceSerial) {
    $adbArgs = @("-s", $DeviceSerial)
}

function Invoke-Adb {
    param([string[]]$Command)
    & $adb @adbArgs @Command
    if ($LASTEXITCODE -ne 0) {
        throw "adb failed: $($Command -join ' ')"
    }
}

function Get-ApkPath {
    param(
        [string]$ProjectPath,
        [string]$Configuration
    )

    $projectDirectory = Split-Path -Parent $ProjectPath
    $outputDirectory = Join-Path $projectDirectory "bin\$Configuration\net10.0-android"
    $apk = Get-ChildItem -Path $outputDirectory -Filter "*-Signed.apk" -Recurse -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1

    if (-not $apk) {
        throw "No signed APK found under $outputDirectory"
    }

    return $apk.FullName
}

function Get-LaunchComponent {
    param([string]$PackageName)

    $resolved = @(Invoke-Adb -Command @("shell", "cmd", "package", "resolve-activity", "--brief", $PackageName))
    $component = $resolved |
        Where-Object { $_ -like "$PackageName/*" } |
        Select-Object -Last 1

    if (-not $component) {
        throw "Could not resolve launch activity for $PackageName"
    }

    return $component.Trim()
}

function Get-TotalPssKb {
    param([string[]]$MemInfo)

    foreach ($line in $MemInfo) {
        if ($line -match "TOTAL\s+(?<kb>\d+)") {
            return [int]$Matches.kb
        }
    }

    return $null
}

function Convert-Cycles {
    param([string[]]$PerfLines)

    foreach ($line in $PerfLines) {
        if ($line -match "UX_PERF cycle.*iteration=(?<iteration>\d+).*cycleMs=(?<cycle>[0-9.]+).*inputMs=(?<input>[0-9.]+).*listMs=(?<list>[0-9.]+).*rows=(?<rows>\d+).*viewport=(?<viewport>\d+x\d+)") {
            [pscustomobject]@{
                iteration = [int]$Matches.iteration
                cycleMs = [double]$Matches.cycle
                inputMs = [double]$Matches.input
                listMs = [double]$Matches.list
                rows = [int]$Matches.rows
                viewport = $Matches.viewport
            }
        }
    }
}

function Convert-Viewports {
    param([string[]]$PerfLines)

    foreach ($line in $PerfLines) {
        if ($line -match "UX_PERF viewport.*label=(?<label>\S+).*inner=(?<inner>\d+x\d+).*visual=(?<visual>[0-9.]+x[0-9.]+).*bodyClient=(?<body>\d+x\d+).*rootRect=(?<root>[^ ]+).*panelRect=(?<panel>[^ ]+)") {
            [pscustomobject]@{
                label = $Matches.label
                inner = $Matches.inner
                visual = $Matches.visual
                bodyClient = $Matches.body
                rootRect = $Matches.root
                panelRect = $Matches.panel
            }
        }
    }
}

function Measure-UxSample {
    param([hashtable]$Sample)

    $projectPath = Join-Path $repoRoot $Sample.Project

    if (-not $SkipBuild) {
        & dotnet build $projectPath -c $Configuration -f net10.0-android | Out-Host
        if ($LASTEXITCODE -ne 0) {
            throw "Build failed for $($Sample.Name)"
        }
    }

    $apkPath = Get-ApkPath $projectPath $Configuration
    $apkInfo = Get-Item $apkPath

    Invoke-Adb -Command @("shell", "svc", "power", "stayon", "true") | Out-Null
    Invoke-Adb -Command @("shell", "input", "keyevent", "KEYCODE_WAKEUP") | Out-Null
    Invoke-Adb -Command @("shell", "wm", "dismiss-keyguard") | Out-Null
    Invoke-Adb -Command @("install", "-r", $apkPath) | Out-Host

    $launchComponent = Get-LaunchComponent $Sample.Package
    Invoke-Adb -Command @("logcat", "-c") | Out-Null
    Invoke-Adb -Command @("shell", "am", "force-stop", $Sample.Package) | Out-Null
    $amStartOutput = @(Invoke-Adb -Command @("shell", "am", "start", "-W", "-n", $launchComponent))
    Start-Sleep -Seconds $WaitSeconds

    $memInfo = @(Invoke-Adb -Command @("shell", "dumpsys", "meminfo", $Sample.Package))
    $logLines = @(Invoke-Adb -Command @("logcat", "-d", "-v", "time"))
    $perfLines = @($logLines | Where-Object { $_ -like "*UX_PERF*" })
    $cycles = @(Convert-Cycles $perfLines)
    $viewports = @(Convert-Viewports $perfLines)
    $completeLine = $perfLines | Where-Object { $_ -match "UX_PERF complete" } | Select-Object -Last 1

    [ordered]@{
        name = $Sample.Name
        project = $Sample.Project
        package = $Sample.Package
        apkSizeMb = [math]::Round($apkInfo.Length / 1MB, 2)
        amStartOutput = $amStartOutput
        totalPssKb = Get-TotalPssKb $memInfo
        complete = [bool]$completeLine
        cycles = $cycles
        viewports = $viewports
        perfLines = $perfLines
    }
}

Push-Location $repoRoot
try {
    $samples = @(
        @{
            Name = "raw"
            Project = "samples\BlazorAndroid.WebView.PerfSample\BlazorAndroid.WebView.PerfSample.csproj"
            Package = "com.blazorandroid.webview.perfsample"
        },
        @{
            Name = "maui"
            Project = "samples\BlazorAndroid.WebView.MauiSample\BlazorAndroid.WebView.MauiSample.csproj"
            Package = "com.companyname.blazorandroid.webview.mauisample"
        }
    )

    $results = foreach ($sample in $samples) {
        Measure-UxSample $sample
    }

    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $jsonPath = Join-Path $artifactRoot "android-ux-stress-$timestamp.json"
    $results | ConvertTo-Json -Depth 8 | Set-Content -Path $jsonPath -Encoding UTF8

    $summary = foreach ($result in $results) {
        $cycles = @($result.cycles)
        $firstViewport = @($result.viewports | Where-Object { $_.label -eq "start" } | Select-Object -First 1)

        [pscustomobject]@{
            Sample = $result.name
            Complete = $result.complete
            ApkMB = $result.apkSizeMb
            Cycles = $cycles.Count
            AvgCycleMs = if ($cycles.Count) { [math]::Round(($cycles | Measure-Object cycleMs -Average).Average, 1) } else { $null }
            AvgInputMs = if ($cycles.Count) { [math]::Round(($cycles | Measure-Object inputMs -Average).Average, 1) } else { $null }
            AvgListMs = if ($cycles.Count) { [math]::Round(($cycles | Measure-Object listMs -Average).Average, 1) } else { $null }
            TotalPssMB = if ($result.totalPssKb) { [math]::Round($result.totalPssKb / 1024, 1) } else { $null }
            Viewport = if ($firstViewport) { $firstViewport.inner } else { $null }
            PanelRect = if ($firstViewport) { $firstViewport.panelRect } else { $null }
        }
    }

    $summary | Format-Table -AutoSize
    Write-Host "Saved detailed result: $jsonPath"
}
finally {
    Pop-Location
}
