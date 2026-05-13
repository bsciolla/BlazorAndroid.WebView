using Android.Content.Res;
using Microsoft.Extensions.FileProviders;
using Microsoft.Extensions.Primitives;

namespace BlazorAndroid.WebView;

internal sealed class AndroidAssetFileProvider : IFileProvider
{
    private readonly AssetManager assets;
    private readonly string root;

    public AndroidAssetFileProvider(AssetManager assets, string root)
    {
        this.assets = assets;
        this.root = root.Trim('/');
    }

    public IDirectoryContents GetDirectoryContents(string subpath)
    {
        return NotFoundDirectoryContents.Singleton;
    }

    public IFileInfo GetFileInfo(string subpath)
    {
        var normalized = Normalize(subpath);
        return new AndroidAssetFileInfo(assets, normalized);
    }

    public IChangeToken Watch(string filter)
    {
        return NullChangeToken.Singleton;
    }

    private string Normalize(string subpath)
    {
        var cleanSubpath = subpath.TrimStart('/').Replace('\\', '/');
        return string.IsNullOrWhiteSpace(cleanSubpath)
            ? root
            : $"{root}/{cleanSubpath}";
    }

    private sealed class AndroidAssetFileInfo : IFileInfo
    {
        private readonly AssetManager assets;
        private readonly string path;
        private readonly Lazy<bool> exists;

        public AndroidAssetFileInfo(AssetManager assets, string path)
        {
            this.assets = assets;
            this.path = path;
            Name = Path.GetFileName(path);
            exists = new Lazy<bool>(() =>
            {
                try
                {
                    using var stream = assets.Open(path);
                    return true;
                }
                catch
                {
                    return false;
                }
            });
        }

        public bool Exists => exists.Value;

        public long Length => -1;

        public string? PhysicalPath => null;

        public string Name { get; }

        public DateTimeOffset LastModified => DateTimeOffset.UnixEpoch;

        public bool IsDirectory => false;

        public Stream CreateReadStream()
        {
            return assets.Open(path);
        }
    }
}
