(function () {
  "use strict";

  var STORAGE_KEY = "glint-theme";

  function getStoredTheme() {
    try {
      var theme = localStorage.getItem(STORAGE_KEY);
      if (theme === "auto" || theme === "dark" || theme === "light") {
        return theme;
      }
    } catch (e) {
      /* localStorage unavailable */
    }
    return "auto";
  }

  function saveTheme(theme) {
    try {
      localStorage.setItem(STORAGE_KEY, theme);
    } catch (e) {
      /* localStorage unavailable */
    }
  }

  function applyTheme(theme) {
    var root = document.documentElement;
    if (theme === "auto") {
      root.removeAttribute("data-theme");
    } else {
      root.setAttribute("data-theme", theme);
    }
  }

  function updateThemeSegment(theme) {
    document.querySelectorAll(".theme-segment-btn").forEach(function (btn) {
      var active = btn.getAttribute("data-theme-value") === theme;
      btn.classList.toggle("is-active", active);
      btn.setAttribute("aria-pressed", active ? "true" : "false");
    });
  }

  function setTheme(theme) {
    if (theme !== "auto" && theme !== "dark" && theme !== "light") {
      return;
    }
    saveTheme(theme);
    applyTheme(theme);
    updateThemeSegment(theme);
  }

  function initThemeSegment() {
    var group = document.querySelector(".theme-segment");
    if (!group) {
      return;
    }

    var current = getStoredTheme();
    updateThemeSegment(current);

    group.querySelectorAll(".theme-segment-btn").forEach(function (btn) {
      btn.addEventListener("click", function () {
        setTheme(btn.getAttribute("data-theme-value"));
      });
    });
  }

  function formatAgo(seconds) {
    if (seconds < 5) {
      return "just now";
    }
    if (seconds === 1) {
      return "1 second ago";
    }
    if (seconds < 60) {
      return seconds + " seconds ago";
    }
    if (seconds < 120) {
      return "1 minute ago";
    }
    return Math.floor(seconds / 60) + " minutes ago";
  }

  function initRelativeTime() {
    var refreshNode = document.querySelector(".footer-refresh");
    var updatedNode = document.querySelector(".footer-updated");
    if (!refreshNode) {
      return;
    }
    var renderedAt = parseInt(refreshNode.getAttribute("data-rendered-at"), 10);
    var mode = refreshNode.getAttribute("data-footer-mode") || "static";
    if (!renderedAt) {
      return;
    }

    function tick() {
      var now = Math.floor(Date.now() / 1000);
      var ago = formatAgo(now - renderedAt);
      if (mode === "refresh") {
        if (updatedNode) {
          updatedNode.textContent = "Updated " + ago;
        }
      } else {
        refreshNode.textContent = "Generated " + ago;
      }
    }

    tick();
    setInterval(tick, 1000);
  }

  function initMobileNav() {
    var header = document.querySelector(".site-header");
    var toggle = document.getElementById("nav-toggle");
    var nav = document.getElementById("site-nav");
    if (!header || !toggle || !nav) {
      return;
    }

    function setOpen(open) {
      header.classList.toggle("nav-open", open);
      toggle.setAttribute("aria-expanded", open ? "true" : "false");
      toggle.setAttribute("aria-label", open ? "Close menu" : "Open menu");
    }

    toggle.addEventListener("click", function () {
      setOpen(!header.classList.contains("nav-open"));
    });

    nav.querySelectorAll("a").forEach(function (link) {
      link.addEventListener("click", function () {
        setOpen(false);
      });
    });

    document.addEventListener("keydown", function (event) {
      if (event.key === "Escape") {
        setOpen(false);
      }
    });
  }

  applyTheme(getStoredTheme());
  initThemeSegment();
  initRelativeTime();
  initMobileNav();
})();
