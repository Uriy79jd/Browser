import WebKit

/// The little JavaScript the app adds to pages. It runs in a world of its own, where pages can't see it.
enum Scripts {
    static let world = WKContentWorld.world(name: "deckle")

    /// Says when a page is ready, where its icons are, and which requests were stopped.
    static let watch = """
    (() => {
      const send = (m) => { try { window.webkit.messageHandlers.deckle.postMessage(m); } catch (e) {} };
      const stopped = new Set(); let timer = 0;
      document.addEventListener('error', (e) => {
        const t = e.target, u = t && (t.src || t.href);
        if (typeof u !== 'string' || !u.startsWith('http')) return;
        try { stopped.add(new URL(u).hostname); } catch (x) { return; }
        clearTimeout(timer); timer = setTimeout(() => { send({ kind: 'stopped', hosts: [...stopped] }); stopped.clear(); }, 350);
      }, true);
      if (window !== window.top) return;
      const icons = () => [...document.querySelectorAll('link[rel~="apple-touch-icon"],link[rel="apple-touch-icon-precomposed"],link[rel~="icon"]')]
        .map(l => ({ h: l.href, s: l.rel.includes('apple') ? 180 : /svg/.test(l.type + l.href) ? 1 : parseInt((l.sizes && l.sizes.value) || '16') || 16 }))
        .sort((a, b) => b.s - a.s).map(x => x.h).slice(0, 4);
      const ready = () => send({ kind: 'ready', icons: icons() });
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', ready); else ready();
    })();
    """

    /// Tells pages not to sell or share anything, for sites that only look in the page.
    static let signal = "try { Object.defineProperty(Navigator.prototype, 'globalPrivacyControl', { get: () => true, configurable: true }); } catch (e) {}"

    /// Steps past video adverts.
    static let videos = """
    (() => {
      if (!/(^|\\.)youtube\\.com$/.test(location.hostname)) return;
      setInterval(() => {
        const p = document.querySelector('.ad-showing, .ad-interrupting');
        if (p) { const v = p.querySelector('video'); if (v && isFinite(v.duration) && v.duration > 0) { v.muted = true; v.currentTime = v.duration; } }
        document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button')?.click();
      }, 400);
    })();
    """

    /// Many sites lock scrolling while their cookie notice is up. With the notice gone, the page has to move again.
    static let unlock = """
    (() => {
      const free = () => {
        const seen = document.querySelector('#onetrust-consent-sdk,#CybotCookiebotDialog,.fc-consent-root,.qc-cmp2-container,#didomi-host,[id^="sp_message_container"],#usercentrics-root,.cmpbox,#cmpbox,.osano-cm-window,.truste_box_overlay');
        if (!seen) return;
        for (const e of [document.documentElement, document.body]) { if (!e) continue; const s = getComputedStyle(e); if (s.overflowY === 'hidden' || s.position === 'fixed') { e.style.setProperty('overflow', 'auto', 'important'); if (s.position === 'fixed') e.style.setProperty('position', 'static', 'important'); } }
      };
      [900, 2200, 4500].forEach(t => setTimeout(free, t));
    })();
    """

    static let dark = """
    (() => {
      if (document.getElementById('deckle-dark')) return;
      const lum = (c) => { const m = (c || '').match(/[\\d.]+/g); if (!m || (m.length > 3 && +m[3] < 0.1)) return null; return (0.3 * m[0] + 0.59 * m[1] + 0.11 * m[2]) / 255; };
      const add = () => {
        const v = (document.body ? lum(getComputedStyle(document.body).backgroundColor) : null) ?? lum(getComputedStyle(document.documentElement).backgroundColor) ?? 1;
        if (v < 0.4) return;
        const s = document.createElement('style'); s.id = 'deckle-dark';
        s.textContent = 'html{filter:invert(0.92) hue-rotate(180deg);background:#fff!important}img,video,picture,canvas,iframe,embed,object,svg image,[style*="background-image"]{filter:invert(1) hue-rotate(180deg)}';
        document.documentElement.appendChild(s);
      };
      if (document.body) add(); else document.addEventListener('DOMContentLoaded', add);
    })();
    """

    /// Finds the main text of a page and returns it as blocks.
    static let read = """
    (() => {
      const bad = /(^|\\b|_|-)(nav|menu|footer|sidebar|comment|share|social|promo|advert|ads?|related|recommend|newsletter|subscribe|cookie|consent|banner|popup|modal|breadcrumb|toolbar|hatnote|navbox|infobox|reflist|reference|mw-editsection|noprint|sitenotice|centralnotice|fundraising|frb)(\\b|_|-|s$|$)/i;
      const skip = new Set(['SCRIPT','STYLE','NOSCRIPT','NAV','FOOTER','ASIDE','FORM','BUTTON','SELECT','IFRAME','SVG','TEMPLATE','DIALOG','MATH']);
      const gone = (e) => { if (e.hidden === 'until-found' || e.classList?.contains('collapsible-block')) return false; const s = getComputedStyle(e); return s.display === 'none' || s.visibility === 'hidden'; };
      const words = (e) => { const c = e.cloneNode(true); c.querySelectorAll('script,style,sup.reference,.mw-editsection,button,svg').forEach(x => x.remove()); return (c.textContent || '').replace(/\\[\\d+\\]/g, '').replace(/\\s+/g, ' ').trim(); };
      const score = new Map();
      document.querySelectorAll('p,li,pre,blockquote').forEach(p => {
        const n = (p.textContent || '').trim().length; if (n < 40 || p.closest('nav,footer,aside,form')) return;
        let e = p.parentElement, k = 1;
        for (let i = 0; i < 4 && e; i++, e = e.parentElement, k *= 0.6) score.set(e, (score.get(e) || 0) + (Math.min(n, 600) + 20) * k * (bad.test(e.className + ' ' + e.id) ? 0.2 : 1) * (p.tagName === 'LI' ? 0.4 : 1));
      });
      let root = document.querySelector('article') || document.querySelector('[role=main]') || document.querySelector('main'), best = 0, pick = null;
      score.forEach((v, e) => { if (v > best) { best = v; pick = e; } });
      if (!root || (root.textContent || '').trim().length < 400) root = pick || document.body;
      const out = [], seen = new Set();
      const push = (b) => { if (b.t !== 'img') { if (!b.s || seen.has(b.s)) return; seen.add(b.s); } out.push(b); };
      const walk = (e) => {
        for (const c of e.children) {
          if (out.length > 500) return;
          const t = c.tagName;
          if (skip.has(t.toUpperCase()) || bad.test((typeof c.className === 'string' ? c.className : '') + ' ' + c.id) || gone(c)) continue;
          if (/^H[1-6]$/.test(t)) push({ t: 'h', s: words(c), n: +t[1] });
          else if (t === 'P') { const i = c.querySelector('img'); if (i && words(c).length < 3) walk(c); else push({ t: 'p', s: words(c) }); }
          else if (t === 'LI') push({ t: 'li', s: words(c) });
          else if (t === 'BLOCKQUOTE') push({ t: 'q', s: words(c) });
          else if (t === 'PRE') push({ t: 'pre', s: (c.textContent || '').trimEnd() });
          else if (t === 'IMG') { const u = c.currentSrc || c.src, w = c.naturalWidth || c.width; if (u && u.startsWith('http') && w > 200) push({ t: 'img', s: c.alt || '', u }); }
          else if (t === 'FIGCAPTION') push({ t: 'cap', s: words(c) });
          else if (t === 'TABLE') continue;
          else if (!c.children.length) { const s = words(c); if (s.length > 60) push({ t: 'p', s }); }
          else if (t === 'DIV' && !c.querySelector('p,div,li,h2,h3,img,table,section') && words(c).length > 60) push({ t: 'p', s: words(c) });
          else walk(c);
        }
      };
      walk(root);
      const meta = (n) => document.querySelector(`meta[property="${n}"],meta[name="${n}"]`)?.content || '';
      return JSON.stringify({ title: meta('og:title') || document.title || '', by: meta('author') || document.querySelector('[rel=author],.byline,.author')?.textContent?.trim().slice(0, 80) || '', site: meta('og:site_name') || location.hostname.replace(/^www\\./, ''), lang: document.documentElement.lang || '', image: meta('og:image'), blocks: out });
    })()
    """

    /// Gathers the words on a page for translating, and puts the new ones back in the same places.
    static let gather = """
    (() => {
      const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, { acceptNode: n => {
        const p = n.parentElement; if (!p || ['SCRIPT','STYLE','NOSCRIPT','CODE','PRE','TEXTAREA'].includes(p.tagName)) return NodeFilter.FILTER_REJECT;
        return /\\p{L}{2,}/u.test(n.nodeValue) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP; } });
      window.deckleWords = []; const out = [];
      while (w.nextNode() && out.length < 1500) { window.deckleWords.push({ n: w.currentNode, s: w.currentNode.nodeValue }); out.push(w.currentNode.nodeValue.trim()); }
      return out;
    })()
    """
    static let replace = """
    for (const [i, s] of Object.entries(words)) { const k = (window.deckleWords || [])[+i]; if (!k || !k.n) continue; const m = k.s.match(/^(\\s*)[\\s\\S]*?(\\s*)$/); k.n.nodeValue = m[1] + s + m[2]; }
    """
    static let restore = "(window.deckleWords || []).forEach(k => { k.n.nodeValue = k.s; })"
}
