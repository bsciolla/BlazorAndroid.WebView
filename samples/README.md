# Samples

- `BlazorAndroid.WebView.Sample`
  Minimal Android app that hosts a Razor component library through `BlazorAndroid.WebView`.

- `BlazorAndroid.WebView.Sample.Components`
  Razor class library containing the minimal/perf probe UI.

- `BlazorAndroid.WebView.PerfSample`
  Stable raw Android host used by the performance harness. It renders the same `BridgeProbe` component as the MAUI comparison sample.

- `BlazorAndroid.WebView.Demo`
  Broader raw Android demo app with Razor routing and basic component pages.

- `BlazorAndroid.WebView.Demo.Components`
  Razor class library containing the demo router, layout, and pages.

- `BlazorAndroid.WebView.MauiSample`
  MAUI Blazor Hybrid comparison app. It uses the same `BridgeProbe` component as the raw sample.

Performance harness:

- `../tools/perf/Measure-AndroidSamples.ps1`
  Builds, installs, launches, and measures the raw and MAUI samples on a connected Android device.
