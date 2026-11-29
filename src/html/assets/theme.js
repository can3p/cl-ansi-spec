/* src/html/assets/theme.js
 *
 * The theme (docs/site.md, "Index and style").  Without script the
 * stylesheet follows the browser's colour scheme.  This script, loaded
 * before the first paint, applies a stored choice as data-theme on the
 * root element, and makes the theme button work: it flips the scheme in
 * force and stores the choice.  Every access to storage is guarded: it
 * may be blocked or absent.
 */
(function () {
  var root = document.documentElement;

  function stored() {
    try {
      var value = window.localStorage.getItem("theme");
      return value === "dark" || value === "light" ? value : null;
    } catch (error) {
      return null;
    }
  }

  function current() {
    return root.getAttribute("data-theme") ||
      (window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches
        ? "dark" : "light");
  }

  var choice = stored();
  if (choice) {
    root.setAttribute("data-theme", choice);
  }

  document.addEventListener("DOMContentLoaded", function () {
    var button = document.querySelector(".theme-toggle");
    if (!button) {
      return;
    }
    button.hidden = false;
    button.setAttribute("aria-pressed", current() === "dark" ? "true" : "false");
    button.addEventListener("click", function () {
      var next = current() === "dark" ? "light" : "dark";
      root.setAttribute("data-theme", next);
      button.setAttribute("aria-pressed", next === "dark" ? "true" : "false");
      try {
        window.localStorage.setItem("theme", next);
      } catch (error) {
        /* The choice lasts for this page only. */
      }
    });
  });
})();
