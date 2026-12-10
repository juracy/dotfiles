(() => {
  const STYLE_KEY = "logseq-matugen-palette";
  const POLL_MS = 2000;
  let lastCss = null;

  async function applyPalette() {
    try {
      const res = await fetch(`./matugen.css?t=${Date.now()}`, { cache: "no-store" });
      if (!res.ok) return;
      const css = await res.text();
      if (!css || css === lastCss) return;
      lastCss = css;
      logseq.provideStyle({ key: STYLE_KEY, style: css });
    } catch (_) {
      // Ignore transient read errors while matugen is rewriting matugen.css
    }
  }

  logseq
    .ready(() => {
      applyPalette();
      const timer = setInterval(applyPalette, POLL_MS);
      const onFocus = () => applyPalette();

      try {
        parent.window.addEventListener("focus", onFocus);
      } catch (_) {}

      if (logseq.App && typeof logseq.App.onThemeModeChanged === "function") {
        logseq.App.onThemeModeChanged(onFocus);
      }

      logseq.beforeunload(async () => {
        clearInterval(timer);
        try {
          parent.window.removeEventListener("focus", onFocus);
        } catch (_) {}
      });
    })
    .catch(console.error);
})();
