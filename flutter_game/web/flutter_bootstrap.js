{{flutter_js}}
{{flutter_build_config}}

window.mountFlutterGame = function (hostElement, gameBaseUrl) {
  const base = gameBaseUrl.endsWith('/') ? gameBaseUrl : gameBaseUrl + '/';
  return _flutter.loader.load({
    config: {
      hostElement,
      entrypointBaseUrl: base,
      assetBase: base,
      canvasKitBaseUrl: base + 'canvaskit/',
    },
  });
};
