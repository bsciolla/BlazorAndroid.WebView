param(
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Release",

    [string]$DeviceSerial = "",

    [int]$Iterations = 3,

    [int]$LaunchWaitSeconds = 8,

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

function Convert-DisplayedToMilliseconds {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $text = $Value.Trim().TrimStart("+")
    if ($text -match "^(?:(?<s>\d+)s)?(?<ms>\d+)ms$") {
        $seconds = if ($Matches.s) { [int]$Matches.s } else { 0 }
        return ($seconds * 1000) + [int]$Matches.ms
    }

    return $null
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

function Get-TotalPssKb {
    param([string[]]$MemInfo)

    foreach ($line in $MemInfo) {
        if ($line -match "TOTAL\s+(?<kb>\d+)") {
            return [int]$Matches.kb
        }
    }

    return $null
}

function Get-DisplayedMs {
    param(
        [string[]]$LogLines,
        [string]$PackageName
    )

    $displayedLine = $LogLines |
        Where-Object { $_ -match "Displayed\s+$([regex]::Escape($PackageName))/" } |
        Select-Object -Last 1

    if ($displayedLine -and $displayedLine -match ":\s+\+(?<duration>[0-9sms]+)") {
        return Convert-DisplayedToMilliseconds $Matches.duration
    }

    return $null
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

function Get-AmStartMetric {
    param(
        [string[]]$Output,
        [string]$Metric
    )

    $line = $Output | Where-Object { $_ -match "^$([regex]::Escape($Metric)):\s*(?<value>\d+)" } | Select-Object -Last 1
    if ($line) {
        return [int]$Matches.value
    }

    return $null
}

function Measure-Sample {
    param([hashtable]$Sample)

    $projectPath = Join-Path $repoRoot $Sample.Project
    $buildStatus = "skipped"
    $buildMilliseconds = $null

    if (-not $SkipBuild) {
        $buildTimer = [System.Diagnostics.Stopwatch]::StartNew()
        & dotnet build $projectPath -c $Configuration -f net10.0-android
        if ($LASTEXITCODE -ne 0) {
            throw "Build failed for $($Sample.Name)"
        }
        $buildTimer.Stop()
        $buildStatus = "ok"
        $buildMilliseconds = [int]$buildTimer.ElapsedMilliseconds
    }

    $apkPath = Get-ApkPath $projectPath $Configuration
    $apkInfo = Get-Item $apkPath
    $apkSizeBytes = $apkInfo.Length

    Invoke-Adb -Command @("shell", "svc", "power", "stayon", "true") | Out-Null
    Invoke-Adb -Command @("shell", "input", "keyevent", "KEYCODE_WAKEUP") | Out-Null
    Invoke-Adb -Command @("shell", "wm", "dismiss-keyguard") | Out-Null

    Invoke-Adb -Command @("install", "-r", $apkPath) | Out-Host
    $launchComponent = Get-LaunchComponent $Sample.Package

    $runs = @()
    for ($i = 1; $i -le $Iterations; $i++) {
        Invoke-Adb -Command @("logcat", "-c") | Out-Null
        Invoke-Adb -Command @("shell", "am", "force-stop", $Sample.Package) | Out-Null

        $launchTimer = [System.Diagnostics.Stopwatch]::StartNew()
        $amStartOutput = @(Invoke-Adb -Command @("shell", "am", "start", "-W", "-n", $launchComponent))
        Start-Sleep -Seconds $LaunchWaitSeconds
        $launchTimer.Stop()

        $memInfo = @(Invoke-Adb -Command @("shell", "dumpsys", "meminfo", $Sample.Package))
        $logLines = @(Invoke-Adb -Command @("logcat", "-d", "-v", "time"))
        $perfLines = @($logLines | Where-Object { $_ -like "*BAV_PERF*" })

        $runs += [ordered]@{
            iteration = $i
            launchWindowMs = [int]$launchTimer.ElapsedMilliseconds
            amThisTimeMs = Get-AmStartMetric $amStartOutput "ThisTime"
            amTotalTimeMs = Get-AmStartMetric $amStartOutput "TotalTime"
            amWaitTimeMs = Get-AmStartMetric $amStartOutput "WaitTime"
            activityDisplayedMs = Get-DisplayedMs $logLines $Sample.Package
            totalPssKb = Get-TotalPssKb $memInfo
            perfLines = $perfLines
        }
    }

    return [ordered]@{
        name = $Sample.Name
        project = $Sample.Project
        package = $Sample.Package
        buildStatus = $buildStatus
        buildMs = $buildMilliseconds
        apkPath = $apkPath
        apkSizeBytes = $apkSizeBytes
        apkSizeMb = [math]::Round($apkSizeBytes / 1MB, 2)
        runs = $runs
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
        Measure-Sample $sample
    }

    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $jsonPath = Join-Path $artifactRoot "android-samples-$timestamp.json"
    $results | ConvertTo-Json -Depth 8 | Set-Content -Path $jsonPath -Encoding UTF8

    $summary = foreach ($result in $results) {
        foreach ($run in $result.runs) {
            [pscustomobject]@{
                Sample = $result.name
                Iteration = $run.iteration
                ApkMB = $result.apkSizeMb
                ActivityDisplayedMs = $run.activityDisplayedMs
                AmTotalTimeMs = $run.amTotalTimeMs
                TotalPssMB = if ($run.totalPssKb) { [math]::Round($run.totalPssKb / 1024, 1) } else { $null }
            }
        }
    }

    $summary | Format-Table -AutoSize
    Write-Host "Saved detailed result: $jsonPath"
}
finally {
    Pop-Location
}
