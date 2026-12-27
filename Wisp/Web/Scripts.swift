import WebKit

/// The JavaScript Wisp adds to pages. It runs in its own world, where pages cannot see it.
enum Scripts {
    static let world = WKContentWorld.world(name: "wisp")

    /// Tells the app when a page is ready, where its icon is, and which requests were stopped.
    static let watcher = """
    (() => {
      const send = (m) => { try { window.webkit.messageHandlers.wisp.postMessage(m); } catch (e) {} };
      const top = window === window.top;
      const hosts = new Set(); let timer = 0;
      document.addEventListener('error', (e) => {
        const t = e.target; const u = t && (t.src || t.href);
        if (!u || typeof u !== 'string' || !u.startsWith('http')) return;
        try { hosts.add(new URL(u).hostname); } catch (e) { return; }
        clearTimeout(timer); timer = setTimeout(() => { send({ kind: 'failed', hosts: [...hosts] }); hosts.clear(); }, 400);
      }, true);
      const on = new Set();
      const media = () => { for (const v of [...on]) if (!v.isConnected && v.paused) on.delete(v); send({ kind: 'media', on: on.size > 0 }); };
      for (const n of ['playing', 'pause', 'ended', 'emptied']) document.addEventListener(n, (e) => { const v = e.target; if (!v || v.paused === undefined) return; if (n === 'playing' && !v.muted) on.add(v); else on.delete(v); media(); }, true);
      if (!top) { const say = () => send({ kind: 'frame', area: innerWidth * innerHeight }); addEventListener('load', () => { say(); setTimeout(say, 2500); }); return; }
      const icons = () => [...document.querySelectorAll('link[rel~="apple-touch-icon"],link[rel="apple-touch-icon-precomposed"],link[rel~="icon"]')]
        .map(l => ({ h: l.href, s: (l.rel.includes('apple') ? 180 : parseInt((l.sizes && l.sizes.value) || '16') || 16) }))
        .sort((a, b) => b.s - a.s).map(x => x.h).slice(0, 4);
      const ready = () => send({ kind: 'ready', icons: icons() });
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', ready); else ready();
    })();
    """

    /// Steps past video adverts when the player offers it.
    static let videos = """
    (() => {
      if (!/(^|\\.)youtube\\.com$/.test(location.hostname)) return;
      const go = () => {
        const p = document.querySelector('.ad-showing, .ad-interrupting');
        if (p) { const v = p.querySelector('video'); if (v && isFinite(v.duration) && v.duration > 0) { v.muted = true; v.currentTime = v.duration; } }
        const b = document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button'); if (b) b.click();
      };
      setInterval(go, 400);
    })();
    """

    static let dark = """
    (() => {
      if (document.getElementById('wisp-dark')) return;
      const lum = (c) => { const m = (c || '').match(/[\\d.]+/g); if (!m || (m.length > 3 && +m[3] < 0.6)) return null; return (0.3 * m[0] + 0.59 * m[1] + 0.11 * m[2]) / 255; };
      // Parts that were dark all along, like a black header, are turned back, or they would come out white.
      const keep = () => {
        if (!document.getElementById('wisp-dark') || !document.body) return;
        let n = 0; const W = innerWidth;
        for (const e of document.body.querySelectorAll('header,footer,nav,section,aside,main,div,form,ul,button,a')) {
          if (++n > 2500) break; if (e.classList.contains('wisp-keep')) { const v = lum(getComputedStyle(e).backgroundColor); if (v === null || v > 0.5) e.classList.remove('wisp-keep'); continue; }
          const v = lum(getComputedStyle(e).backgroundColor); if (v === null || v >= 0.36) continue;
          const r = e.getBoundingClientRect(); if (r.width < W * 0.2 || r.height < 26 || e.parentElement.closest('.wisp-keep')) continue;
          e.classList.add('wisp-keep');
        }
      };
      const add = () => {
        const b = document.body ? lum(getComputedStyle(document.body).backgroundColor) : null, h = lum(getComputedStyle(document.documentElement).backgroundColor);
        const v = b ?? h ?? 1; if (v < 0.4) return;
        const s = document.createElement('style'); s.id = 'wisp-dark';
        s.textContent = 'html{filter:invert(0.92) hue-rotate(180deg);background:#fff!important}img,video,picture,canvas,iframe,embed,object,svg image,[style*="background-image"]{filter:invert(1) hue-rotate(180deg)}picture img{filter:none}.wisp-keep{filter:invert(1) hue-rotate(180deg)}.wisp-keep :is(img,video,picture,canvas,iframe,embed,object,svg image,[style*="background-image"]){filter:none}';
        document.documentElement.appendChild(s); keep();
        let t = 0; const later = () => { clearTimeout(t); t = setTimeout(keep, 500); };
        window.__wispKeep = new MutationObserver(later); window.__wispKeep.observe(document.body, { childList: true, subtree: true }); addEventListener('load', later);
      };
      if (document.body) add(); else document.addEventListener('DOMContentLoaded', add);
    })();
    """
    static let undark = "document.getElementById('wisp-dark')?.remove(); window.__wispKeep?.disconnect(); document.querySelectorAll('.wisp-keep').forEach(e => e.classList.remove('wisp-keep'))"

    /// Finds the main text of a page and returns it as blocks. Also remembers the elements, so an answer can point at one.
    static let read = """
    (() => {
      const bad = /(^|\\b|_|-)(nav|menu|footer|sidebar|comment|share|social|promo|advert|ads?|related|recommend|newsletter|subscribe|cookie|consent|banner|popup|modal|breadcrumb|toolbar|hatnote|navbox|infobox|reflist|reference|mw-editsection|noprint|sitenotice|centralnotice|fundraising|frb)(\\b|_|-|s$|$)/i;
      const skip = new Set(['SCRIPT','STYLE','NOSCRIPT','NAV','FOOTER','ASIDE','FORM','BUTTON','SELECT','IFRAME','SVG','TEMPLATE','TABLE','DIALOG']);
      const hidden = (e) => { if (e.offsetParent === null && e !== document.body && getComputedStyle(e).position !== 'fixed') { const s = getComputedStyle(e); return s.display === 'none' || s.visibility === 'hidden'; } return false; };
      const text = (e) => { const c = e.cloneNode(true); c.querySelectorAll('script,style,sup.reference,.mw-editsection,button,svg').forEach(x => x.remove()); return (c.textContent || '').replace(/\\[\\d+\\]/g, '').replace(/\\s+/g, ' ').trim(); };
      const score = new Map();
      document.querySelectorAll('p,li,pre,blockquote').forEach(p => {
        const n = (p.textContent || '').trim().length; if (n < 40 || p.closest('nav,footer,aside,form')) return;
        let e = p.parentElement, k = 1;
        for (let i = 0; i < 4 && e; i++) { const b = bad.test(e.className + ' ' + e.id) ? 0.2 : 1; score.set(e, (score.get(e) || 0) + (Math.min(n, 600) + 20) * k * b * (p.tagName === 'LI' ? 0.4 : 1)); e = e.parentElement; k *= 0.62; }
      });
      let root = document.querySelector('article') || document.querySelector('[role=main]') || document.querySelector('main'), best = 0, pick = null;
      score.forEach((v, e) => { if (v > best) { best = v; pick = e; } });
      if (!root || (root.textContent || '').trim().length < 400) root = pick || document.body;
      const out = [], els = [];
      const push = (t, s, e, x) => { if (!s && t !== 'img') return; out.push(Object.assign({ t, s, i: els.length }, x || {})); els.push(e); };
      const walk = (e) => {
        for (const c of e.children) {
          if (skip.has(c.tagName) || out.length > 900) continue;
          if (c !== root && bad.test((typeof c.className === 'string' ? c.className : '') + ' ' + c.id) && !/^(P|H[1-6]|ARTICLE|MAIN)$/.test(c.tagName)) continue;
          if (hidden(c)) continue;
          const tag = c.tagName;
          if (/^H[1-6]$/.test(tag)) { push('h', text(c), c, { n: +tag[1] }); }
          else if (tag === 'P') { push('p', text(c), c); c.querySelectorAll('img').forEach(im => { if (im.naturalWidth > 220) push('img', im.alt || '', im, { u: im.currentSrc || im.src }); }); }
          else if (tag === 'BLOCKQUOTE') push('q', text(c), c);
          else if (tag === 'PRE') push('c', (c.textContent || '').trimEnd(), c);
          else if (tag === 'LI') push('li', text(c), c);
          else if (tag === 'IMG') { if (c.naturalWidth > 220) push('img', c.alt || '', c, { u: c.currentSrc || c.src }); }
          else if (tag === 'FIGURE') { const im = c.querySelector('img'); if (im && im.naturalWidth > 200) push('img', (c.querySelector('figcaption')?.textContent || im.alt || '').replace(/\\s+/g, ' ').trim(), im, { u: im.currentSrc || im.src }); else walk(c); }
          else {
            const own = [...c.childNodes].filter(n => n.nodeType === 3).map(n => n.textContent.trim()).join(' ').trim();
            const blocky = tag === 'UL' || tag === 'OL' || c.querySelector('p,h1,h2,h3,h4,ul,ol,li,article,section,div,blockquote,img,figure');
            if (!blocky || own.length > 60) push('p', text(c), c); else walk(c);
          }
        }
      };
      walk(root);
      window.__wisp = els;
      // Lists of other stories sit in the middle of many articles. Headlines that only lead somewhere else, and what is written under them, are not part of this page.
      const other = /^(the )?(latest|trending|popular|related|recommended|more (from|on|stories|news|like)|most (read|popular|viewed|shared)|you (may|might)|read (more|next|also)|see also|also on|don.t miss|today.s best|top stories|up next|editor.s picks|keep reading|what to read|sign up)/i;
      const away = (b) => { const e = els[b.i], words = b.s.split(' ').length; if (!e || b.t === 'img' || b.t === 'c' || words < 5) return false;
        const link = e.closest('a[href]') || [...e.querySelectorAll('a[href]')].find(a => (a.textContent || '').trim().length > b.s.length * 0.85); if (!link) return false;
        const h = link.getAttribute('href') || ''; return !h.startsWith('#') && link.pathname !== location.pathname; };
      const prose = out.filter(b => b.t === 'p' && !away(b)).reduce((n, b) => n + b.s.length, 0);
      if (prose > 500) {
        let shut = 0; const cards = new Set();
        const gone = out.map(b => { const a = away(b); if (a) { const c = els[b.i].closest('li,article,[class*="card" i],[class*="listing" i],[class*="teaser" i]'); if (c && c !== root && !c.contains(root)) cards.add(c); } return a; });
        for (let k = 0; k < out.length; k++) { const b = out[k];
          if (b.t === 'h' && !gone[k]) shut = other.test(b.s) && b.s.length < 60 ? b.n || 6 : (shut && (b.n || 6) > shut ? shut : 0);
          if (shut && (b.t !== 'p' || b.s.length < 160)) gone[k] = true;
          for (const c of cards) if (c.contains(els[b.i])) { gone[k] = true; break; } }
        if (out.some((b, k) => !gone[k] && b.t === 'p')) for (let k = out.length - 1; k >= 0; k--) if (gone[k]) out.splice(k, 1);
      }
      const meta = (n) => document.querySelector(`meta[property="${n}"],meta[name="${n}"]`)?.content || '';
      return JSON.stringify({ title: meta('og:title') || document.title || '', by: meta('author') || meta('article:author'), site: meta('og:site_name'), lang: document.documentElement.lang || '', image: meta('og:image'), blocks: out });
    })()
    """

    /// How far down the page a block is, in CSS pixels.
    /// Folded sections around it are opened first.
    static func place(_ i: Int) -> String {
        """
        (() => { const e = (window.__wisp || [])[\(i)]; if (!e || !e.isConnected) return -1;
          for (let p = e; p && p !== document.body; p = p.parentElement) {
            if (p.tagName === 'DETAILS') p.open = true;
            if (p.hasAttribute('hidden')) { p.dispatchEvent(new Event('beforematch', { bubbles: true })); p.removeAttribute('hidden'); }
          }
          return e.getBoundingClientRect().top + window.scrollY + 0.01; })()
        """
    }
    static func glow(_ i: Int) -> String {
        """
        (() => { const e = (window.__wisp || [])[\(i)]; if (!e) return false;
          const a = e.animate([{ backgroundColor: 'rgba(255,200,90,0)', boxShadow: '0 0 0 0 rgba(255,200,90,0)' }, { backgroundColor: 'rgba(255,200,90,0.45)', boxShadow: '0 0 0 8px rgba(255,200,90,0.45)', offset: 0.2 }, { backgroundColor: 'rgba(255,200,90,0.40)', boxShadow: '0 0 0 8px rgba(255,200,90,0.40)', offset: 0.75 }, { backgroundColor: 'rgba(255,200,90,0)', boxShadow: '0 0 0 0 rgba(255,200,90,0)' }], { duration: 3600, easing: 'ease-in-out' });
          return true; })()
        """
    }
    /// The colours really showing at the top and bottom of the screen, whatever the site claims.
    static let edges = """
    (() => {
      const x = document.createElement('canvas').getContext('2d', { willReadFrequently: true }); x.canvas.width = x.canvas.height = 1;
      const rgba = (c) => { x.clearRect(0, 0, 1, 1); x.fillStyle = '#000'; x.fillStyle = c; x.fillRect(0, 0, 1, 1); return [...x.getImageData(0, 0, 1, 1).data]; };
      const root = getComputedStyle(document.documentElement), dark = root.colorScheme.includes('dark') && (!root.colorScheme.includes('light') || matchMedia('(prefers-color-scheme: dark)').matches);
      const flip = !!document.getElementById('wisp-dark');
      const at = (px, py) => {
        let out = null;
        for (let e = document.elementFromPoint(px, py); e; e = e.parentElement) { const c = rgba(getComputedStyle(e).backgroundColor); if (c[3] > 150) { out = c.slice(0, 3); break; } }
        for (const e of [document.body, document.documentElement]) if (!out && e) { const c = rgba(getComputedStyle(e).backgroundColor); if (c[3] > 150) out = c.slice(0, 3); }
        out = out || (dark ? [18, 18, 18] : [255, 255, 255]);
        return flip ? out.map(v => Math.round(255 - v * 0.92)) : out;
      };
      const w = innerWidth, h = innerHeight;
      return [...at(w * 0.5, 2), ...at(w * 0.5, h - 40)];
    })()
    """
    /// Which of the blocks that were read are on screen now.
    static let seen = """
    (() => { const out = []; const h = innerHeight; (window.__wisp || []).forEach((e, i) => { if (!e.isConnected) return; const r = e.getBoundingClientRect(); if (r.height > 0 && r.bottom > 40 && r.top < h - 90) out.push(i); }); return out; })()
    """
    static let selection = "(window.getSelection() || '').toString()"
}
