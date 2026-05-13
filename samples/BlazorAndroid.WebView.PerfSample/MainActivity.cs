using Android.Util;
using Android.Webkit;
using BlazorAndroid.WebView;
using BlazorAndroid.WebView.Sample.Components;
using Microsoft.Extensions.DependencyInjection;
using AWebView = Android.Webkit.WebView;

namespace BlazorAndroid.WebView.PerfSample;

[Activity(Label = "@string/app_name", Theme = "@style/BlazorAndroidWebViewPerfTheme", MainLauncher = true)]
public sealed class MainActivity : Activity
{
    private const string PerfTag = "BAV_PERF";

    private BlazorAndroidWebViewHost? blazorHost;
    private AWebView? webView;

    protected override async void OnCreate(Bundle? savedInstanceState)
    {
        Log.Info(PerfTag, "perf_activity_on_create_start");
        base.OnCreate(savedInstanceState);

        webView = CreateWebView();
        SetContentView(webView);
        Log.Info(PerfTag, "perf_webview_set_content");

        var services = new ServiceCollection()
            .AddLogging()
            .AddSingleton<IUxPerfLogSink, AndroidUxPerfLogSink>()
            .AddBlazorAndroidWebViewHost()
            .BuildServiceProvider();

        Log.Info(PerfTag, "perf_host_blazor_start");
        blazorHost = await webView.HostBlazorAsync(
            this,
            services,
            Assets!,
            typeof(UxStressApp),
            "#app");
        Log.Info(PerfTag, "perf_host_blazor_complete");
    }

    protected override async void OnDestroy()
    {
        if (blazorHost is not null)
        {
            await blazorHost.DisposeAsync();
            blazorHost = null;
        }

        webView?.Destroy();
        webView = null;

        base.OnDestroy();
    }

    private static AWebView CreateWebView()
    {
        var webView = new AWebView(Android.App.Application.Context);
        webView.Settings.JavaScriptEnabled = true;
        webView.Settings.DomStorageEnabled = true;
        webView.Settings.AllowFileAccess = false;
        webView.Settings.AllowContentAccess = false;
        return webView;
    }
}
