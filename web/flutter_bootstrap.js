{{flutter_js}}
{{flutter_build_config}}

// Same as Flutter's default bootstrap, plus loading-screen progress
// (window.imtLoading, defined in index.html).
(function () {
  var progress = window.imtLoading || { step: function () {}, done: function () {}, fail: function () {} };
  Promise.resolve(_flutter.loader.load({
    serviceWorkerSettings: {
      serviceWorkerVersion: {{flutter_service_worker_version}},
    },
    onEntrypointLoaded: async function (engineInitializer) {
      try {
        progress.step(1);
        var appRunner = await engineInitializer.initializeEngine();
        progress.step(2);
        await appRunner.runApp();
        progress.done();
      } catch (e) {
        progress.fail(e);
      }
    },
  })).catch(function (e) { progress.fail(e); });
})();
