{{flutter_js}}
{{flutter_build_config}}

// "//groups" is the address of another server for a browser. Flutter would stop at it with an empty page.
if (location.pathname.startsWith('//')) {
  history.replaceState(null, '', location.pathname.replace(/^\/+/, '/') + location.search);
}

// Not a script in index.html: our script rules allow only files.
window.addEventListener('flutter-first-frame', () => document.getElementById('loading').remove());

_flutter.loader.load();
