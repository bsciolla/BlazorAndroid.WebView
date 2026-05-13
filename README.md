# BlazorAndroid.WebView

Lightweight Android host for Blazor WebView components in a native app.

## Background

Blazor comes in three flavours: Server (UI runs on a remote host, DOM diffs over SignalR), WebAssembly (UI runs in the browser, .NET compiled to WASM), and Hybrid (UI runs in the local process, painted into a native WebView). This repo is about the third one.

In Hybrid, the Blazor "server" runs on the device. No remote SignalR endpoint, no Kestrel (the cross-platform ASP.NET Core HTTP server) — the renderer, the components, and the .NET runtime all live in the app process, and the WebView paints DOM diffs sent across an in-process JS bridge. The app is offline-capable by default.

The renderer is `Microsoft.AspNetCore.Components.WebView.WebViewManager` — an abstract base class that owns the JS bridge, root components, and static-asset resolution. Microsoft ships three official subclasses today:

- `BlazorWebViewHandler` for .NET MAUI (covers Android, iOS, macOS, Windows).
- `WpfWebView2Manager` for WPF (Windows, WebView2).
- `WindowsFormsWebView2Manager` for WinForms (Windows, WebView2).

For Android, the supported route is the MAUI one: a `<BlazorWebView>` control inside a MAUI page, going through `BlazorWebViewHandler`.

This repo adds a fourth subclass — `AndroidWebViewManager` — that targets `android.webkit.WebView` directly from a native `.NET for Android` Activity, without going through MAUI.

```
   MAUI app                       .NET for Android Activity
       │                                    │
   <BlazorWebView> control          android.webkit.WebView
       │                                    │
   BlazorWebViewHandler             AndroidWebViewManager
        (MAUI)                          (this repo)
       │                                    │
   WebViewManager  (abstract)       WebViewManager  (abstract)
       │                                    │
   Razor components                 Razor components
```

It might fit when:

- The target is Android only.
- Blazor needs to sit inside an existing native Activity, layout, or fragment.
- The MAUI app model, Handlers, resizetizer, and multi-target build are not needed.

Design choices align with MAUI Blazor Hybrid: Razor, JS interop, DI, the file-provider abstraction, and `blazor.webview.js` are unchanged. Only the host shell differs.

## Repository Layout

- `src/BlazorAndroid.WebView`
  Reusable Android host library. Owns the `WebViewManager` adapter, Android asset file provider, JS/.NET message bridge, FIFO message serialization, and public hosting API.

- `samples/BlazorAndroid.WebView.Sample`
  Minimal Android app. Creates a native `WebView`, registers services, and hosts a Razor root component through the library.

- `samples/BlazorAndroid.WebView.Sample.Components`
  Razor class library used by the sample app. Proves that normal `.razor` components can be compiled outside the Android app and bound as the root component.

- `samples/BlazorAndroid.WebView.PerfSample`
  Stable raw Android performance sample used by the perf harness.

- `samples/BlazorAndroid.WebView.Demo`
  Broader raw Android demo with Razor navigation and basic component pages.

- `samples/BlazorAndroid.WebView.Demo.Components`
  Razor class library containing the demo router, layout, and pages.

- `samples/BlazorAndroid.WebView.MauiSample`
  MAUI Blazor Hybrid comparison app. It renders the same Razor probe component as the raw Android sample for comparison.

- `tools/perf`
  Android build/install/launch scripts for collecting APK size, startup markers, memory usage, and build times from both samples.

## Current Proof

- No MAUI.
- No Kestrel/local HTTP server.
- Razor components run in the native .NET Android process.
- Android `WebView` paints the DOM.
- `blazor.webview.js` is packaged by the host library.
- JS/.NET messages use Android `WebMessagePort`.
- Bridge messages are serialized through FIFO queues on Android's main handler.
- The sample renders a `.razor` component library, handles clicks, and receives text input events.

## Sample Host Code

The Android sample stays intentionally small:

```csharp
var services = new ServiceCollection()
    .AddLogging()
    .AddBlazorAndroidWebViewHost()
    .BuildServiceProvider();

blazorHost = await webView.HostBlazorAsync(
    this,
    services,
    Assets!,
    typeof(BridgeProbe),
    "#app");
```

## Tested with

- .NET 10, `net10.0-android36.0`.
- Manual smoke tests: build, install, launch, click, text input. The `samples/` projects are kept buildable as the regression check.

Compatibility note: recent Blazor WebView scripts can contain JavaScript syntax that older Android System WebView builds fail to parse before any runtime branch can run, such as optional chaining, nullish coalescing, class static blocks, and dynamic `import()`. To avoid hardcoding a brittle WebView version threshold, the package exposes `_framework/blazor.webview.js` as a tiny ES5-safe loader that probes actual syntax support with `new Function(...)`. Compatible WebViews load `blazor.webview.modern.js`, copied at build time from the resolved `Microsoft.AspNetCore.Components.WebView` package, while older WebViews load this package's frozen `blazor.webview.legacy.js` fallback with those constructs removed or disabled.

## Current Performance Snapshot

These numbers are early signals, not benchmark-grade claims. They were collected in Release on one connected Android device with the scripts under `tools/perf`.

Startup/memory smoke test:

| Sample | APK | Cold launch | PSS |
| --- | ---: | ---: | ---: |
| Raw `BlazorAndroid.WebView.PerfSample` | 10.10 MB | 876 ms | 104.8 MB |
| MAUI `BlazorAndroid.WebView.MauiSample` | 27.98 MB | 1,260 ms | 146.6 MB |

Fresh-component UX stress test:

| Sample | Cycles | Avg cycle | Avg input | Avg 30-row list | PSS |
| --- | ---: | ---: | ---: | ---: | ---: |
| Raw `BlazorAndroid.WebView.PerfSample` | 12 | 101.8 ms | 24.7 ms | 55.3 ms | 100.7 MB |
| MAUI `BlazorAndroid.WebView.MauiSample` | 12 | 113.2 ms | 26.5 ms | 60.8 ms | 145.4 MB |

Release build-time audit:

| Sample | Clean | Build after clean | No-op build |
| --- | ---: | ---: | ---: |
| Raw `BlazorAndroid.WebView.PerfSample` | 1.19 s | 40.76 s | 32.32 s |
| MAUI `BlazorAndroid.WebView.MauiSample` | 3.08 s | 122.13 s | 32.06 s |

Current read:

- Raw host is materially smaller: about 64% smaller in this Release smoke test.
- Raw host used less memory in both Release runs.
- Raw host launched faster in the startup smoke test.
- Raw host was slightly faster in the fresh-component UX stress test.
- Raw Release with `TrimMode=full` launched but stayed on `Loading...`; `TrimMode=partial` produced a working Release app for these measurements.
- The next useful tests are repeated Release runs, real keyboard input through Android IME, and heavier page/list sizes.

## Using the NuGet package

The package is not published on nuget.org yet. To use it today, clone this repo and pack the library locally:

```powershell
git clone https://github.com/<your-fork>/BlazorAndroid.WebView.git
dotnet pack src/BlazorAndroid.WebView/BlazorAndroid.WebView.csproj -c Release -o ./nupkgs
```

Then point your `.NET for Android` app at the produced `.nupkg` — either by adding `./nupkgs` as a local source in a `NuGet.Config`, or by copying the file into a folder already registered as a source — and install it:

```powershell
dotnet add package BlazorAndroid.WebView
```

Once a build is published to nuget.org, the `dotnet add package` line alone will be enough.

A `buildTransitive` target ships with the package, so the Blazor WebView scripts land in the consuming app's assets automatically — nothing to copy by hand:

- `wwwroot/_framework/blazor.webview.js`
- `wwwroot/_framework/blazor.webview.modern.js`
- `wwwroot/_framework/blazor.webview.legacy.js`
- `wwwroot/_framework/blazor.modules.json`

The package itself only carries the loader and legacy fallback. The modern script and module manifest are resolved from the consuming build's selected `Microsoft.AspNetCore.Components.WebView` version.

From there, the host code in [Sample Host Code](#sample-host-code) is enough to bring up a Razor root component.

## Caveats

Provided as-is. It hasn't been run under production conditions yet — think of it as a working proof and a starting point, not a supported product.

A few things worth knowing:

- Maintenance lives here. MAUI's `BlazorWebViewHandler` is maintained by Microsoft, so Android `WebView` quirks tend to get fixed upstream. With this library, that work would land here or in a fork.
- `WebViewManager` is a public extensibility point, but not a stable consumer API. Each major .NET upgrade is closer to a small port than a drop-in.
- Android coverage is narrow — built against `net10.0-android36.0` and exercised on a small set of devices. Older-API-level quirks (notably API 30/31, see `dotnet/maui#27327`) aren't specifically handled.
- Lifecycle integration is minimal. Activity pause/resume, configuration changes, back navigation, focus loss/regain, and disposal/recreation aren't wired into the host yet.
- No automated tests. Verification today is manual (build, install, launch, click, type). No UI tests, no instrumented tests, no device-matrix CI.
- Performance numbers are indicative. The `tools/perf` harness measures one Razor probe on one device — enough for an order-of-magnitude comparison with MAUI, not for characterizing real workloads.
- No independent security review. Asset resolution, message bridging, and the `https://0.0.0.0/` origin mirror MAUI's approach but haven't been audited in this codebase.

For production use, expect to own the Android glue, follow .NET-Android releases, and add the test coverage that isn't here yet.

## License

MIT. See [`LICENSE`](LICENSE).
