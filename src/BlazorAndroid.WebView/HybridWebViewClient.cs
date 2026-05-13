using Android.Webkit;
using AWebView = Android.Webkit.WebView;
using JObject = Java.Lang.Object;

namespace BlazorAndroid.WebView;

internal sealed class HybridWebViewClient : WebViewClient
{
    private readonly AndroidWebViewManager manager;
    private bool blazorStarted;

    public HybridWebViewClient(AndroidWebViewManager manager)
    {
        this.manager = manager;
    }

    public override WebResourceResponse? ShouldInterceptRequest(AWebView? view, IWebResourceRequest? request)
    {
        var requestUri = request?.Url?.ToString();
        if (string.IsNullOrWhiteSpace(requestUri))
        {
            return base.ShouldInterceptRequest(view, request);
        }

        var allowFallbackOnHostPage = requestUri.StartsWith(AndroidWebViewManager.AppOrigin, StringComparison.OrdinalIgnoreCase);
        var cleanUri = RemoveQueryString(requestUri);

        if (manager.TryGetResponseContentForWebView(
            cleanUri,
            allowFallbackOnHostPage,
            out var statusCode,
            out var statusMessage,
            out var content,
            out var headers))
        {
            var contentType = headers.TryGetValue("Content-Type", out var foundContentType)
                ? foundContentType
                : "application/octet-stream";

            return new WebResourceResponse(contentType, "UTF-8", statusCode, statusMessage, headers, content);
        }

        return base.ShouldInterceptRequest(view, request);
    }

    public override void OnPageFinished(AWebView? view, string? url)
    {
        base.OnPageFinished(view, url);

        if (view is null || string.IsNullOrWhiteSpace(url) || !url.StartsWith(AndroidWebViewManager.AppOrigin, StringComparison.OrdinalIgnoreCase))
        {
            return;
        }

        if (blazorStarted)
        {
            return;
        }

        blazorStarted = true;
        RunBlazorStartupScripts(view);
    }

    private void RunBlazorStartupScripts(AWebView view)
    {
        view.EvaluateJavascript(
            "(function() { return typeof(window.__BlazorStarted); })();",
            new JavaScriptValueCallback(blazorStarted =>
            {
                if (blazorStarted?.ToString() != "\"undefined\"")
                {
                    return;
                }

                view.EvaluateJavascript(
                    """
                    (function() {
                        if (window.__BlazorStarting || window.__BlazorStarted) {
                            return;
                        }

                        window.__BlazorStarting = true;
                        const channel = new MessageChannel();
                        var nativeJsPortOne = channel.port1;
                        var nativeJsPortTwo = channel.port2;
                        window.addEventListener('message', function (event) {
                            if (event.data != 'capturePort') {
                                nativeJsPortOne.postMessage(event.data)
                            }
                            else if (event.data == 'capturePort') {
                                if (event.ports[0] != null) {
                                    nativeJsPortTwo = event.ports[0]
                                }
                            }
                        }, false);

                        nativeJsPortOne.addEventListener('message', function (event) {
                        }, false);

                        nativeJsPortTwo.addEventListener('message', function (event) {
                            if (window.external.__callback) {
                                window.external.__callback(event.data);
                            }
                        }, false);
                        nativeJsPortOne.start();
                        nativeJsPortTwo.start();

                        window.external.sendMessage = function (message) {
                            nativeJsPortTwo.postMessage(message);
                        };

                        window.external.receiveMessage = function (callback) {
                            window.external.__callback = callback;
                        };
                    })();
                    """,
                    new JavaScriptValueCallback(_ =>
                    {
                        manager.SetUpMessageChannel();

                        view.EvaluateJavascript(
                            "Blazor.start(); window.__BlazorStarted = true; window.__BlazorStarting = false;",
                            new JavaScriptValueCallback(_ => { }));
                    }));
            }));
    }

    private static string RemoveQueryString(string uri)
    {
        var queryIndex = uri.IndexOf('?');
        return queryIndex >= 0 ? uri[..queryIndex] : uri;
    }

    private sealed class JavaScriptValueCallback : JObject, IValueCallback
    {
        private readonly Action<JObject?> callback;

        public JavaScriptValueCallback(Action<JObject?> callback)
        {
            this.callback = callback;
        }

        public void OnReceiveValue(JObject? value)
        {
            callback(value);
        }
    }
}
