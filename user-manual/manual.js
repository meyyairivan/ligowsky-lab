// LIGOWSKY LAB user manual: contents highlight, search, theme, figure zoom. No dependencies.
(function () {
  'use strict';

  var root = document.documentElement;
  var body = document.body;
  var chapters = Array.prototype.slice.call(document.querySelectorAll('.chapter'));
  var tocItems = Array.prototype.slice.call(document.querySelectorAll('.toc > li'));
  var tocLinks = tocItems.map(function (li) { return li.querySelector('.toc-link'); });

  // ---- Theme: follows the system until the reader chooses ----
  var themeBtn = document.getElementById('themeBtn');
  function isDark() {
    var t = root.dataset.theme;
    if (t) return t === 'dark';
    return window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
  }
  function paintThemeButton() { themeBtn.textContent = isDark() ? 'Light' : 'Dark'; }
  themeBtn.addEventListener('click', function () {
    var next = isDark() ? 'light' : 'dark';
    root.dataset.theme = next;
    try { localStorage.setItem('manual-theme', next); } catch (e) { /* private mode */ }
    paintThemeButton();
  });
  paintThemeButton();

  document.getElementById('printBtn').addEventListener('click', function () { window.print(); });

  // ---- Contents drawer on narrow screens ----
  var menuBtn = document.getElementById('menuBtn');
  function setNav(open) {
    body.classList.toggle('nav-open', open);
    menuBtn.setAttribute('aria-expanded', String(open));
    menuBtn.setAttribute('aria-label', open ? 'Close contents' : 'Open contents');
  }
  menuBtn.addEventListener('click', function () { setNav(!body.classList.contains('nav-open')); });
  document.getElementById('sidebar').addEventListener('click', function (e) {
    if (e.target.closest('a')) setNav(false);
  });
  document.addEventListener('click', function (e) {
    if (body.classList.contains('nav-open') && !e.target.closest('#sidebar') && !e.target.closest('#menuBtn')) setNav(false);
  });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') setNav(false); });

  // ---- Link icon beside every sub-heading ----
  document.querySelectorAll('.chapter h3[id]').forEach(function (h) {
    var a = document.createElement('a');
    a.className = 'anchor';
    a.href = '#' + h.id;
    a.textContent = '#';
    a.setAttribute('aria-label', 'Link to ' + h.textContent);
    h.appendChild(a);
  });

  // ---- Highlight the chapter being read, reading progress, back to top ----
  var progressBar = document.getElementById('progressBar');
  var toTop = document.getElementById('toTop');
  var ticking = false;
  function onScroll() {
    ticking = false;
    var y = window.scrollY;
    var max = document.documentElement.scrollHeight - window.innerHeight;
    progressBar.style.width = (max > 0 ? Math.min(100, (y / max) * 100) : 0) + '%';
    toTop.hidden = y < 600;
    var current = -1;
    for (var i = 0; i < chapters.length; i++) {
      if (chapters[i].hidden) continue;
      if (chapters[i].getBoundingClientRect().top <= 120) current = i;
    }
    tocItems.forEach(function (li, i) {
      var on = i === current;
      tocLinks[i].classList.toggle('active', on);
      li.classList.toggle('open', on);
      if (on) tocLinks[i].setAttribute('aria-current', 'true'); else tocLinks[i].removeAttribute('aria-current');
    });
  }
  window.addEventListener('scroll', function () {
    if (!ticking) { ticking = true; window.requestAnimationFrame(onScroll); }
  }, { passive: true });
  window.addEventListener('resize', onScroll);
  toTop.addEventListener('click', function () { window.scrollTo({ top: 0 }); });
  onScroll();

  // ---- Search: keeps the chapters that match and marks the words ----
  var search = document.getElementById('search');
  var searchCount = document.getElementById('searchCount');
  var noResults = document.getElementById('noResults');
  var hero = document.querySelector('.hero');

  function clearMarks() {
    document.querySelectorAll('mark.hit').forEach(function (m) {
      var parent = m.parentNode;
      parent.replaceChild(document.createTextNode(m.textContent), m);
      parent.normalize();
    });
  }
  function markIn(el, needle) {
    var walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT, null);
    var nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);
    var hits = 0;
    nodes.forEach(function (node) {
      var text = node.nodeValue;
      var lower = text.toLowerCase();
      var at = lower.indexOf(needle);
      if (at < 0 || node.parentNode.closest('script, style')) return;
      var frag = document.createDocumentFragment();
      var from = 0;
      while (at >= 0) {
        frag.appendChild(document.createTextNode(text.slice(from, at)));
        var m = document.createElement('mark');
        m.className = 'hit';
        m.textContent = text.slice(at, at + needle.length);
        frag.appendChild(m);
        hits++;
        from = at + needle.length;
        at = lower.indexOf(needle, from);
      }
      frag.appendChild(document.createTextNode(text.slice(from)));
      node.parentNode.replaceChild(frag, node);
    });
    return hits;
  }
  function runSearch() {
    var q = search.value.trim().toLowerCase();
    clearMarks();
    var total = 0, shown = 0;
    chapters.forEach(function (ch, i) {
      var match = q.length < 2 || ch.textContent.toLowerCase().indexOf(q) >= 0;
      ch.hidden = !match;
      tocItems[i].classList.toggle('hidden', !match);
      if (match) { shown++; if (q.length >= 2) total += markIn(ch, q); }
    });
    var searching = q.length >= 2;
    hero.hidden = searching;
    noResults.hidden = !(searching && shown === 0);
    searchCount.textContent = searching ? (total + (total === 1 ? ' match' : ' matches')) : '';
    onScroll();
  }
  var searchTimer;
  search.addEventListener('input', function () {
    clearTimeout(searchTimer);
    searchTimer = setTimeout(runSearch, 120);
  });
  document.addEventListener('keydown', function (e) {
    var typing = /^(INPUT|TEXTAREA)$/.test(document.activeElement.tagName);
    if (e.key === '/' && !typing) { e.preventDefault(); search.focus(); }
    if (e.key === 'Escape' && document.activeElement === search) { search.value = ''; runSearch(); search.blur(); }
  });

  // ---- Figures open large ----
  var lightbox = document.getElementById('lightbox');
  var lightboxImg = document.getElementById('lightboxImg');
  var lightboxCap = document.getElementById('lightboxCap');
  document.querySelectorAll('.figjam .zoom').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var img = btn.querySelector('img');
      lightboxImg.src = img.src;
      lightboxImg.alt = img.alt;
      lightboxCap.textContent = img.alt;
      if (lightbox.showModal) lightbox.showModal(); else window.open(img.src, '_blank');
    });
  });
  document.getElementById('lightboxClose').addEventListener('click', function () { lightbox.close(); });
  lightbox.addEventListener('click', function (e) { if (e.target === lightbox) lightbox.close(); });
})();
