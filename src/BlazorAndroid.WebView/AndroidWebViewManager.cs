using Android.OS;
using Android.Webkit;
using Microsoft.AspNetCore.Components;
using Microsoft.AspNetCore.Components.Web;
using Microsoft.AspNetCore.Components.WebView;
using Microsoft.Extensions.FileProviders;
using AUri = Android.Net.Uri;

namespace BlazorAndroid.WebView;

internal sealed class AndroidWebViewManager : WebViewManager
{
    public const string AppHostAddress = "0.0.0.0";
    public static readonly string AppOrigin = $"https://{AppHostAddress}/";
    public static readonly Uri AppOriginUri = new(AppOrigin);
    private static readonly AUri AndroidAppOriginUri = AUri.Parse(AppOrigin)!;

    private readonly Activity activity;
    private readonly Android.Webkit.WebView webView;
    private readonly Handler mainHandler;
    private readonly object outboundLock = new();
    private readonly Queue<Action> outboundMessages = new();
    private readonly object inboundLock = new();
    private readonly Queue<string> inboundMessages = new();
    private bool outboundDrainScheduled;
    private bool inboundDrainScheduled;
    private WebMessagePort? nativePort;
    private WebMessagePort? jsPort;

    public AndroidWebViewManager(
        Activity activity,
        Android.Webkit.WebView webView,
        IServiceProvider provider,
        Dispatcher dispatcher,
        IFileProvider fileProvider,
        JSComponentConfigurationStore jsComponents,
        string hostPageRelativePath)
        : base(provider, dispatcher, AppOriginUri, fileProvider, jsComponents, hostPageRelativePath)
    {
        this.activity = activity;
        this.webView = webView;
        mainHandler = new Handler(Looper.MainLooper!);
    }

    protected override void NavigateCore(Uri absoluteUri)
    {
        activity.RunOnUiThread(() => webView.LoadUrl(absoluteUri.AbsoluteUri));
    }

    protected override void SendMessage(string message)
    {
        EnqueueOutboundMessage(() => webView.PostWebMessage(new WebMessage(message), AndroidAppOriginUri));
    }

    public bool TryGetResponseContentForWebView(
        string uri,
        bool allowFallbackOnHostPage,
        out int statusCode,
        out string statusMessage,
        out Stream content,
        out IDictionary<string, string> headers)
    {
        return TryGetResponseContent(uri, allowFallbackOnHostPage, out statusCode, out statusMessage, out content, out headers);
    }

    public void ReceiveMessage(string message)
    {
        lock (inboundLock)
        {
            inboundMessages.Enqueue(message);

            if (inboundDrainScheduled)
            {
                return;
            }

            inboundDrainScheduled = true;
        }

        mainHandler.Post(DrainInboundMessages);
    }

    public void SetUpMessageChannel()
    {
        var ports = webView.CreateWebMessageChannel();
        nativePort = ports[0];
        jsPort = ports[1];
        nativePort.SetWebMessageCallback(new BlazorWebMessageCallback(ReceiveMessage));
        webView.PostWebMessage(new WebMessage("capturePort", [jsPort]), AndroidAppOriginUri);
    }

    private void EnqueueOutboundMessage(Action postMessage)
    {
        lock (outboundLock)
        {
            outboundMessages.Enqueue(postMessage);

            if (outboundDrainScheduled)
            {
                return;
            }

            outboundDrainScheduled = true;
        }

        mainHandler.Post(DrainOutboundMessages);
    }

    private void DrainOutboundMessages()
    {
        while (true)
        {
            Action postMessage;

            lock (outboundLock)
            {
                if (outboundMessages.Count == 0)
                {
                    outboundDrainScheduled = false;
                    return;
                }

                postMessage = outboundMessages.Dequeue();
            }

            postMessage();
        }
    }

    private void DrainInboundMessages()
    {
        while (true)
        {
            string message;

            lock (inboundLock)
            {
                if (inboundMessages.Count == 0)
                {
                    inboundDrainScheduled = false;
                    return;
                }

                message = inboundMessages.Dequeue();
            }

            MessageReceived(AppOriginUri, message);
        }
    }

    private sealed class BlazorWebMessageCallback : WebMessagePort.WebMessageCallback
    {
        private readonly Action<string> onMessageReceived;

        public BlazorWebMessageCallback(Action<string> onMessageReceived)
        {
            this.onMessageReceived = onMessageReceived;
        }

        public override void OnMessage(WebMessagePort? port, WebMessage? message)
        {
            if (message?.Data is { } data)
            {
                onMessageReceived(data);
            }
        }
    }
}
