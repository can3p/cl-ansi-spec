// src/html/assets/filter.js
//
// Filters an index page by a typed prefix (docs/site.md, "Index and
// style").  The site works without it: the filter's form is hidden until
// this script shows it, and every page loads the script, so it does
// nothing where there is no filter.
(function () {
  "use strict";

  function start() {
    var form = document.querySelector("form.index-filter");
    if (!form) return;
    var input = form.querySelector("input");
    var items = Array.prototype.slice.call(document.querySelectorAll("li.index-term"));
    var empty = null;

    function apply() {
      var prefix = input.value.trim().toLowerCase();
      var shown = 0;
      items.forEach(function (item) {
        var match = (item.getAttribute("data-term") || "").indexOf(prefix) === 0;
        item.hidden = !match;
        if (match) shown += 1;
      });
      if (empty) empty.hidden = shown !== 0;
    }

    form.hidden = false;
    form.addEventListener("submit", function (event) { event.preventDefault(); });
    input.addEventListener("input", apply);

    empty = document.createElement("p");
    empty.className = "index-empty";
    empty.textContent = form.getAttribute("data-empty") || "No entries.";
    empty.hidden = true;
    empty.setAttribute("role", "status");
    form.parentNode.insertBefore(empty, form.nextSibling);
    apply();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", start);
  } else {
    start();
  }
})();
