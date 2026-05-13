param(
    [string] $PackageVersion = "10.0.0",
    [string] $EsbuildVersion = "0.28.0"
)

$ErrorActionPreference = "Stop"

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$packageRoot = Join-Path $env:USERPROFILE ".nuget\packages\microsoft.aspnetcore.components.webview\$PackageVersion\staticwebassets"
$source = Join-Path $packageRoot "blazor.webview.js"
$modules = Join-Path $packageRoot "blazor.modules.json"
$outDir = Join-Path $repoRoot "src\BlazorAndroid.WebView\staticwebassets"
$scratch = Join-Path $repoRoot ".tools\esbuild"
$esbuild = Join-Path $scratch "package\esbuild.exe"

if (-not (Test-Path $source)) {
    throw "Cannot find $source. Restore/build the project first."
}

New-Item -ItemType Directory -Force -Path $outDir | Out-Null
New-Item -ItemType Directory -Force -Path $scratch | Out-Null

if (-not (Test-Path $esbuild)) {
    $package = Invoke-RestMethod "https://registry.npmjs.org/@esbuild/win32-x64/$EsbuildVersion"
    $archive = Join-Path $scratch "esbuild-win32-x64-$EsbuildVersion.tgz"
    Invoke-WebRequest -Uri $package.dist.tarball -OutFile $archive
    tar -xzf $archive -C $scratch
}

$script = Get-Content $source -Raw

$replacements = [ordered]@{
    'import(e))});let f,p=1;' = 'Promise.reject(new Error("JS module import is disabled on legacy WebView.")))});let f,p=1;'
    'n.moduleExports=await import(r));const a=n.moduleExports;' = 'n.moduleExports=await Promise.reject(new Error("JS initializer imports are disabled on legacy WebView.")));const a=n.moduleExports;'
    'return t?.browserEventName||e' = 'return(null==t?void 0:t.browserEventName)||e'
    'a=n?.createEventArgs?n.createEventArgs(t):{},s=!0' = 'a=(null==n?void 0:n.createEventArgs)?n.createEventArgs(t):{},s=!0'
    'if(t?.length>0)' = 'if((null==t?void 0:t.length)>0)'
    'const a=G(o)?.getRootNode(),s=a&&a.activeElement;' = 'const a=function(e){return null==e?void 0:e.getRootNode()}(G(o)),s=a&&a.activeElement;'
    'document.getElementById(e)?.scrollIntoView()' = '(function(t){null==t||t.scrollIntoView()})(document.getElementById(e))'
    'if(t?.hasLocationChangingEventListeners){const n=e.state?._index??0,r=e.state?.userState,o=n-De' = 'if(null!=t&&t.hasLocationChangingEventListeners){const n=null==e.state?0:null==e.state._index?0:e.state._index,r=null==e.state?void 0:e.state.userState,o=n-De'
    'De=history.state?._index??0)' = 'De=null==history.state?0:null==history.state._index?0:history.state._index)'
    'a?.hasLocationChangingEventListeners' = '(null!=a&&a.hasLocationChangingEventListeners)'
    'history.state?.userState' = '(null==history.state?void 0:history.state.userState)'
    'r.rootBounds?.height' = '(null==r.rootBounds?void 0:r.rootBounds.height)'
    'r.parentNode?.removeChild(r)' = '(null==r.parentNode?void 0:r.parentNode.removeChild(r))'
    'c.getContext("2d")?.drawImage(s,0,0,c.width,c.height)' = 'function(e){null==e||e.drawImage(s,0,0,c.width,c.height)}(c.getContext("2d"))'
    'size:i?.size||0' = 'size:(null==i?void 0:i.size)||0'
    'I.get(e)?.[0]?.()' = 'function(e){null==e||null==e[0]||e[0]()}(I.get(e))'
    'e.logger?.log(It.Warning,' = 'null==e.logger||e.logger.log(It.Warning,'
    'I.get(n)?.[1]' = 'function(e){return null==e?void 0:e[1]}(I.get(n))'
    'return t[Ue]??={},{observersByDotNetObjectId:t[Ue],id:n}' = 'return null==t[Ue]&&(t[Ue]={}),{observersByDotNetObjectId:t[Ue],id:n}'
    'De=history.state?._index??0}function Me()' = 'De=null==history.state?0:null==history.state._index?0:history.state._index}function Me()'
    'class _{static{this.nextEventDelegatorId=0}constructor' = 'class _{constructor'
    'class L{constructor' = '_.nextEventDelegatorId=0;class L{constructor'
}

foreach ($needle in $replacements.Keys) {
    if (-not $script.Contains($needle)) {
        throw "Input script no longer contains expected text: $needle"
    }

    $script = $script.Replace($needle, $replacements[$needle])
}

$patched = Join-Path $outDir "blazor.webview.patched.js"
$loader = Join-Path $outDir "blazor.webview.js"
$output = Join-Path $outDir "blazor.webview.legacy.js"
Set-Content -Path $patched -Value $script -NoNewline -Encoding UTF8

& $esbuild $patched --target=es2015 --charset=utf8 --legal-comments=none --outfile=$output
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$legacy = Get-Content $output -Raw
$legacy = $legacy.Replace('init: function(e2, t2, n2, r2 = 50) {', 'init: function(e2, t2, n2, r2) { if (r2 === void 0) r2 = 50;')
$legacy = $legacy.Replace('navigateTo: function(e2, t2, n2 = false) {', 'navigateTo: function(e2, t2, n2) { if (n2 === void 0) n2 = false;')
$legacy = $legacy.Replace('constructor(e2 = true, t2, n2, r2 = 0) {', 'constructor(e2, t2, n2, r2) { if (e2 === void 0) e2 = true; if (r2 === void 0) r2 = 0;')
Set-Content -Path $output -Value $legacy -NoNewline -Encoding UTF8
Remove-Item $patched

$loaderScript = @'
(function () {
    function supports(source) {
        try {
            new Function(source);
            return true;
        } catch (_) {
            return false;
        }
    }

    function escapeAttribute(value) {
        return String(value)
            .replace(/&/g, "&amp;")
            .replace(/"/g, "&quot;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;");
    }

    var currentScript = document.currentScript;
    var source = currentScript && currentScript.getAttribute("src") || "_framework/blazor.webview.js";
    var isModernWebView =
        supports("var probe = ({ nested: { value: 1 } })?.nested?.value ?? 0;") &&
        supports("class Probe { static { this.ready = true; } }") &&
        supports("return import('data:text/javascript,export default 1');");
    var selectedSource = source.replace(/blazor\.webview\.js([?#].*)?$/, isModernWebView ? "blazor.webview.modern.js$1" : "blazor.webview.legacy.js$1");
    var attributes = "";

    if (currentScript) {
        for (var i = 0; i < currentScript.attributes.length; i++) {
            var attribute = currentScript.attributes[i];
            if (attribute.name.toLowerCase() !== "src") {
                attributes += " " + attribute.name + "=\"" + escapeAttribute(attribute.value) + "\"";
            }
        }
    }

    document.write("<script src=\"" + escapeAttribute(selectedSource) + "\"" + attributes + "><\/script>");
})();
'@
Set-Content -Path $loader -Value $loaderScript -NoNewline -Encoding UTF8

$checks = [ordered]@{
    DynamicImport = ([regex]::Matches($legacy, "\bimport\s*\(").Count)
    OptionalChaining = ([regex]::Matches($legacy, "\?\.").Count)
    Nullish = ([regex]::Matches($legacy, "\?\?").Count)
    StaticBlock = ([regex]::Matches($legacy, "static\{").Count)
    DefaultParams = ([regex]::Matches($legacy, "function\([^)]*=").Count + [regex]::Matches($legacy, "constructor\([^)]*=").Count)
}

[pscustomobject] $checks
