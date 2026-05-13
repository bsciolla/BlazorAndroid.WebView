using Android.Content.Res;
using Android.Webkit;
using Microsoft.AspNetCore.Components;
using Microsoft.AspNetCore.Components.Web;

namespace BlazorAndroid.WebView;

public sealed class BlazorAndroidWebViewHost : IAsyncDisposable
{
    private readonly AndroidWebViewManager webViewManager;

    private BlazorAndroidWebViewHost(AndroidWebViewManager webViewManager)
    {
        this.webViewManager = webViewManager;
    }

    public static async Task<BlazorAndroidWebViewHost> CreateAsync(
        Activity activity,
        Android.Webkit.WebView webView,
        IServiceProvider services,
        AssetManager assets,
        Type rootComponent,
        string selector,
        string hostPage = "index.html",
        string assetRoot = "wwwroot",
        ParameterView? parameters = null)
    {
        ArgumentNullException.ThrowIfNull(activity);
        ArgumentNullException.ThrowIfNull(webView);
        ArgumentNullException.ThrowIfNull(services);
        ArgumentNullException.ThrowIfNull(assets);
        ArgumentNullException.ThrowIfNull(rootComponent);

        var manager = new AndroidWebViewManager(
            activity,
            webView,
            services,
            Dispatcher.CreateDefault(),
            new AndroidAssetFileProvider(assets, assetRoot),
            new JSComponentConfigurationStore(),
            hostPage);

        webView.SetWebViewClient(new HybridWebViewClient(manager));
        await manager.AddRootComponentAsync(rootComponent, selector, parameters ?? ParameterView.Empty);
        manager.Navigate("/");

        return new BlazorAndroidWebViewHost(manager);
    }

    public ValueTask DisposeAsync()
    {
        return webViewManager.DisposeAsync();
    }
}
