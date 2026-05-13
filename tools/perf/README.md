# Android Sample Performance Checks

This folder contains the first repeatable A/B check between:

- `raw`: the non-MAUI `BlazorAndroid.WebView.PerfSample` host.
- `maui`: the MAUI Blazor Hybrid sample.

Both samples render the same `BridgeProbe` Razor component and emit `BAV_PERF` logcat markers.

## Run

```powershell
.\tools\perf\Measure-AndroidSamples.ps1 -Configuration Release -Iterations 3
```

With a specific device:

```powershell
.\tools\perf\Measure-AndroidSamples.ps1 -DeviceSerial <device-serial> -Configuration Release -Iterations 5
```

## Captured Signals

- APK size.
- Android `ActivityTaskManager` displayed time when available.
- `dumpsys meminfo` total PSS after launch.
- `BAV_PERF` markers from the native host and WebView console.

The script writes a JSON result under `artifacts/perf`.

## Build-Time Audit

```powershell
.\tools\perf\Measure-AndroidBuilds.ps1 -Configuration Debug -Iterations 3
```

This measures restore, clean, build-after-clean, and no-op build times for the raw and MAUI samples. These numbers are for developer productivity and CI cost, not runtime viability on the Android device.

## UX Stress

```powershell
.\tools\perf\Measure-AndroidUxStress.ps1 -Configuration Debug -DeviceSerial <device-serial> -SkipBuild
```

The UX stress root has two pages:

- an input page that focuses a textbox and writes text through DOM input events;
- a list page that renders 30 rows on each visit.

The runner switches input -> list -> input repeatedly and emits `UX_PERF` logcat markers for cycle time, input time, list render time, viewport size, and panel rectangle. The goal is to expose both latency and usable-space differences between the raw Android host and MAUI.

## Interpreting Results

Treat the first run as warm-up noise unless the cold-start path is the explicit test. For meaningful comparisons, use at least five iterations per sample, keep the device awake, close unrelated apps, and record the device model/Android version.
