// The scripts of the design pages: the side menu, the tables on a phone, the pop-ups and the
// search. design.jl writes the data, popups.js for POPUPS and records.js for RECORDS.
{
const $ = id => document.getElementById(id);

// --- the side menu and the tables

const side = $('side'), menu = $('menu');
const toggle = open => { side.classList.toggle('open', open); menu.setAttribute('aria-expanded', open) };
menu.addEventListener('click', () => toggle(!side.classList.contains('open')));
side.addEventListener('click', e => { if (e.target.closest('a')) toggle(false) });
const here = side.querySelector('[aria-current]');
if (here) side.scrollTop = here.offsetTop - side.offsetTop - 80;

// On a phone a row stacks its cells, each under the name of its column.
for (const table of document.querySelectorAll('article table')) {
  if (!table.tHead) continue;
  table.classList.add('stack');
  const names = [...table.tHead.rows[0].cells].map(c => c.textContent);
  for (const row of table.tBodies[0].rows) [...row.cells].forEach((c, i) => c.dataset.label = names[i]);
}

// --- the pop-ups: a term's definition, or the title behind a citation

const pop = $('pop');
let at = null, pinned = false, timer = 0, trail = [];
const key = a => a.hash.slice(1);
const place = () => {
  const r = at.getClientRects()[0], w = pop.offsetWidth, h = pop.offsetHeight;
  pop.style.left = Math.max(16, Math.min(r.left, document.documentElement.clientWidth - w - 16)) + 'px';
  const below = innerHeight - r.bottom > h + 12 || r.top - 64 < h + 12;
  pop.style.top = scrollY + (below ? r.bottom + 8 : r.top - h - 8) + 'px';
};
const fill = () => {
  pop.innerHTML = (trail.length > 1 ? '<button type="button">Back</button>' : '') + POPUPS[trail.at(-1)];
  pop.scrollTop = 0;
  place();
};
const shut = () => {
  clearTimeout(timer);
  if (at) at.removeAttribute('aria-expanded');
  at = null; pinned = false; pop.hidden = true;
};
const open = (a, pin) => {
  if (at !== a) { shut(); at = a; trail = [key(a)]; a.setAttribute('aria-expanded', 'true'); pop.hidden = false; fill() }
  pinned = pinned || pin;
};
const later = (f, ms) => { clearTimeout(timer); timer = setTimeout(f, ms) };
const link = e => e.target.closest('article a.term, article a.cite');

document.addEventListener('pointerover', e => {
  if (e.pointerType !== 'mouse') return;
  const a = link(e);
  if (a && !pinned) later(() => open(a, false), 150);
  else if (e.target.closest('#pop')) clearTimeout(timer);
});
document.addEventListener('pointerout', e => {
  if (e.pointerType === 'mouse' && (link(e) || e.target.closest('#pop'))) later(() => pinned || shut(), 250);
});
document.addEventListener('click', e => {
  const plain = !(e.metaKey || e.ctrlKey || e.shiftKey || e.altKey);
  const a = link(e), inside = e.target.closest('#pop a.term');
  if (a && a.matches('.term') && plain) {
    e.preventDefault(); clearTimeout(timer);
    if (at === a && pinned) return shut();
    open(a, true);
    if (e.detail === 0) pop.focus({ preventScroll: true });   // opened from the keyboard
  } else if (inside && plain) {
    e.preventDefault(); pinned = true; trail.push(key(inside)); fill(); pop.focus({ preventScroll: true });
  } else if (e.target.closest('#pop button')) {
    trail.pop(); fill(); pop.focus({ preventScroll: true });
  } else if (!e.target.closest('#pop')) shut();
});
let width = innerWidth;
addEventListener('resize', () => { if (innerWidth !== width) { width = innerWidth; shut() } });

// --- the search

const query = $('query'), results = $('results'), SHOWN = 40;
let records = null;
const load = () => {
  if (records) return;
  records = [];
  const s = document.createElement('script');
  s.src = 'records.js';
  s.onload = () => {
    records = RECORDS.map(([url, part, number, title, text]) =>
      ({ url, part, number, title, text, t: title.toLowerCase(), x: text.toLowerCase() }));
    search();
  };
  s.onerror = () => { records = null; results.innerHTML = '<p>The search could not load its index.</p>' };
  document.head.append(s);
};
const count = (s, w) => { let n = 0, i = -1; while ((i = s.indexOf(w, i + 1)) >= 0) n++; return n };
const safe = s => s.replace(/[&<>"]/g, c => `&#${c.charCodeAt(0)};`);

// A record matches when its title or text contains every word. Quotes keep words together. First
// comes the section or entry with that number, then the title that is the query, then the titles
// that start with it or contain it, and last the texts by how densely they use it.
const find = q => {
  q = q.toLowerCase().replace(/§/g, '').replace(/\s+/g, ' ').trim();
  const quoted = /^"(.+?)"?$/.exec(q), whole = quoted ? quoted[1] : q.replace(/"/g, '');
  const words = quoted ? [whole] : whole.split(' ').filter(Boolean);
  if (!words.length) return { whole, words, hits: [] };
  const hits = [];
  for (const r of records) {
    if (r.number !== whole && !words.every(w => r.t.includes(w) || r.x.includes(w))) continue;
    const title = r.number === whole ? 5 : r.t === whole ? 4 : r.t.startsWith(whole) ? 3 :
      words.every(w => r.t.includes(w)) ? 2 : 0;
    const uses = words.reduce((n, w) => n + Math.min(count(r.x, w), 50), 0) + 5 * count(r.x, whole);
    hits.push([title, uses / Math.sqrt(1000 + r.x.length), r]);
  }
  hits.sort((a, b) => b[0] - a[0] || b[1] - a[1]);
  return { whole, words, hits: hits.map(h => h[2]) };
};
const marked = (s, words) => {
  const any = new RegExp('(' + words.map(w => w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).join('|') + ')', 'gi');
  return s.split(any).map((p, i) => i % 2 ? `<mark>${safe(p)}</mark>` : safe(p)).join('');
};
// The text around the whole query, or around the first of its words, cut between words.
const excerpt = (r, whole, words) => {
  const uses = [whole, ...words].map(w => r.x.indexOf(w)).filter(i => i >= 0);
  const from = !uses.length || uses[0] < 120 ? 0 : r.text.indexOf(' ', uses[0] - 60) + 1;
  const to = r.text.length <= from + 220 ? r.text.length : r.text.lastIndexOf(' ', from + 220);
  const text = r.text.slice(from, to).replace(/^Status\. ratified Position\. /, '');
  return (from ? '… ' : '') + marked(text, words) + (to < r.text.length ? ' …' : '');
};
const search = () => {
  results.hidden = !query.value.trim();
  if (results.hidden) return;
  if (!records || !records.length) { results.innerHTML = '<p>Loading the index …</p>'; return }
  const { whole, words, hits } = find(query.value);
  results.innerHTML = `<p>${hits.length === 0 ? 'Nothing found.' : hits.length === 1 ? '1 result' :
    hits.length > SHOWN ? `The first ${SHOWN} of ${hits.length} results` : hits.length + ' results'}</p>` +
    hits.slice(0, SHOWN).map(r => `<a href="${r.url}"><small>${r.part}</small><b>${marked(r.title, words)}</b>` +
      `<span>${excerpt(r, whole, words)}</span></a>`).join('');
  results.scrollTop = 0;
};
const leave = () => { results.hidden = true };
query.addEventListener('focus', () => { load(); search() });
query.addEventListener('input', () => { load(); search() });
results.addEventListener('click', e => { if (e.target.closest('a')) leave() });
document.addEventListener('pointerdown', e => { if (!e.target.closest('#results, #query')) leave() });

// --- the keyboard: / opens the search, the arrows and Enter move in it, Escape closes

addEventListener('keydown', e => {
  if (e.key === 'Escape') {
    if (at) { const a = at; shut(); a.focus({ preventScroll: true }) }
    else if (!results.hidden) { query.focus(); leave() }
    else toggle(false);
  } else if (e.key === '/' && !e.target.closest('input')) {
    e.preventDefault(); query.focus(); query.select();
  } else if (!results.hidden && e.target.closest('#query, #results')) {
    const all = [...results.querySelectorAll('a')], i = all.indexOf(document.activeElement);
    if (e.key === 'ArrowDown' && all.length) { e.preventDefault(); all[Math.min(i + 1, all.length - 1)].focus() }
    else if (e.key === 'ArrowUp' && i >= 0) { e.preventDefault(); (all[i - 1] || query).focus() }
    else if (e.key === 'Enter' && i < 0 && all.length) { all[0].click() }
  }
});
}
