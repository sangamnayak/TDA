//
//  BREPUBPage.swift
//  TheDApp
//
//  The page the EPUB reader runs in. It loads every chapter of the book one after another into one long
//  page, keeps the book's own style sheets, and takes care of progress, links and coloured bookmarks.
//

import Foundation

nonisolated enum BREPUBPage {
    static let html = #"""
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<style id="br-base">
html{-webkit-text-size-adjust:100%;text-size-adjust:100%}
body{margin:0;background:#fff;color:#111}
#br-book{max-width:46em;margin:0 auto;padding:28px 22px 90px;box-sizing:border-box}
:where(.br-chapter){font-family:Georgia,"Times New Roman",serif;line-height:1.6;overflow-wrap:break-word}
:where(.br-chapter) p{margin:0 0 .75em;text-align:justify;-webkit-hyphens:auto;hyphens:auto}
:where(.br-chapter) h1,:where(.br-chapter) h2{text-align:center}
.br-chapter img,.br-chapter svg,.br-chapter video{max-width:100%;height:auto}
.br-divider{display:flex;align-items:center;gap:14px;margin:72px 0 34px;color:#888}
.br-divider span{flex:1;height:1px;background:currentColor;opacity:.4}
.br-divider i{font-style:normal;font-size:.7em}
.br-ctitle{font-family:Georgia,"Times New Roman",serif;font-weight:700;font-size:1.6em;text-align:center;margin:0 0 1.2em}
mark.br-mark{color:inherit;border-radius:3px}
mark.br-mark[data-color=yellow]{background:rgba(255,214,10,.5)}
mark.br-mark[data-color=green]{background:rgba(52,199,89,.45)}
mark.br-mark[data-color=blue]{background:rgba(10,132,255,.4)}
mark.br-mark[data-color=pink]{background:rgba(255,55,95,.4)}
mark.br-mark[data-color=orange]{background:rgba(255,149,0,.5)}
mark.br-mark[data-color=find]{background:rgba(255,224,0,.75)}
</style>
<style id="br-theme"></style>
</head>
<body>
<main id="br-book"></main>
<script>
(function () {
  var XLINK = 'http://www.w3.org/1999/xlink';
  var BR = { spine: [], sections: [], marks: [], restore: null, jumpMark: null,
             restored: false, restoredAt: 0, report: false, touched: false,
             pending: null, finished: false };
  window.BR = BR;

  function post(o) { try { webkit.messageHandlers.br.postMessage(o); } catch (e) {} }
  function abs(p) { return 'epub://book/' + p.split('/').map(encodeURIComponent).join('/'); }
  function resolvePath(base, href) {
    var h = href, q = h.search(/[#?]/);
    if (q >= 0) h = h.slice(0, q);
    try { h = decodeURIComponent(h); } catch (e) {}
    var parts = h.charAt(0) === '/' ? [] : base.split('/').slice(0, -1);
    h.split('/').forEach(function (seg) {
      if (seg === '.' || seg === '') return;
      if (seg === '..') parts.pop(); else parts.push(seg);
    });
    return parts.join('/');
  }
  function fragOf(href) { var i = href.indexOf('#'); return i >= 0 ? href.slice(i + 1) : ''; }
  function clean(t) { return (t || '').replace(/\s+/g, ' ').trim(); }

  // ---- Appearance -------------------------------------------------------
  window.brSetTheme = function (dark, percent) {
    var css = 'html{-webkit-text-size-adjust:' + percent + '%;text-size-adjust:' + percent + '%}';
    if (dark) {
      css += 'html,body{background:#0b0b0f!important;color:#e6e6e6!important}' +
        '.br-chapter,.br-chapter *:not(img):not(svg):not(mark):not(a){color:#e6e6e6!important;background-color:transparent!important;border-color:#555!important}' +
        '.br-chapter a,.br-chapter a *{color:#8ab4ff!important}.br-chapter img{opacity:.88}.br-divider{color:#aaa}';
    }
    document.getElementById('br-theme').textContent = css;
  };

  // ---- Loading the chapters ----------------------------------------------
  function parse(text) {
    var doc = new DOMParser().parseFromString(text, 'application/xhtml+xml');
    if (doc.getElementsByTagName('parsererror').length) doc = new DOMParser().parseFromString(text, 'text/html');
    return doc;
  }

  function fixLinks(root, path) {
    root.querySelectorAll('[src]').forEach(function (e) {
      var v = e.getAttribute('src');
      e.removeAttribute('srcset');
      if (v && !/^(data:|https?:|blob:)/i.test(v)) e.setAttribute('src', abs(resolvePath(path, v)));
    });
    root.querySelectorAll('image').forEach(function (e) {
      var v = e.getAttributeNS(XLINK, 'href') || e.getAttribute('href');
      if (v && !/^(data:|https?:)/i.test(v)) {
        var u = abs(resolvePath(path, v));
        e.setAttributeNS(XLINK, 'xlink:href', u);
        e.setAttribute('href', u);
      }
    });
    root.querySelectorAll('a[href]').forEach(function (a) {
      var v = a.getAttribute('href');
      if (!v) return;
      if (/^(https?:|mailto:|tel:)/i.test(v)) { a.setAttribute('data-ext', v); }
      else {
        var target = v.charAt(0) === '#' ? path + v : resolvePath(path, v) + (v.indexOf('#') >= 0 ? '#' + fragOf(v) : '');
        a.setAttribute('data-brlink', target);
      }
      a.setAttribute('href', '#');
    });
  }

  async function loadChapter(item, i) {
    var text;
    try {
      var r = await fetch(abs(item.path));
      if (!r.ok) return null;
      text = await r.text();
    } catch (e) { return null; }
    var doc = parse(text);
    var body = doc.body || doc.getElementsByTagName('body')[0];
    if (!body) return null;

    // The book's own style sheets (each one once)
    doc.querySelectorAll('link[rel~="stylesheet"]').forEach(function (l) {
      var href = l.getAttribute('href');
      if (!href) return;
      var p = resolvePath(item.path, href);
      if (BR.cssSeen[p]) return;
      BR.cssSeen[p] = true;
      var link = document.createElement('link');
      link.rel = 'stylesheet';
      link.href = abs(p);
      document.head.appendChild(link);
    });
    doc.querySelectorAll('style').forEach(function (s) { document.head.appendChild(document.importNode(s, true)); });

    var sec = document.createElement('section');
    sec.className = 'br-chapter' + (body.getAttribute('class') ? ' ' + body.getAttribute('class') : '');
    sec.setAttribute('data-index', String(i));
    sec.setAttribute('data-path', item.path);
    var frag = document.createDocumentFragment();
    Array.prototype.slice.call(body.childNodes).forEach(function (n) { frag.appendChild(document.importNode(n, true)); });
    frag.querySelectorAll('script,iframe,object,embed').forEach(function (e) { e.remove(); });
    fixLinks(frag, item.path);
    sec.appendChild(frag);
    return sec;
  }

  window.brStart = async function (o) {
    BR.spine = o.spine; BR.marks = o.marks || []; BR.restore = o.restore; BR.jumpMark = o.jumpMark || null;
    BR.cssSeen = {};
    window.brSetTheme(o.dark, o.percent);
    var book = document.getElementById('br-book');
    var prevText = false, heads = [], firstShown = false;

    for (var i = 0; i < BR.spine.length; i++) {
      var item = BR.spine[i];
      var sec = await loadChapter(item, i);
      if (!sec) continue;

      var h = sec.querySelector('h1,h2,h3');
      var headText = h ? clean(h.textContent) : '';
      var hasText = clean(sec.textContent).length > 20;

      if (hasText && prevText) {
        var div = document.createElement('div');
        div.className = 'br-divider';
        div.innerHTML = '<span></span><i>&#9670;</i><span></span>';
        book.appendChild(div);
        if (!h && item.title) {
          var t = document.createElement('div');
          t.className = 'br-ctitle';
          t.textContent = item.title;
          book.appendChild(t);
        }
      }
      if (hasText) prevText = true;
      if (hasText && !item.title && headText) heads.push({ index: i, title: headText });

      book.appendChild(sec);
      BR.sections.push({ el: sec, index: i });
      BR.marks.filter(function (m) { return m.chapter === i; }).forEach(applyMark);

      if (!firstShown) { firstShown = true; post({ type: 'first' }); }
      tryRestore();
    }
    BR.finished = true;
    tryRestore();
    post({ type: 'ready', heads: heads });
  };

  // ---- Where to start / jumping -----------------------------------------
  function topOf(el) { return el.getBoundingClientRect().top + window.scrollY; }

  function place() {
    var r = BR.restore || { chapter: 0, frac: 0 };
    var s = sectionFor(r.chapter);
    if (!s) return;
    if (BR.jumpMark) {
      var m = document.querySelector('mark.br-mark[data-id="' + BR.jumpMark.id + '"]');
      if (m) { m.scrollIntoView({ block: 'center' }); return; }
    }
    window.scrollTo(0, topOf(s.el) + (r.frac || 0) * s.el.getBoundingClientRect().height);
  }

  function sectionFor(index) {
    for (var i = 0; i < BR.sections.length; i++) if (BR.sections[i].index >= index) return BR.sections[i];
    return BR.sections.length ? BR.sections[BR.sections.length - 1] : null;
  }

  function tryRestore() {
    if (BR.restored) {
      if (BR.pending !== null) {
        var s = BR.sections.filter(function (x) { return x.index === BR.pending; })[0];
        if (s) { window.scrollTo(0, topOf(s.el)); BR.pending = null; }
      }
      return;
    }
    var want = (BR.restore || { chapter: 0 }).chapter;
    var has = BR.sections.some(function (x) { return x.index >= want; });
    if (!has && !BR.finished) return;
    if (!BR.sections.length) return;
    BR.restored = true;
    BR.restoredAt = Date.now();
    place();
    setTimeout(function () { BR.report = true; }, 900);
  }

  window.brGoToChapter = function (index) {
    BR.touched = true;
    BR.report = true;
    var s = BR.sections.filter(function (x) { return x.index === index; })[0];
    if (s) window.scrollTo(0, topOf(s.el)); else BR.pending = index;
  };

  // Pictures above the starting place change its height while they load: keep the place until the reader scrolls.
  document.addEventListener('load', function (e) {
    if (e.target && e.target.tagName && e.target.tagName.toLowerCase() === 'img' &&
        BR.restored && !BR.touched && Date.now() - BR.restoredAt < 4000) place();
  }, true);
  ['touchstart', 'wheel', 'mousedown'].forEach(function (n) {
    window.addEventListener(n, function () { BR.touched = true; }, { passive: true });
  });

  // ---- Progress ----------------------------------------------------------
  function currentPos() {
    if (!BR.sections.length) return null;
    var y = window.scrollY + 10, cur = BR.sections[0];
    for (var i = 0; i < BR.sections.length; i++) {
      if (topOf(BR.sections[i].el) <= y) cur = BR.sections[i]; else break;
    }
    var rect = cur.el.getBoundingClientRect();
    var frac = Math.min(Math.max((y - (rect.top + window.scrollY)) / Math.max(rect.height, 1), 0), 1);
    var n = Math.max(BR.spine.length, 1);
    var progress = Math.min((cur.index + frac) / n, 1);
    if (BR.finished && window.scrollY + window.innerHeight >= document.documentElement.scrollHeight - 4) progress = 1;
    return { chapter: cur.index, frac: frac, progress: progress };
  }
  var ticking = false;
  window.addEventListener('scroll', function () {
    if (!BR.report || ticking) return;
    ticking = true;
    requestAnimationFrame(function () {
      ticking = false;
      var p = currentPos();
      if (p) post({ type: 'progress', chapter: p.chapter, frac: p.frac, progress: p.progress });
    });
  }, { passive: true });

  // ---- Links and taps ----------------------------------------------------
  function goLink(spec) {
    var i = spec.indexOf('#');
    var p = i >= 0 ? spec.slice(0, i) : spec, id = i >= 0 ? spec.slice(i + 1) : '';
    var s = BR.sections.filter(function (x) { return x.el.getAttribute('data-path') === p; })[0];
    if (!s) return;
    BR.touched = true;
    var el = null;
    if (id) { try { el = s.el.querySelector('[id="' + id.replace(/"/g, '\\"') + '"]'); } catch (e) {} }
    window.scrollTo(0, topOf(el || s.el));
  }
  document.addEventListener('click', function (e) {
    var t = e.target;
    var m = t.closest && t.closest('mark.br-mark');
    if (m && window.getSelection().isCollapsed) {
      e.preventDefault();
      post({ type: 'markTap', id: m.getAttribute('data-id') });
      return;
    }
    var a = t.closest && t.closest('a');
    if (!a) return;
    if (a.getAttribute('data-ext')) { e.preventDefault(); post({ type: 'link', url: a.getAttribute('data-ext') }); }
    else if (a.getAttribute('data-brlink')) { e.preventDefault(); goLink(a.getAttribute('data-brlink')); }
    else if (a.getAttribute('href') === '#') { e.preventDefault(); }
  });

  // ---- Coloured bookmarks ------------------------------------------------
  function wrap(node, a, b, m) {
    var n = node;
    if (a > 0) n = n.splitText(a);
    if (b - a < n.nodeValue.length) n.splitText(b - a);
    var mk = document.createElement('mark');
    mk.className = 'br-mark';
    mk.setAttribute('data-id', m.id);
    mk.setAttribute('data-color', m.color);
    n.parentNode.insertBefore(mk, n);
    mk.appendChild(n);
  }
  function applyMark(m) {
    var s = BR.sections.filter(function (x) { return x.index === m.chapter; })[0];
    if (!s) return false;
    var walker = document.createTreeWalker(s.el, NodeFilter.SHOW_TEXT);
    var pos = 0, end = m.start + m.length, todo = [];
    while (walker.nextNode()) {
      var node = walker.currentNode, len = node.nodeValue.length, st = pos, en = pos + len;
      if (en > m.start && st < end) todo.push([node, Math.max(m.start - st, 0), Math.min(end - st, len)]);
      pos = en;
      if (pos >= end) break;
    }
    todo.forEach(function (t) { wrap(t[0], t[1], t[2], m); });
    return true;
  }
  window.brAddMark = function (m) { BR.marks.push(m); applyMark(m); };
  window.brRemoveMark = function (id) {
    document.querySelectorAll('mark.br-mark[data-id="' + id + '"]').forEach(function (m) {
      var p = m.parentNode;
      while (m.firstChild) p.insertBefore(m.firstChild, m);
      p.removeChild(m);
      p.normalize();
    });
    BR.marks = BR.marks.filter(function (x) { return x.id !== id; });
  };
  window.brSearch = function (q, limit) {
    var needle = (q || '').toLowerCase(), out = [];
    if (needle.length < 2) return '[]';
    for (var i = 0; i < BR.sections.length && out.length < limit; i++) {
      var s = BR.sections[i], text = s.el.textContent, low = text.toLowerCase();
      if (low.length !== text.length) low = text;
      var from = 0, per = 0;
      while (out.length < limit) {
        var at = low.indexOf(needle, from);
        if (at < 0) break;
        out.push({ chapter: s.index, start: at, length: needle.length,
                   snippet: clean(text.slice(Math.max(0, at - 45), Math.min(text.length, at + needle.length + 70))) });
        from = at + needle.length;
        if (++per >= 6) break;
      }
    }
    return JSON.stringify(out);
  };
  window.brShowHit = function (chapter, start, length) {
    window.brRemoveMark('__find');
    BR.touched = true; BR.report = true;
    window.brAddMark({ id: '__find', chapter: chapter, start: start, length: length, color: 'find' });
    var el = document.querySelector('mark.br-mark[data-id="__find"]');
    if (el) el.scrollIntoView({ block: 'center' }); else window.brGoToChapter(chapter);
  };
  window.brGoToMark = function (id, chapter) {
    BR.touched = true; BR.report = true;
    var el = document.querySelector('mark.br-mark[data-id="' + id + '"]');
    if (el) el.scrollIntoView({ block: 'center' }); else window.brGoToChapter(chapter);
  };
  window.brClearSelection = function () { var s = window.getSelection(); if (s) s.removeAllRanges(); };
  window.brSelection = function () {
    var sel = window.getSelection();
    if (!sel || !sel.rangeCount || sel.isCollapsed) return null;
    var r = sel.getRangeAt(0);
    var node = r.startContainer, el = node.nodeType === 1 ? node : node.parentElement;
    var sec = el && el.closest('section.br-chapter');
    if (!sec) return null;
    var pre = document.createRange();
    pre.selectNodeContents(sec);
    pre.setEnd(r.startContainer, r.startOffset);
    var start = pre.toString().length, end;
    if (sec.contains(r.endContainer)) {
      var p2 = document.createRange();
      p2.selectNodeContents(sec);
      p2.setEnd(r.endContainer, r.endOffset);
      end = p2.toString().length;
    } else { end = sec.textContent.length; }
    if (end <= start) return null;
    return JSON.stringify({ chapter: parseInt(sec.getAttribute('data-index'), 10), start: start, length: end - start, text: r.toString() });
  };
})();
</script>
</body>
</html>
"""#
}
