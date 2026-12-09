(() => {
  const host = window.location.hostname;
  const isTeamsHost =
    host === "teams.microsoft.com" ||
    host === "teams.cloud.microsoft" ||
    host.endsWith(".teams.microsoft.com");
  const isEmbeddedOutlook = !isTeamsHost && window !== window.top;

  // Only theme Outlook origins when embedded inside Teams (e.g. New Calendar iframe).
  if (!isTeamsHost && !isEmbeddedOutlook) {
    return;
  }

  if (isEmbeddedOutlook && document.documentElement) {
    document.documentElement.setAttribute("data-teams-matugen-owa", "1");
  }

  const STYLE_ID = "teams-matugen-theme";
  const AUTO_STYLE_ID = "teams-matugen-auto";
  const POLL_MS = 2000;

  // Teams/OWA default dark neutral surface ramp -> matugen surfaces
  const NEUTRAL_BG_MAP = {
    "#000000": "var(--teams-matugen-titlebar)",
    "#0a0a0a": "var(--teams-matugen-titlebar)",
    "#0f0f0f": "var(--teams-matugen-titlebar)",
    "#141414": "var(--teams-matugen-canvas)",
    "#1a1a1a": "var(--teams-matugen-sidebar)",
    "#1b1a19": "var(--teams-matugen-canvas)",
    "#1f1f1f": "var(--teams-matugen-sidebar)",
    "#201f1e": "var(--teams-matugen-canvas)",
    "#212121": "var(--teams-matugen-canvas)",
    "#242424": "var(--teams-matugen-canvas)",
    "#252423": "var(--teams-matugen-sidebar)",
    "#292929": "var(--teams-matugen-card)",
    "#2d2c2b": "var(--teams-matugen-card)",
    "#323130": "var(--teams-matugen-elevated)",
    "#333333": "var(--teams-matugen-elevated)",
    "#383838": "var(--teams-matugen-elevated)",
    "#3b3a39": "var(--teams-matugen-elevated)",
    "#3d3d3d": "var(--teams-matugen-elevated-high)",
  };

  // Teams/OWA default brand indigo/purple ramp -> foregrounds, borders, accent bars, checkboxes
  const BRAND_COLOR_MAP = {
    "#161525": "color-mix(in srgb, var(--teams-matugen-accent-container) 28%, var(--teams-matugen-canvas))",
    "#1b1b30": "color-mix(in srgb, var(--teams-matugen-accent-container) 35%, var(--teams-matugen-canvas))",
    "#262645": "var(--teams-matugen-my-message-bg)",
    "#262847": "var(--teams-matugen-my-message-bg)",
    "#272845": "var(--teams-matugen-my-message-bg)",
    "#282840": "var(--teams-matugen-my-message-bg)",
    "#2b2b40": "var(--teams-matugen-my-message-bg)",
    "#2b2d4d": "var(--teams-matugen-my-message-bg)",
    "#2e2e48": "var(--teams-matugen-my-message-bg)",
    "#2f2f4a": "var(--teams-matugen-my-message-bg)",
    "#31314e": "var(--teams-matugen-my-message-hover)",
    "#313359": "var(--teams-matugen-my-message-hover)",
    "#383966": "var(--teams-matugen-accent-container)",
    "#3c3e73": "var(--teams-matugen-accent-container)",
    "#3d3e78": "var(--teams-matugen-accent-container)",
    "#444791": "var(--teams-matugen-accent-container)",
    "#494c89": "var(--teams-matugen-accent-container)",
    "#4c4f93": "var(--teams-matugen-accent)",
    "#4f52b2": "var(--teams-matugen-accent)",
    "#5b5fc7": "var(--teams-matugen-accent)",
    "#6264a7": "var(--teams-matugen-accent)",
    "#7579eb": "var(--teams-matugen-accent)",
    "#7f85f5": "var(--teams-matugen-accent)",
    "#8b8cc7": "var(--teams-matugen-accent)",
    "#9299f7": "var(--teams-matugen-accent)",
    "#a6a7dc": "var(--teams-matugen-accent)",
    "#b6bcfa": "var(--teams-matugen-accent)",
    "#c5cbfa": "var(--teams-matugen-accent)",
  };

  // Same brand ramp for container backgrounds that hold white/light text (e.g.
  // Outlook Calendar event cards): cap at primary_container so text stays high-contrast.
  const BRAND_SURFACE_MAP = {
    ...BRAND_COLOR_MAP,
    "#4c4f93": "var(--teams-matugen-accent-container)",
    "#4f52b2": "var(--teams-matugen-accent-container)",
    "#5b5fc7": "var(--teams-matugen-accent-container)",
    "#6264a7": "var(--teams-matugen-accent-container)",
    "#7579eb": "var(--teams-matugen-accent-container)",
    "#7f85f5": "var(--teams-matugen-accent-container)",
    "#8b8cc7": "var(--teams-matugen-accent-container)",
    "#9299f7": "var(--teams-matugen-accent-container)",
    "#a6a7dc": "var(--teams-matugen-accent-container)",
    "#b6bcfa": "var(--teams-matugen-accent-container)",
    "#c5cbfa": "var(--teams-matugen-accent-container)",
  };

  const ALL_BG_MAP = { ...NEUTRAL_BG_MAP, ...BRAND_COLOR_MAP };
  const ALL_SURFACE_BG_MAP = { ...NEUTRAL_BG_MAP, ...BRAND_SURFACE_MAP };

  let lastCss = null;
  let lastAutoCss = null;
  let timerId = null;
  let refreshing = false;
  let autoScanScheduled = false;
  let domScanScheduled = false;

  function ensureStyleElement(id) {
    let style = document.getElementById(id);
    const target = document.head || document.documentElement;
    if (!style) {
      style = document.createElement("style");
      style.id = id;
      target.appendChild(style);
    } else if (document.head && style.parentNode !== document.head) {
      document.head.appendChild(style);
    }
    return style;
  }

  function keepStylesLast() {
    if (!document.head) return;
    // Keep AUTO_STYLE_ID before STYLE_ID so explicit tokens in theme.css always
    // take precedence over auto-remapped rules.
    for (const id of [AUTO_STYLE_ID, STYLE_ID]) {
      const style = document.getElementById(id);
      if (style && style.parentNode === document.head && document.head.lastElementChild !== style) {
        document.head.appendChild(style);
      }
    }
  }

  function updateThemeColorMeta() {
    if (window !== window.top || !document.head) return;
    const color = getComputedStyle(document.documentElement)
      .getPropertyValue("--teams-matugen-titlebar")
      .trim();
    if (!color) return;

    const metas = document.querySelectorAll('meta[name="theme-color"]');
    if (metas.length === 0) {
      const meta = document.createElement("meta");
      meta.name = "theme-color";
      meta.setAttribute("content", color);
      document.head.appendChild(meta);
      return;
    }
    for (const meta of metas) {
      if (meta.getAttribute("content") !== color) {
        meta.setAttribute("content", color);
      }
    }
  }

  function rgbToHex(r, g, b) {
    return (
      "#" +
      [r, g, b]
        .map((n) => Math.max(0, Math.min(255, Number(n))).toString(16).padStart(2, "0"))
        .join("")
    );
  }

  // Returns { hex, alpha } for #rgb, #rrggbb, rgb(...), rgba(...).
  function parseColor(raw) {
    if (!raw) return null;
    const val = raw.trim().toLowerCase();
    if (/^#[0-9a-f]{6}$/.test(val)) return { hex: val, alpha: 1 };
    if (/^#[0-9a-f]{3}$/.test(val)) {
      return {
        hex: "#" + val[1] + val[1] + val[2] + val[2] + val[3] + val[3],
        alpha: 1,
      };
    }
    const rgb = val.match(
      /^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([0-9.]+)\s*)?\)$/
    );
    if (rgb) {
      const alpha = rgb[4] !== undefined ? Number(rgb[4]) : 1;
      if (alpha === 0) return null;
      return { hex: rgbToHex(rgb[1], rgb[2], rgb[3]), alpha };
    }
    return null;
  }

  function mapParsedColor(parsed, lookupMap) {
    if (!parsed) return null;
    let mapped = lookupMap[parsed.hex];

    // Fallback matcher for minor tint variants of Teams' default blue-indigo calendar palette
    // (only hue in narrow indigo band where B significantly exceeds R and G, and R ~= G).
    if (!mapped && (lookupMap === BRAND_COLOR_MAP || lookupMap === BRAND_SURFACE_MAP || lookupMap === ALL_SURFACE_BG_MAP)) {
      const r = parseInt(parsed.hex.slice(1, 3), 16);
      const g = parseInt(parsed.hex.slice(3, 5), 16);
      const b = parseInt(parsed.hex.slice(5, 7), 16);
      if (b - Math.max(r, g) >= 14 && Math.abs(r - g) <= 16 && b >= 34) {
        const capAtContainer = lookupMap === BRAND_SURFACE_MAP || lookupMap === ALL_SURFACE_BG_MAP;
        if (b <= 50) {
          mapped =
            "color-mix(in srgb, var(--teams-matugen-accent-container) 28%, var(--teams-matugen-canvas))";
        } else if (b <= 95) {
          mapped = "var(--teams-matugen-my-message-bg)";
        } else if (b <= 145 || capAtContainer) {
          mapped = "var(--teams-matugen-accent-container)";
        } else {
          mapped = "var(--teams-matugen-accent)";
        }
      }
    }

    if (!mapped) return null;
    if (parsed.alpha < 0.99) {
      const pct = Math.round(parsed.alpha * 100);
      return `color-mix(in srgb, ${mapped} ${pct}%, transparent)`;
    }
    return mapped;
  }

  function mapColorValue(raw, lookupMap) {
    return mapParsedColor(parseColor(raw), lookupMap);
  }

  function syncAutoTokenOverrides() {
    const overridesBySelector = new Map();

    for (const sheet of document.styleSheets) {
      const owner = sheet.ownerNode;
      if (owner && (owner.id === STYLE_ID || owner.id === AUTO_STYLE_ID)) continue;

      let rules;
      try {
        rules = sheet.cssRules;
      } catch {
        continue;
      }
      if (!rules) continue;

      for (const rule of rules) {
        if (rule.type !== CSSRule.STYLE_RULE || !rule.style) continue;
        const style = rule.style;
        const sel = rule.selectorText;

        for (let i = 0; i < style.length; i++) {
          const prop = style[i];
          let lookupMap = null;

          if (prop.startsWith("--")) {
            if (
              /color|bg|background|surface|brand|bubble|chat|header|nav|rail|theme|neutral|white|black|accent|calendar|event|border|stroke|foreground|text/i.test(
                prop
              ) &&
              !/status|presence|available|busy|away|offline|green|yellow|orange|danger|error|warning|success/i.test(
                prop
              )
            ) {
              const isFgOrStroke =
                /foreground|text|link|stroke|border|icon|outline/i.test(prop) &&
                !/background|bg|surface/i.test(prop);
              lookupMap = isFgOrStroke ? ALL_BG_MAP : ALL_SURFACE_BG_MAP;
            }
          } else if (prop === "background-color" || prop === "background") {
            lookupMap = ALL_SURFACE_BG_MAP;
          } else if (
            prop === "color" ||
            prop === "border-color" ||
            prop === "border-left-color" ||
            prop === "border-top-color" ||
            prop === "border-right-color" ||
            prop === "border-bottom-color" ||
            prop === "fill" ||
            prop === "stroke"
          ) {
            lookupMap = BRAND_COLOR_MAP;
          }

          if (!lookupMap) continue;

          const mapped = mapColorValue(style.getPropertyValue(prop), lookupMap);
          if (!mapped) continue;

          let map = overridesBySelector.get(sel);
          if (!map) {
            map = new Map();
            overridesBySelector.set(sel, map);
          }
          map.set(prop, mapped);
        }
      }
    }

    const blocks = [];
    for (const [sel, map] of overridesBySelector.entries()) {
      const decls = [];
      for (const [prop, val] of map.entries()) {
        decls.push(`  ${prop}: ${val} !important;`);
      }
      blocks.push(`${sel} {\n${decls.join("\n")}\n}`);
    }

    const css = blocks.join("\n\n");
    if (css === lastAutoCss) return;
    lastAutoCss = css;
    ensureStyleElement(AUTO_STYLE_ID).textContent = css;
    keepStylesLast();
  }

  function remapGradientString(str) {
    if (!str || !str.includes("gradient")) return null;
    let changed = false;
    const replaced = str.replace(
      /rgba?\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*(?:,\s*[0-9.]+\s*)?\)|#[0-9a-fA-F]{3,6}\b/g,
      (token) => {
        const mapped = mapColorValue(token, BRAND_COLOR_MAP);
        if (mapped) {
          changed = true;
          return mapped;
        }
        return token;
      }
    );
    return changed ? replaced : null;
  }

  // Only purely decorative thin strips/dots (event left bars, current-time dot)
  // with no child icon/text use bright primary; checkboxes, buttons, and cards
  // use primary_container so light checkmarks/text always keep high contrast.
  function isSmallAccentBox(el) {
    if (el.childElementCount > 0 || el.textContent.trim() !== "") return false;
    const rect = el.getBoundingClientRect();
    return (rect.width > 0 && rect.width <= 12) || (rect.height > 0 && rect.height <= 12);
  }

  function hexLuminance(hex) {
    const r = parseInt(hex.slice(1, 3), 16) / 255;
    const g = parseInt(hex.slice(3, 5), 16) / 255;
    const b = parseInt(hex.slice(5, 7), 16) / 255;
    const lin = (c) => (c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4));
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
  }

  // Bidirectional contrast guard:
  // 1. Bright `primary` bg + light text (e.g. Teams notification toasts) -> swap bg to `primary_container`.
  // 2. Dark `primary_container` bg + dark text/icon (e.g. OWA Fluent v8 `Ingressar` button or
  //    checkboxes where dark text/checkmark expects a light bg) -> swap fg/icon to `on_primary_container`.
  function guardContrastInRoot(root) {
    if (!root || !document.documentElement) return;
    const rootStyle = getComputedStyle(document.documentElement);
    const accentParsed = parseColor(rootStyle.getPropertyValue("--teams-matugen-accent").trim());
    const containerParsed = parseColor(
      rootStyle.getPropertyValue("--teams-matugen-accent-container").trim()
    );

    const accentIsLight = Boolean(accentParsed && hexLuminance(accentParsed.hex) >= 0.35);
    const containerIsDark = Boolean(containerParsed && hexLuminance(containerParsed.hex) < 0.25);
    if (!accentIsLight && !containerIsDark) return;

    const nodes = [];
    if (root.nodeType === Node.ELEMENT_NODE) nodes.push(root);
    if (root.querySelectorAll) {
      for (const el of root.querySelectorAll(
        "div, section, aside, button, span, label, a, [role='alert'], [role='status'], [role='dialog'], [role='checkbox']"
      )) {
        nodes.push(el);
      }
    }

    for (const el of nodes) {
      if (isSmallAccentBox(el)) continue;
      const cs = getComputedStyle(el);
      const bg = parseColor(cs.backgroundColor);
      if (!bg) continue;

      if (accentIsLight && bg.hex === accentParsed.hex) {
        let fg = parseColor(cs.color);
        if (!fg || hexLuminance(fg.hex) < 0.45) {
          const textChild = el.querySelector("span, p, a, div, h1, h2, h3, h4, button");
          if (textChild) {
            fg = parseColor(getComputedStyle(textChild).color);
          }
        }
        if (fg && hexLuminance(fg.hex) >= 0.45) {
          el.style.setProperty("background-color", "var(--teams-matugen-accent-container)", "important");
        }
      } else if (containerIsDark && bg.hex === containerParsed.hex) {
        const fg = parseColor(cs.color);
        if (fg && hexLuminance(fg.hex) < 0.3) {
          el.style.setProperty("color", "var(--teams-matugen-on-accent-container)", "important");
        }
        for (const child of el.querySelectorAll("span, i, svg, path, div, p, label")) {
          const ccs = getComputedStyle(child);
          const cfg = parseColor(ccs.color);
          if (cfg && hexLuminance(cfg.hex) < 0.3) {
            child.style.setProperty("color", "var(--teams-matugen-on-accent-container)", "important");
          }
          const cfill = parseColor(ccs.fill);
          if (cfill && hexLuminance(cfill.hex) < 0.3) {
            child.style.setProperty("fill", "var(--teams-matugen-on-accent-container)", "important");
          }
          const cstroke = parseColor(ccs.stroke);
          if (cstroke && hexLuminance(cstroke.hex) < 0.3) {
            child.style.setProperty("stroke", "var(--teams-matugen-on-accent-container)", "important");
          }
        }
      }
    }
  }

  // Catch inline styles (e.g. Outlook Calendar event cards, checkboxes) and
  // cross-origin CDN styles (e.g. #292929 working-hour grid cells / hour column).
  function remapDomColors() {
    if (!document.body) return;

    // 1. Inline styles on any element (fast: only touches nodes with [style])
    const styledNodes = document.querySelectorAll("[style]");
    for (const el of styledNodes) {
      const st = el.style;
      let smallAccent = null;
      for (let i = 0; i < st.length; i++) {
        const prop = st[i];
        const raw = st.getPropertyValue(prop);
        if (!raw || raw.includes("var(--teams-matugen")) continue;

        if (prop === "background-image") {
          const grad = remapGradientString(raw);
          if (grad) st.setProperty(prop, grad, "important");
          continue;
        }

        let lookupMap = null;
        if (prop.startsWith("--")) {
          if (
            /color|bg|background|surface|brand|theme|neutral|accent|calendar|event|border/i.test(prop) &&
            !/status|presence|green|yellow|red|danger|error/i.test(prop)
          ) {
            const isFgOrStroke =
              /foreground|text|link|stroke|border|icon|outline/i.test(prop) &&
              !/background|bg|surface/i.test(prop);
            lookupMap = isFgOrStroke ? ALL_BG_MAP : ALL_SURFACE_BG_MAP;
          }
        } else if (prop === "background-color" || prop === "background") {
          if (smallAccent === null) smallAccent = isSmallAccentBox(el);
          lookupMap = smallAccent ? ALL_BG_MAP : ALL_SURFACE_BG_MAP;
        } else if (
          prop === "color" ||
          prop === "border-color" ||
          prop === "border-left-color" ||
          prop === "border-top-color" ||
          prop === "border-right-color" ||
          prop === "border-bottom-color" ||
          prop === "fill" ||
          prop === "stroke"
        ) {
          lookupMap = BRAND_COLOR_MAP;
        }

        if (!lookupMap) continue;
        const mapped = mapColorValue(raw, lookupMap);
        if (mapped) {
          st.setProperty(prop, mapped, "important");
        }
      }
    }

    // 2. Inside the embedded Outlook Calendar iframe, cross-origin stylesheets
    //    (res.cdn.office.net) block sheet.cssRules, so inspect computed colors
    //    for unthemed neutral grid cells (#292929) and indigo event cards/borders.
    if (isEmbeddedOutlook) {
      const candidates = document.body.querySelectorAll("div, button, span, section, header, aside, td, th");
      for (const el of candidates) {
        const cs = getComputedStyle(el);

        if (!el.style.getPropertyValue("background-color").includes("var(--teams-matugen")) {
          const brandMap = isSmallAccentBox(el) ? BRAND_COLOR_MAP : BRAND_SURFACE_MAP;
          const bgMapped =
            mapColorValue(cs.backgroundColor, NEUTRAL_BG_MAP) ||
            mapColorValue(cs.backgroundColor, brandMap);
          if (bgMapped) {
            el.style.setProperty("background-color", bgMapped, "important");
          }
        }

        if (cs.backgroundImage && cs.backgroundImage.includes("gradient")) {
          const grad = remapGradientString(cs.backgroundImage);
          if (grad) {
            el.style.setProperty("background-image", grad, "important");
          }
        }

        for (const bprop of [
          ["borderLeftColor", "border-left-color"],
          ["borderTopColor", "border-top-color"],
          ["borderRightColor", "border-right-color"],
          ["borderBottomColor", "border-bottom-color"],
        ]) {
          const [camel, kebab] = bprop;
          if (el.style.getPropertyValue(kebab).includes("var(--teams-matugen")) continue;
          const bMapped = mapColorValue(cs[camel], BRAND_COLOR_MAP);
          if (bMapped) {
            el.style.setProperty(kebab, bMapped, "important");
          }
        }
      }
    }

    guardContrastInRoot(document.body);
  }

  function scheduleAutoScan() {
    if (autoScanScheduled) return;
    autoScanScheduled = true;
    setTimeout(() => {
      autoScanScheduled = false;
      syncAutoTokenOverrides();
      updateThemeColorMeta();
    }, 250);
  }

  function scheduleDomScan() {
    if (domScanScheduled) return;
    domScanScheduled = true;
    setTimeout(() => {
      domScanScheduled = false;
      remapDomColors();
    }, 300);
  }

  async function refreshTheme() {
    if (!chrome?.runtime?.id) {
      if (timerId !== null) {
        clearInterval(timerId);
        timerId = null;
      }
      return;
    }
    if (refreshing) return;
    refreshing = true;

    try {
      // Cache-busting query string bypasses Blink's per-document cache for
      // chrome-extension:// URLs (where { cache: "no-store" } alone can stay stale).
      const url = `${chrome.runtime.getURL("theme.css")}?t=${Date.now()}`;
      const response = await fetch(url, { cache: "no-store" });
      if (!response.ok) return;
      const css = await response.text();
      if (css !== lastCss) {
        lastCss = css;
        ensureStyleElement(STYLE_ID).textContent = css;
        keepStylesLast();
        updateThemeColorMeta();
        scheduleDomScan();
      }
    } catch {
      // Ignore transient errors while theme.css is being rewritten or extension reloads.
    } finally {
      refreshing = false;
    }
  }

  refreshTheme();

  function setupObservers() {
    if (document.head) {
      const headObserver = new MutationObserver((mutations) => {
        for (const m of mutations) {
          for (const node of m.addedNodes) {
            if (
              node.nodeType === Node.ELEMENT_NODE &&
              (node.tagName === "STYLE" || node.tagName === "LINK") &&
              node.id !== STYLE_ID &&
              node.id !== AUTO_STYLE_ID
            ) {
              scheduleAutoScan();
              return;
            }
          }
        }
      });
      headObserver.observe(document.head, { childList: true });
    }

    if (document.body) {
      const bodyObserver = new MutationObserver((mutations) => {
        const added = [];
        for (const m of mutations) {
          for (const node of m.addedNodes) {
            if (node.nodeType === Node.ELEMENT_NODE) added.push(node);
          }
        }
        if (added.length > 0) {
          requestAnimationFrame(() => {
            for (const node of added) {
              if (node.isConnected) guardContrastInRoot(node);
            }
          });
        }
        scheduleDomScan();
      });
      bodyObserver.observe(document.body, { childList: true, subtree: true });
    }

    scheduleAutoScan();
    scheduleDomScan();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", () => {
      keepStylesLast();
      setupObservers();
      refreshTheme();
    });
  } else {
    keepStylesLast();
    setupObservers();
  }

  window.addEventListener("focus", () => {
    refreshTheme();
    scheduleAutoScan();
    scheduleDomScan();
  });
  document.addEventListener("visibilitychange", () => {
    if (!document.hidden) {
      refreshTheme();
      scheduleAutoScan();
      scheduleDomScan();
    }
  });

  timerId = setInterval(() => {
    if (!document.hidden) refreshTheme();
  }, POLL_MS);
})();
