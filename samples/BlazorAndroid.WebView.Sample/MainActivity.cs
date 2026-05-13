using Android.Webkit;
using Android.Util;
using BlazorAndroid.WebView;
using BlazorAndroid.WebView.Sample.Components;
using Microsoft.Extensions.DependencyInjection;
using AWebView = Android.Webkit.WebView;

namespace BlazorAndroid.WebView.Sample;

[Activity(Label = "@string/app_name", Theme = "@style/BlazorAndroidWebViewSampleTheme", MainLauncher = true)]
public sealed class MainActivity : Activity
{
    private const string PerfTag = "BAV_PERF";

    private BlazorAndroidWebViewHost? blazorHost;
    private AWebView? webView;

    protected override async void OnCreate(Bundle? savedInstanceState)
    {
        Log.Info(PerfTag, "raw_activity_on_create_start");
        base.OnCreate(savedInstanceState);

        webView = CreateWebView();
        SetContentView(webView);
        Log.Info(PerfTag, "raw_webview_set_content");

        var services = new ServiceCollection()
            .AddLogging()
            .AddBlazorAndroidWebViewHost()
            .BuildServiceProvider();

        Log.Info(PerfTag, "raw_host_blazor_start");
        blazorHost = await webView.HostBlazorAsync(
            this,
            services,
            Assets!,
            typeof(BridgeProbe),
            "#app");
        Log.Info(PerfTag, "raw_host_blazor_complete");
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
