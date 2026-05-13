using Android.Webkit;
using BlazorAndroid.WebView;
using BlazorAndroid.WebView.Demo.Components;
using Microsoft.Extensions.DependencyInjection;
using AWebView = Android.Webkit.WebView;

namespace BlazorAndroid.WebView.Demo;

[Activity(Label = "@string/app_name", Theme = "@style/BlazorAndroidWebViewDemoTheme", MainLauncher = true)]
public sealed class MainActivity : Activity
{
    private BlazorAndroidWebViewHost? blazorHost;
    private AWebView? webView;

    protected override async void OnCreate(Bundle? savedInstanceState)
    {
        base.OnCreate(savedInstanceState);

        webView = CreateWebView();
        SetContentView(webView);

        var services = new ServiceCollection()
            .AddLogging()
            .AddBlazorAndroidWebViewHost()
            .BuildServiceProvider();

        blazorHost = await webView.HostBlazorAsync(
            this,
            services,
            Assets!,
            typeof(App),
            "#app");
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
