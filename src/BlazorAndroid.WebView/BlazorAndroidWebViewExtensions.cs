using Android.Content.Res;
using Android.Webkit;
using Microsoft.AspNetCore.Components;

namespace BlazorAndroid.WebView;

public static class BlazorAndroidWebViewExtensions
{
    public static Task<BlazorAndroidWebViewHost> HostBlazorAsync(
        this Android.Webkit.WebView webView,
        Activity activity,
        IServiceProvider services,
        AssetManager assets,
        Type rootComponent,
        string selector,
        string hostPage = "index.html",
        string assetRoot = "wwwroot",
        ParameterView? parameters = null)
    {
        return BlazorAndroidWebViewHost.CreateAsync(
            activity,
            webView,
            services,
            assets,
            rootComponent,
            selector,
            hostPage,
            assetRoot,
            parameters);
    }
}
