using BlazorAndroid.WebView.Sample.Components;

namespace BlazorAndroid.WebView.PerfSample;

public sealed class AndroidUxPerfLogSink : IUxPerfLogSink
{
    public void Log(string message)
    {
        Android.Util.Log.Info("UX_PERF", message);
    }
}
