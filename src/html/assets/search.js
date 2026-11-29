/* src/html/assets/search.js
 *
 * Symbol search (docs/site.md, "Search").  A palette over search.json, the
 * records the site build writes at the site's root: [type, name, tag,
 * chapter index, url], type 0 symbol, 1 glossary term, 2 section, 3 index
 * term, `c` the chapter labels.  Opened by Ctrl/Cmd+K, by "/" outside a
 * field and by a.search-open (which, without script, links to the index
 * page).  `?q=NAME` on any page jumps to the one symbol of that name, else
 * opens the palette filled in.  search.json is fetched on first use; the
 * site root is the parent of the directory this script is served from, so
 * a site served from a subpath works.  Without HTTP (file://) the fetch
 * fails and the palette says so.
 */
(function () {
  "use strict";

  var LIMIT = 50;
  var TABS = [
    { id: "all", label: "All", types: [0, 1, 2, 3] },
    { id: "symbols", label: "Symbols", types: [0] },
    { id: "glossary", label: "Glossary", types: [1] },
    { id: "sections", label: "Sections", types: [2] },
    { id: "index", label: "Index", types: [3] }
  ];
  var GROUPS = ["Symbols", "Glossary", "Sections", "Index terms"];
  var TEXTS = {
    placeholder: "Symbol, glossary term or section…",
    label: "Search the standard",
    loading: "Loading the index…",
    failed: "The search index could not be loaded. Search needs the site served over HTTP; the index pages work without it.",
    none: "No match.",
    hint: "Type a name to search.",
    count: " results"
  };

  var script = document.currentScript || document.querySelector("script[src$='assets/search.js']");
  var root = script ? new URL("../", script.src) : new URL("./", location.href);

  var records = null;     // prepared records, once loaded
  var chapters = [];
  var loading = null;     // the promise of the load
  var ui = null;          // the palette's elements, once built
  var tab = TABS[0];
  var shown = [];         // the results on display, in order
  var active = -1;

  function slug(text) {
    return text.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
  }

  function load() {
    if (!loading) {
      loading = fetch(new URL("search.json", root)).then(function (response) {
        if (!response.ok) { throw new Error(response.status); }
        return response.json();
      }).then(function (data) {
        chapters = data.c;
        records = data.r.map(function (r) {
          return { type: r[0], name: r[1], lower: r[1].toLowerCase(), tag: r[2],
                   chapter: r[3] < 0 ? "" : chapters[r[3]], url: r[4] };
        });
        return records;
      });
      loading.catch(function () { loading = null; });
    }
    return loading;
  }

  /* Ranks: 0 exact, 1 prefix, 2 a word's prefix (words split on - space , *),
     3 substring; -1 no match.  `at` is where the match starts. */
  function rank(record, query) {
    var name = record.lower;
    if (name === query) { return { rank: 0, at: 0 }; }
    if (name.indexOf(query) === 0) { return { rank: 1, at: 0 }; }
    var wordStart = /[-\s,*]+/g, m;
    while ((m = wordStart.exec(name)) !== null) {
      var at = m.index + m[0].length;
      if (name.indexOf(query, at) === at) { return { rank: 2, at: at }; }
    }
    var inside = name.indexOf(query);
    return inside >= 0 ? { rank: 3, at: inside } : null;
  }

  function search(query, types) {
    query = query.trim().toLowerCase();
    if (!query || !records) { return []; }
    var found = [];
    for (var i = 0; i < records.length; i++) {
      var record = records[i];
      if (types.indexOf(record.type) < 0) { continue; }
      var match = rank(record, query);
      if (match) { found.push({ record: record, rank: match.rank, at: match.at, length: query.length }); }
    }
    found.sort(function (a, b) {
      return a.rank - b.rank || a.record.type - b.record.type ||
             a.record.name.length - b.record.name.length ||
             (a.record.lower < b.record.lower ? -1 : a.record.lower > b.record.lower ? 1 : 0);
    });
    return found.slice(0, LIMIT);
  }

  function resolve(url) {
    return new URL(url, root).href;
  }

  /* ----- the palette ----- */

  function element(tag, className, text) {
    var e = document.createElement(tag);
    if (className) { e.className = className; }
    if (text !== undefined) { e.textContent = text; }
    return e;
  }

  function build() {
    var dialog = element("dialog", "search-dialog");
    dialog.setAttribute("aria-label", TEXTS.label);

    var bar = element("div", "search-bar");
    var input = element("input", "search-input");
    input.type = "search";
    input.setAttribute("role", "combobox");
    input.setAttribute("aria-label", TEXTS.label);
    input.setAttribute("aria-controls", "search-results");
    input.setAttribute("aria-expanded", "false");
    input.setAttribute("aria-autocomplete", "list");
    input.autocomplete = "off";
    input.spellcheck = false;
    input.placeholder = TEXTS.placeholder;
    bar.appendChild(input);
    bar.appendChild(element("kbd", "search-key", "esc"));

    var tablist = element("div", "search-tabs");
    tablist.setAttribute("role", "group");
    tablist.setAttribute("aria-label", "Kind of result");
    var tabButtons = TABS.map(function (t) {
      var b = element("button", "search-tab", t.label);
      b.type = "button";
      b.addEventListener("click", function () { selectTab(t); input.focus(); });
      tablist.appendChild(b);
      return b;
    });

    var status = element("div", "search-status");
    status.setAttribute("role", "status");
    var results = element("div", "search-results");
    results.id = "search-results";
    results.setAttribute("role", "listbox");
    results.setAttribute("aria-label", TEXTS.label);

    var footer = element("div", "search-footer");
    footer.appendChild(hint(["↑", "↓"], "move"));
    footer.appendChild(hint(["↵"], "open"));
    footer.appendChild(hint(["/"], "opens this anywhere"));

    [bar, tablist, status, results, footer].forEach(function (e) { dialog.appendChild(e); });
    document.body.appendChild(dialog);

    dialog.addEventListener("click", function (event) {
      if (event.target === dialog) { dialog.close(); }
    });
    // The browser closes a modal dialog on Esc only after a user gesture; a
    // palette opened by ?q= has had none.
    dialog.addEventListener("keydown", function (event) {
      if (event.key === "Escape") { event.preventDefault(); dialog.close(); }
    });
    dialog.addEventListener("close", function () { input.setAttribute("aria-expanded", "false"); });
    input.addEventListener("input", refresh);
    input.addEventListener("keydown", keydown);
    results.addEventListener("click", function (event) {
      if (event.target.closest("a")) { dialog.close(); }
    });
    results.addEventListener("mousemove", function (event) {
      var option = event.target.closest("[role=option]");
      if (option) { setActive(shown.indexOf(option)); }
    });

    ui = { dialog: dialog, input: input, tabButtons: tabButtons, status: status, results: results };
    selectTab(TABS[0]);
  }

  function hint(keys, text) {
    var span = element("span");
    keys.forEach(function (k) { span.appendChild(element("kbd", "search-key", k)); span.appendChild(document.createTextNode(" ")); });
    span.appendChild(document.createTextNode(text));
    return span;
  }

  function selectTab(t) {
    tab = t;
    ui.tabButtons.forEach(function (b, i) {
      b.setAttribute("aria-pressed", TABS[i] === t ? "true" : "false");
    });
    refresh();
  }

  function setActive(index) {
    if (index === active) { return; }
    if (shown[active]) { shown[active].removeAttribute("aria-selected"); }
    active = index;
    var option = shown[active];
    if (option) {
      option.setAttribute("aria-selected", "true");
      ui.input.setAttribute("aria-activedescendant", option.id);
      option.scrollIntoView({ block: "nearest" });
    } else {
      ui.input.removeAttribute("aria-activedescendant");
    }
  }

  function showMessage(text) {
    ui.results.textContent = "";
    shown = [];
    active = -1;
    ui.input.removeAttribute("aria-activedescendant");
    ui.input.setAttribute("aria-expanded", "false");
    ui.status.textContent = text;
    ui.results.hidden = !text;
  }

  function nameNode(match) {
    var span = element("span", "search-name");
    var name = match.record.name, at = match.at, end = at + match.length;
    span.appendChild(document.createTextNode(name.slice(0, at)));
    span.appendChild(element("mark", "", name.slice(at, end)));
    span.appendChild(document.createTextNode(name.slice(end)));
    return span;
  }

  function option(match, n) {
    var record = match.record;
    var a = element("a", "search-option");
    a.id = "search-option-" + n;
    a.href = resolve(record.url);
    a.setAttribute("role", "option");
    a.tabIndex = -1;
    a.appendChild(nameNode(match));
    if (record.type === 0 && record.tag) {
      a.appendChild(element("span", "kind-badge kind-" + slug(record.tag), record.tag));
    } else if (record.type === 2 && record.tag) {
      a.appendChild(element("span", "search-number", record.tag));
    }
    a.appendChild(element("span", "search-where", record.chapter));
    return a;
  }

  function refresh() {
    if (!ui) { return; }
    var query = ui.input.value;
    if (loading && !records) { showMessage(TEXTS.loading); return; }
    if (!records) { return; }
    if (!query.trim()) { showMessage(TEXTS.hint); return; }
    var found = search(query, tab.types);
    if (!found.length) { showMessage(TEXTS.none); return; }
    ui.results.textContent = "";
    ui.results.hidden = false;
    shown = [];
    GROUPS.forEach(function (title, type) {
      var rows = found.filter(function (m) { return m.record.type === type; });
      if (!rows.length) { return; }
      var group = element("div", "search-group");
      group.setAttribute("role", "group");
      var heading = element("div", "search-group-title", title);
      heading.id = "search-group-" + type;
      group.setAttribute("aria-labelledby", heading.id);
      group.appendChild(heading);
      rows.forEach(function (match) {
        var o = option(match, shown.length);
        shown.push(o);
        group.appendChild(o);
      });
      ui.results.appendChild(group);
    });
    ui.status.textContent = found.length + TEXTS.count;
    ui.input.setAttribute("aria-expanded", "true");
    active = -1;
    setActive(0);
    ui.results.scrollTop = 0;
  }

  function keydown(event) {
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      if (!shown.length) { return; }
      var step = event.key === "ArrowDown" ? 1 : -1;
      setActive((active + step + shown.length) % shown.length);
    } else if (event.key === "Enter" && shown[active]) {
      event.preventDefault();
      var href = shown[active].href;
      ui.dialog.close();
      location.assign(href);
    }
  }

  function open(query) {
    if (!ui) { build(); }
    if (!ui.dialog.open) { ui.dialog.showModal(); }
    if (typeof query === "string") { ui.input.value = query; }
    ui.input.focus();
    ui.input.select();
    if (records) {
      refresh();
    } else {
      showMessage(TEXTS.loading);
      load().then(refresh, function () { showMessage(TEXTS.failed); });
    }
  }

  function typing(target) {
    return target && (/^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName) || target.isContentEditable);
  }

  document.addEventListener("keydown", function (event) {
    if (event.defaultPrevented) { return; }
    var key = event.key.toLowerCase();
    if ((event.metaKey || event.ctrlKey) && !event.altKey && key === "k") {
      event.preventDefault();
      if (ui && ui.dialog.open) { ui.dialog.close(); } else { open(); }
    } else if (key === "/" && !event.metaKey && !event.ctrlKey && !event.altKey &&
               !typing(event.target) && !(ui && ui.dialog.open)) {
      event.preventDefault();
      open();
    }
  });

  function intercept() {
    var isMac = /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent);
    Array.prototype.forEach.call(document.querySelectorAll("a.search-open"), function (link) {
      link.addEventListener("click", function (event) {
        if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) { return; }
        event.preventDefault();
        open();
      });
      var kbd = link.querySelector("kbd");
      if (kbd && !isMac) { kbd.textContent = "Ctrl K"; }
    });
  }

  /* ?q=NAME: the one symbol of that name is opened, else the palette. */
  function lookup() {
    var query = new URLSearchParams(location.search).get("q");
    if (!query || !query.trim()) { return; }
    load().then(function (all) {
      var wanted = query.trim().toLowerCase();
      var hits = all.filter(function (r) { return r.type === 0 && r.lower === wanted; });
      if (hits.length === 1) {
        location.replace(resolve(hits[0].url));
      } else {
        open(query.trim());
      }
    }, function () {
      open(query.trim());
    });
  }

  intercept();
  lookup();
})();
