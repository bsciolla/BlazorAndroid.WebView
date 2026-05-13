using Microsoft.Extensions.DependencyInjection;

namespace BlazorAndroid.WebView;

public static class BlazorAndroidWebViewServiceCollectionExtensions
{
    public static IServiceCollection AddBlazorAndroidWebViewHost(this IServiceCollection services)
    {
        return services.AddBlazorWebView();
    }
}
