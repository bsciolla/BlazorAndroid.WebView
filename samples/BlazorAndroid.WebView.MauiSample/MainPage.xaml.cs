namespace BlazorAndroid.WebView.MauiSample;

public partial class MainPage : ContentPage
{
    public MainPage()
    {
#if ANDROID
        Android.Util.Log.Info("BAV_PERF", "maui_main_page_ctor_start");
#endif
        InitializeComponent();
#if ANDROID
        Android.Util.Log.Info("BAV_PERF", "maui_main_page_ctor_complete");
#endif
    }

    protected override void OnAppearing()
    {
        base.OnAppearing();
#if ANDROID
        Android.Util.Log.Info("BAV_PERF", "maui_main_page_appearing");
#endif
    }
}
