// Finds the piece worth reading on a page and returns it as plain blocks.
// Runs only when asked for; Tern adds nothing to a page while it loads.
(() => {
  const junk = /(^|[\s_-])(nav|navbar|menu|footer|sidebar|share|sharing|social|promo|newsletter|related|recirc|comments?|cookie|banner|adverts?|ads?|breadcrumbs?|toolbar|modal|popup|signup|subscribe|infobox|navbox|metadata|reflist|toc|mw-editsection|reference|noprint|hatnote|sr-only|visually-hidden)([\s_-]|$)/i;
  const drop = new Set(['SCRIPT','STYLE','NOSCRIPT','NAV','FOOTER','ASIDE','FORM','BUTTON','INPUT','SELECT','TEXTAREA','SVG','CANVAS','IFRAME','VIDEO','AUDIO','TEMPLATE','DIALOG','LABEL','MATH']);
  const tidy = s => s.replace(/[\s\u00a0]+/g, ' ');
  const named = e => (typeof e.className === 'string' ? e.className : '') + ' ' + (e.id || '');
  // Collapsed sections that the browser itself can open count as part of the page.
  const folded = e => !!e.closest('[hidden="until-found"]');
  const hidden = e => !folded(e) && (e.hidden || e.getAttribute('aria-hidden') === 'true' || (e.checkVisibility && !e.checkVisibility()));
  const skip = e => drop.has(e.tagName.toUpperCase()) || junk.test(named(e)) || hidden(e);

  const score = new Map(), add = (e, n) => e && e !== document.documentElement && score.set(e, (score.get(e) || 0) + n);
  for (const p of document.querySelectorAll('p, pre, blockquote')) {
    const t = tidy(p.textContent).trim();
    if (t.length < 50 || p.closest('nav, footer, aside, form') || hidden(p)) continue;
    const n = 1 + Math.min(4, t.length / 120) + (t.match(/[,;，、]/g) || []).length * 0.25;
    add(p.parentElement, n); add(p.parentElement && p.parentElement.parentElement, n / 2);
  }
  let best = null, top = 0;
  for (const [e, n] of score) {
    const text = e.textContent.length || 1;
    let linked = 0; for (const a of e.querySelectorAll('a')) linked += a.textContent.length;
    const s = n * (1 - Math.min(0.9, linked / text)) * (junk.test(named(e)) ? 0.3 : 1);
    if (s > top) { top = s; best = e; }
  }
  if (!best) return null;
  while (best.parentElement && best.parentElement !== document.body && (score.get(best.parentElement) || 0) > (score.get(best) || 0) * 0.9) best = best.parentElement;
  // Long articles are often split into sections; keep climbing while the parent adds real paragraphs.
  const prose = e => { let n = 0, k = 0; for (const p of e.querySelectorAll('p')) { const t = p.textContent.trim().length; if (t >= 90 && !p.closest('nav, footer, aside, form') && !hidden(p)) { n += t; k++; } } return [n, k]; };
  for (let up = best.parentElement; up && up !== document.body && up !== document.documentElement; up = up.parentElement) {
    const [a, i] = prose(best), [b, j] = prose(up);
    if (b > a * 1.08 && (b - a) / Math.max(1, j - i) > 120) best = up; else if (b > a * 1.08) break;
  }

  const blocks = [];
  let size = 0;
  const link = h => { try { const u = new URL(h, document.baseURI); return /^https?:$/.test(u.protocol) ? u.href : null; } catch { return null; } };
  const runs = (node, style = {}, out = []) => {
    for (const c of node.childNodes) {
      if (c.nodeType === 3) {
        let t = tidy(c.data); if (!t) continue;
        const last = out[out.length - 1];
        if (!last || /\s$/.test(last.t)) t = t.replace(/^\s/, '');
        if (!t) continue;
        if (last && last.b === style.b && last.i === style.i && last.c === style.c && last.u === style.u) last.t += t; else out.push({ t, ...style });
      } else if (c.nodeType === 1 && !skip(c)) {
        const g = c.tagName, s = { ...style };
        if (g === 'BR') { out.push({ t: '\n', ...style }); continue; }
        if (g === 'SUP' && c.querySelector('a')) continue;
        if (g === 'B' || g === 'STRONG') s.b = true;
        if (g === 'I' || g === 'EM' || g === 'CITE') s.i = true;
        if (g === 'CODE' || g === 'KBD') s.c = true;
        if (g === 'A' && c.getAttribute('href') && !c.getAttribute('href').startsWith('#')) { const u = link(c.href); if (u) s.u = u; }
        runs(c, s, out);
      }
    }
    return out;
  };
  const push = (kind, node, more = {}) => {
    const r = runs(node); if (!r.length) return;
    r[r.length - 1].t = r[r.length - 1].t.replace(/\s+$/, '');
    const len = r.reduce((n, x) => n + x.t.length, 0);
    if (len < 2) return;
    size += len; blocks.push({ kind, runs: r, ...more });
  };
  const picture = img => {
    const src = link(img.currentSrc || img.src || img.dataset.src || '');
    const w = img.naturalWidth || +img.getAttribute('width') || 0, h = img.naturalHeight || +img.getAttribute('height') || 0;
    if (!src || (w && w < 200) || (h && h < 120)) return;
    if (!blocks.some(b => b.src === src)) blocks.push({ kind: 'image', src, ratio: w && h ? w / h : 1.6, runs: img.alt ? [{ t: tidy(img.alt).trim() }] : [] });
  };
  const inline = e => !e.querySelector('p, div, section, article, ul, ol, h1, h2, h3, h4, blockquote, pre, table, figure');
  const walk = e => {
    if (blocks.length > 900 || skip(e)) return;
    const g = e.tagName;
    if (/^H[1-6]$/.test(g)) return push('heading', e, { level: Math.min(3, Math.max(1, +g[1] - 1)) });
    if (g === 'P') { e.querySelectorAll('img').forEach(picture); return push('text', e); }
    if (g === 'BLOCKQUOTE') return push('quote', e);
    if (g === 'PRE') { const t = e.textContent.replace(/\s+$/, ''); size += t.length; return void blocks.push({ kind: 'code', runs: [{ t }] }); }
    if (g === 'IMG') return picture(e);
    if (g === 'FIGURE') { const i = e.querySelector('img'); if (i) picture(i); const c = e.querySelector('figcaption'); if (c) push('caption', c); return; }
    if (g === 'UL' || g === 'OL') { let n = 0; for (const li of e.children) if (li.tagName === 'LI' && !skip(li)) { n++; push('item', li, g === 'OL' ? { level: n } : {}); } return; }
    if (g === 'TABLE') return;
    if (inline(e) && tidy(e.textContent).trim().length > 40) return push('text', e);
    for (const c of e.children) walk(c);
  };
  walk(best);

  const meta = (...n) => { for (const k of n) { const m = document.querySelector(`meta[property="${k}"], meta[name="${k}"]`); if (m && m.content) return tidy(m.content).trim(); } return null; };
  const h1 = document.querySelector('h1');
  const title = (h1 && tidy(h1.textContent).trim()) || meta('og:title') || document.title;
  if (blocks[0] && blocks[0].kind === 'heading' && blocks[0].runs.map(r => r.t).join('').trim() === title) blocks.shift();
  if (size < 280) return null;
  return JSON.stringify({ title, byline: meta('author', 'article:author', 'parsely-author'), site: meta('og:site_name') || location.hostname.replace(/^www\./, ''), blocks });
})()
