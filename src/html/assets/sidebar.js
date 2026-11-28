/* src/html/assets/sidebar.js
 *
 * The sidebar of the documentation layout lists a chapter's entries, a
 * long list.  When a page loads, scroll the sidebar (not the page) so
 * that the current page's link is in view.  Does nothing without a
 * sidebar; without script the list simply starts at the top.
 */
(function () {
  document.addEventListener("DOMContentLoaded", function () {
    var sidebar = document.querySelector(".sidebar");
    var current = sidebar && sidebar.querySelector("[aria-current='page']");
    if (!current || sidebar.scrollHeight <= sidebar.clientHeight) {
      return;
    }
    var box = sidebar.getBoundingClientRect();
    var item = current.getBoundingClientRect();
    sidebar.scrollTop += item.top - box.top - (sidebar.clientHeight - item.height) / 2;
  });
})();
