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