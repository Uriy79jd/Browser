import Foundation
import WebKit

/// Something for sale, as a page shows it.
struct Good: Codable, Hashable, Sendable {
    var name: String, brand = "", price: Double?, was: Double?, size = "", sign = "$"

    enum CodingKeys: String, CodingKey { case name, brand, price, was, size, sign }
    init(name: String, brand: String = "", price: Double? = nil, was: Double? = nil, size: String = "", sign: String = "$") { self.name = name; self.brand = brand; self.price = price; self.was = was; self.size = size; self.sign = sign }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name); brand = (try? c.decode(String.self, forKey: .brand)) ?? ""; size = (try? c.decode(String.self, forKey: .size)) ?? ""; sign = (try? c.decode(String.self, forKey: .sign)) ?? "$"
        price = try? c.decode(Double.self, forKey: .price); was = try? c.decode(Double.self, forKey: .was)
    }
}

/// A page as you see it: every line on it, what is on screen, and what is for sale. This is for stores, carts and apps, where there is no article to read.
struct Sight: Codable, Sendable {
    var title = "", heading = "", cart = false, lines: [String] = [], screen: [String] = [], goods: [Good] = []

    /// What "this" is.
    var subject: String { goods.count == 1 ? goods[0].name : !heading.isEmpty ? heading : title }
    var brief: String {
        let sold = goods.prefix(6).map { g in "\(g.name)\(g.price.map { ", " + Deal.money($0, g.sign) } ?? "")\(g.was.map { " (was \(Deal.money($0, g.sign)))" } ?? "")" }
        return ([title, heading == title ? "" : heading] + (cart ? ["This is a shopping cart."] : []) + sold).filter { !$0.isEmpty }.joined(separator: "\n")
    }
    mutating func add(_ o: Sight) {
        lines += o.lines; screen += o.screen; cart = cart || o.cart
        if goods.isEmpty || cart && o.goods.count > goods.count { goods = o.goods }
        if heading.isEmpty { heading = o.heading }
    }
}

extension Scripts {
    static let sight = #"""
    (() => {
      const clean = (s) => (s || '').replace(/\s+/g, ' ').trim();
      const vis = (e) => { if (!e) return false; const r = e.getBoundingClientRect(); if (r.width < 1 || r.height < 1) return false; const s = getComputedStyle(e); return s.visibility !== 'hidden' && s.display !== 'none' && +s.opacity > 0.05; };
      const text = clean; const H = innerHeight;
      let lines = [], n = 0;
      for (const l of (document.body?.innerText || '').split('\n').map(clean)) { if (!l || l === lines[lines.length - 1]) continue; lines.push(l.slice(0, 700)); n += l.length; if (lines.length > 400 || n > 14000) break; }

      const screen = []; let last = null, count = 0;
      if (document.body) {
        const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT); const r = document.createRange();
        while (w.nextNode() && ++count < 6000 && screen.length < 140) {
          const t = clean(w.currentNode.textContent); if (!t) continue; const p = w.currentNode.parentElement;
          if (!p || /^(SCRIPT|STYLE|NOSCRIPT|TEMPLATE)$/.test(p.tagName)) continue;
          r.selectNodeContents(w.currentNode); const b = r.getBoundingClientRect(); if (b.width < 2 || b.height < 2 || b.bottom < 50 || b.top > H - 80 || !vis(p)) continue;
          let box = p; while (box.parentElement && getComputedStyle(box).display.startsWith('inline')) box = box.parentElement;
          if (box === last) screen[screen.length - 1] += ' ' + t; else { screen.push(t); last = box; }
        }
      }

      // Prices, as they are shown
      const money = /^(?:US|CA|AU|C|A)?([$£€])(\d[\d,]*(?:\.\d{1,2})?)$/;
      const read = (e) => {
        let t = (e.textContent || '').replace(/\s+/g, ''); if (t.length > 16 || t.length < 2) return null;
        const k = e.lastElementChild; if (!t.includes('.') && e.children.length > 1 && k && /^\d{2}$/.test(clean(k.textContent)) && t.length > 4) t = t.slice(0, -2) + '.' + t.slice(-2);
        const m = t.match(money); return m ? { sign: m[1], v: +m[2].replace(/,/g, '') } : null;
      };
      const other = '[class*="related" i],[class*="recommend" i],[class*="similar" i],[class*="upsell" i],[class*="cross-sell" i],[class*="also-" i],[class*="you-may" i],[id*="related" i],[id*="recommend" i]';
      const prices = []; let seen = 0;
      for (const e of document.querySelectorAll('span,div,p,b,strong,ins,del,s,bdi,td,h2,h3,h4,h5,label')) {
        if (++seen > 9000 || prices.length > 160) break;
        const m = read(e); if (!m || [...e.children].some(c => read(c)) || !vis(e) || !m.v) continue;
        const s = getComputedStyle(e), r = e.getBoundingClientRect();
        const struck = !!e.closest('del,s,strike') || s.textDecorationLine.includes('line-through') || getComputedStyle(e.parentElement).textDecorationLine.includes('line-through') || /(^|[-_\s])(was|old|compare|original|regular|strike|msrp)/i.test((e.className + ' ' + e.parentElement.className) + '');
        prices.push({ v: m.v, sign: m.sign, y: r.top + scrollY, x: r.left, size: parseFloat(s.fontSize) || 12, struck, e, apart: !!e.closest(other) });
      }

      const head = [...document.querySelectorAll('h1,[itemprop="name"],[class*="product-name" i],[class*="product-title" i],[class*="productname" i],[class*="producttitle" i]')].find(e => vis(e) && clean(e.innerText).length > 2);
      const heading = head ? clean(head.innerText).slice(0, 200) : '';
      const meta = (k) => document.querySelector(`meta[property="${k}"],meta[name="${k}"]`)?.content || '';
      const title = clean(meta('og:title') || document.title);
      const basket = /^(your |my |the )?(shopping )?(cart|basket|bag|checkout)\b/i;
      const cart = /(^|[\/_.-])(cart|basket|bag|checkout)([\/_.?#-]|$)/i.test(location.pathname + location.hash) || basket.test(heading) || basket.test(clean(document.title));
      const sizes = /(\d+(?:\.\d+)?)\s?(g|gr|gram|grams|oz|ounce|ounces|ml|l|lb|lbs|kg|ct|count|pack|pk)\b/i;
      const goods = [];

      if (cart) {
        const no = /^(sub-?total|total|tax|taxes|fees?|delivery|shipping|discounts?|savings?|points|rewards?|promo|coupon|order|estimated|qty|quantity|remove|delete|edit|save|each|in stock|continue|checkout|add|update|item|items|price|size|weight)\b/i;
        const had = new Map();
        for (const p of prices) {
          if (p.apart) continue; let a = p.e.parentElement, name = '', box = null;
          for (let i = 0; i < 8 && a && a !== document.body; i++, a = a.parentElement) {
            const r = a.getBoundingClientRect(); if (r.height > 460) break;
            const opts = (a.innerText || '').split('\n').map(clean).filter(l => l.length > 4 && /[a-z]{3}/i.test(l) && !no.test(l) && !/[$£€]\s?\d/.test(l));
            if (opts.length && (a.querySelector('img,picture') || a.querySelector('a[href]'))) { name = opts.slice(0, 4).sort((x, y) => y.length - x.length)[0]; box = a; break; }
          }
          if (!name) continue; const g = had.get(name);
          if (!g) { const s = clean(box.innerText).match(sizes); had.set(name, { name: name.slice(0, 160), price: p.struck ? null : p.v, was: p.struck ? p.v : null, size: s ? s[0] : '', sign: p.sign }); }
          else if (p.struck) g.was = g.was || p.v; else if (!g.price) g.price = p.v; else if (p.v > g.price && !g.was && p.y === undefined) g.was = p.v;
        }
        goods.push(...[...had.values()].filter(g => g.price).slice(0, 8));
      } else {
        // What the page says about itself, for machines
        const found = [];
        const walk = (o, d) => { if (!o || typeof o !== 'object' || d > 6) return; if (Array.isArray(o)) return o.forEach(x => walk(x, d + 1));
          const t = [].concat(o['@type'] || []).join(' '); if (/Product/.test(t) && o.name) { const f = [].concat(o.offers || [])[0] || {}; found.push({ name: clean(String(o.name)), brand: clean(String(o.brand?.name || (typeof o.brand === 'string' ? o.brand : ''))), price: parseFloat(f.price ?? f.lowPrice ?? f.priceSpecification?.price) || null }); }
          for (const k of ['@graph', 'mainEntity', 'itemListElement', 'item', 'hasVariant']) if (o[k]) walk(o[k], d + 1); };
        document.querySelectorAll('script[type="application/ld+json"]').forEach(s => { try { walk(JSON.parse(s.textContent), 0); } catch (e) {} });
        const words = (s) => new Set((s || '').toLowerCase().match(/[a-z0-9]{3,}/g) || []);
        const like = (a, b) => { const x = words(a), y = words(b); let k = 0; x.forEach(w => { if (y.has(w)) k++; }); return x.size ? k / x.size : 0; };
        // It can be left over from another page, so it has to match what is showing.
        const said = heading ? found.find(f => like(f.name, heading + ' ' + title) > 0.5) : found.length === 1 ? found[0] : null;
        const buys = [...document.querySelectorAll('button,a,input[type=submit],[role=button]')].some(b => /\b(add to (cart|bag|basket|order)|buy now|add to my|pre-?order)\b/i.test((b.innerText || b.value || b.getAttribute('aria-label') || '').slice(0, 60)));
        if (said || buys || /product/i.test(meta('og:type'))) {
          const y = head ? head.getBoundingClientRect().top + scrollY : 0;
          const near = prices.filter(p => !p.apart && (!head || (p.y > y - 260 && p.y < y + 1100)));
          const plain = near.filter(p => !p.struck).sort((a, b) => b.size - a.size || Math.abs(a.y - y) - Math.abs(b.y - y));
          const main = plain[0] || (said?.price ? { v: said.price, sign: '$', y } : null);
          const old = main && near.filter(p => p.struck && p.v > main.v).sort((a, b) => Math.abs(a.y - main.y) - Math.abs(b.y - main.y))[0];
          const name = heading || said?.name || title;
          let box = head; for (let i = 0; i < 4 && box?.parentElement && clean(box.innerText).length < 160; i++) box = box.parentElement;
          const s = name.match(sizes) || (said?.name || '').match(sizes) || clean(box?.innerText || '').slice(0, 700).match(sizes);
          const maker = said?.brand || clean(document.querySelector('[itemprop="brand"],[class*="brand-name" i],[class*="product-brand" i],a[href*="/brand"]')?.textContent || '').slice(0, 40);
          if (name) goods.push({ name: name.slice(0, 160), brand: maker, price: main ? main.v : null, was: old ? old.v : null, size: s ? s[0] : '', sign: main?.sign || '$' });
        }
      }
      return JSON.stringify({ title, heading, cart, lines, screen, goods });
    })()
    """#
}

extension WebTab {
    /// Looks at the page again, right now, and into anything large that is embedded in it. Many shops put their whole menu in a frame.
    func sight() async -> Sight? {
        guard let web else { return nil }
        func see(_ f: WKFrameInfo?) async -> Sight? { ((try? await web.evaluateJavaScript(Scripts.sight, in: f, contentWorld: Scripts.world)) as? String).flatMap { try? JSONDecoder().decode(Sight.self, from: Data($0.utf8)) } }
        guard var s = await see(nil) else { return nil }
        for f in frames where f.area > 90_000 { if let o = await see(f.info), !o.lines.isEmpty { s.add(o) } }
        s.title = Address.clean(s.title, url)
        return s
    }
}
