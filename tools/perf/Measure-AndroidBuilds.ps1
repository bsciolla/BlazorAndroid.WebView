param(
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Debug",

    [int]$Iterations = 3,

    [switch]$NoRestore
)

$ErrorActionPreference = "Stop"

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$artifactRoot = Join-Path $repoRoot "artifacts\perf"
New-Item -ItemType Directory -Force $artifactRoot | Out-Null

function Invoke-TimedDotNet {
    param(
        [string]$Label,
        [string[]]$Arguments
    )

    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $output = @(& dotnet @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
    $timer.Stop()

    [ordered]@{
        label = $Label
        exitCode = $exitCode
        elapsedMs = [int]$timer.ElapsedMilliseconds
        outputTail = @($output | Select-Object -Last 25 | ForEach-Object { $_.ToString() })
    }
}

function Get-ApkSizeMb {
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
        return $null
    }

    return [math]::Round($apk.Length / 1MB, 2)
}

function Measure-BuildSample {
    param([hashtable]$Sample)

    $projectPath = Join-Path $repoRoot $Sample.Project
    $restoreArgs = @("restore", $projectPath)
    $buildArgs = @("build", $projectPath, "-c", $Configuration, "-f", "net10.0-android")

    if ($NoRestore) {
        $buildArgs += "--no-restore"
    }

    $runs = @()

    if (-not $NoRestore) {
        $restoreResult = Invoke-TimedDotNet "restore" $restoreArgs
        if ($restoreResult.exitCode -ne 0) {
            throw "Restore failed for $($Sample.Name)"
        }
        $runs += $restoreResult
    }

    for ($i = 1; $i -le $Iterations; $i++) {
        $cleanResult = Invoke-TimedDotNet "clean-$i" @("clean", $projectPath, "-c", $Configuration, "-f", "net10.0-android")
        if ($cleanResult.exitCode -ne 0) {
            throw "Clean failed for $($Sample.Name)"
        }
        $runs += $cleanResult

        $coldResult = Invoke-TimedDotNet "build-after-clean-$i" $buildArgs
        if ($coldResult.exitCode -ne 0) {
            throw "Build after clean failed for $($Sample.Name)"
        }
        $runs += $coldResult

        $noopResult = Invoke-TimedDotNet "no-op-build-$i" $buildArgs
        if ($noopResult.exitCode -ne 0) {
            throw "No-op build failed for $($Sample.Name)"
        }
        $runs += $noopResult
    }

    [ordered]@{
        name = $Sample.Name
        project = $Sample.Project
        configuration = $Configuration
        apkSizeMb = Get-ApkSizeMb $projectPath $Configuration
        runs = $runs
    }
}

Push-Location $repoRoot
try {
    $samples = @(
        @{
            Name = "raw"
            Project = "samples\BlazorAndroid.WebView.PerfSample\BlazorAndroid.WebView.PerfSample.csproj"
        },
        @{
            Name = "maui"
            Project = "samples\BlazorAndroid.WebView.MauiSample\BlazorAndroid.WebView.MauiSample.csproj"
        }
    )

    $results = foreach ($sample in $samples) {
        Measure-BuildSample $sample
    }

    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $jsonPath = Join-Path $artifactRoot "android-builds-$timestamp.json"
    $results | ConvertTo-Json -Depth 8 | Set-Content -Path $jsonPath -Encoding UTF8

    $summary = foreach ($result in $results) {
        foreach ($run in @($result.runs | Where-Object { $_ -is [System.Collections.IDictionary] })) {
            [pscustomobject]@{
                Sample = $result.name
                Step = $run.label
                Ms = $run.elapsedMs
                Seconds = [math]::Round($run.elapsedMs / 1000, 2)
                ApkMB = $result.apkSizeMb
            }
        }
    }

    $summary | Format-Table -AutoSize
    Write-Host "Saved detailed result: $jsonPath"
}
finally {
    Pop-Location
}
