// Drives the built design pages in Chrome, at desktop and phone widths, and prints ok or FAIL for each
// check. It borrows Playwright from the inspector's repository.
//   node check_pages.mjs <address of the pages, file:// or https://> <folder for the screenshots>
import {createRequire} from 'module';const rq=createRequire(new URL('../../../../../RedstoneInspector.jl/frontend/package.json',import.meta.url));const {chromium}=rq('playwright');
const [,,base,S]=process.argv;const ok=(n,c,x='')=>console.log(c?'ok  ':'FAIL',n,x);
const b=await chromium.launch({channel:'chrome'});
const ctx=await b.newContext({viewport:{width:1280,height:850}});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));p.on('console',m=>m.type()==='error'&&errs.push(m.text()));
await p.goto(base+'/13.html#s13-4');await p.waitForTimeout(500);
const y=await p.$eval('#s13-4',e=>e.getBoundingClientRect().top);ok('hash lands under the bar',y>56&&y<140,y);await p.screenshot({path:S+'/s1.png'});
// the search over every number
await p.focus('#query');await p.waitForFunction(()=>{try{return RECORDS.length>0}catch{return false}});
const r=await p.evaluate(()=>{const q=document.getElementById('query'),bad=[];let n=0,worst=0;for(const [url,part,num] of RECORDS){if(!num)continue;for(const s of part==='Log'?[num.toUpperCase(),num]:/^\d/.test(num)?['§'+num,num]:num.includes('.')?[num.toUpperCase()]:['Appendix '+num.toUpperCase()]){const t=performance.now();q.value=s;q.dispatchEvent(new Event('input'));worst=Math.max(worst,performance.now()-t);n++;const a=document.querySelector('#results a');if(!a||a.getAttribute('href')!==url)bad.push(s+' -> '+(a&&a.getAttribute('href')))}}return{n,bad,worst}});
ok('numbers first',r.bad.length===0,JSON.stringify({n:r.n,bad:r.bad.slice(0,8),worst:r.worst}));
for(const q of ['step!','execution cursor','"execution cursor"','t_entry','replay interrupt','<b>','(','zzzz']){await p.fill('#query',q);const a=await p.$$eval('#results a',x=>x.slice(0,4).map(a=>a.children[0].textContent+': '+a.children[1].textContent.slice(0,50)));console.log('    ',q,'|',await p.textContent('#results p'),'|',a.join(' ; '))}
await p.fill('#query','execution cursor');await p.screenshot({path:S+'/s2.png'});
await p.keyboard.press('ArrowDown');await p.keyboard.press('ArrowDown');const sel=await p.evaluate(()=>document.activeElement.getAttribute('href'));await p.keyboard.press('Enter');await p.waitForTimeout(500);ok('arrows and Enter open it',p.url().endsWith(sel),sel);
// pop-ups
await p.goto(base+'/13.html#s13-4');const t=p.locator('#s13-4 ~ p a.term').first();await t.hover();await p.waitForTimeout(400);ok('hover term',await p.isVisible('#pop'),(await p.textContent('#pop')).slice(0,60));await p.screenshot({path:S+'/s3.png'});
await p.mouse.move(5,400);await p.waitForTimeout(500);ok('leaves',!(await p.isVisible('#pop')));
await t.click();await p.waitForTimeout(100);await p.mouse.move(5,400);await p.waitForTimeout(500);ok('pinned',await p.isVisible('#pop'));
const inner=p.locator('#pop a.term').first();if(await inner.count()){const h=await inner.getAttribute('href');await inner.click();ok('nested + back',await p.isVisible('#pop button'),h);await p.click('#pop button');ok('back',!(await p.locator('#pop button').count()))}
await p.keyboard.press('Escape');ok('escape',!(await p.isVisible('#pop')));
await t.focus();await p.keyboard.press('Enter');ok('keyboard opens, url kept',await p.isVisible('#pop')&&p.url().endsWith('#s13-4'));await p.keyboard.press('Escape');
const c=p.locator('#s13-4 ~ p a.cite').first();await c.hover();await p.waitForTimeout(400);ok('hover cite',await p.isVisible('#pop'),await p.textContent('#pop'));await c.click();await p.waitForTimeout(400);ok('cite goes',/log-301.html#d-317$/.test(p.url()),p.url());await p.screenshot({path:S+'/s4.png'});
await p.goto(base+'/2.html');const sup=await p.evaluate(()=>[POPUPS['d-007'],POPUPS['s5-2'],Object.values(POPUPS).filter(x=>/undefined|\]\[/.test(x)).length]);console.log('    ',sup);
// every link key has a pop-up
for(const f of ['index','8','11','D','log','log-451']){await p.goto(`${base}/${f}.html`);const m=await p.evaluate(()=>({miss:[...document.querySelectorAll('a.term,a.cite')].filter(a=>!(a.hash.slice(1) in POPUPS)).length,over:document.documentElement.scrollWidth-innerWidth}));ok(f+' keys, no side scroll',m.miss===0&&m.over<=0,JSON.stringify(m))}
await p.goto(base+'/8.html#s8-6');await p.waitForTimeout(300);await p.evaluate(()=>document.querySelector('#s8-6 ~ div.sourceCode, #s8-6 ~ pre').scrollIntoView({block:'center'}));await p.screenshot({path:S+'/s6.png'});await p.goto(base+'/index.html');await p.screenshot({path:S+'/s5.png'});
// phone, dark
const ph=await b.newContext({viewport:{width:390,height:780},hasTouch:true,isMobile:true,deviceScaleFactor:2,colorScheme:'dark'});const q=await ph.newPage();q.on('pageerror',e=>errs.push(e.message));
await q.goto(base+'/13.html#s13-4');await q.waitForTimeout(400);ok('bar does not overlap',await q.evaluate(()=>{const r=[...document.querySelectorAll('#menu,header nav a,#query')].map(e=>e.getBoundingClientRect());const g=[...document.querySelectorAll('header nav a')].every(e=>e.scrollWidth<=e.clientWidth);return g&&r.every((x,i)=>!i||x.left>=r[i-1].right-1)&&r.at(-1).width>90}));await q.screenshot({path:S+'/p1.png'});
await q.locator('#s13-4 ~ p a.term').first().tap();await q.waitForTimeout(300);ok('tap term',await q.isVisible('#pop'));await q.screenshot({path:S+'/p2.png'});
await q.tap('h1',{force:true}).catch(()=>{});await q.tap('#menu');await q.waitForTimeout(200);ok('menu',await q.isVisible('#side'));await q.screenshot({path:S+'/p3.png'});await q.tap('#menu');
await q.tap('#query');await q.fill('#query','boundary zero');await q.waitForTimeout(600);await q.screenshot({path:S+'/p4.png'});await q.keyboard.press('Escape');
await q.locator('#s13-4 ~ table').first().scrollIntoViewIfNeeded();await q.waitForTimeout(200);await q.screenshot({path:S+'/p5.png'});
for(const f of ['index','8','11','14','B','C','log','log-451','log-001']){await q.goto(`${base}/${f}.html`);const o=await q.evaluate(()=>[document.documentElement.scrollWidth-innerWidth,[...document.querySelectorAll('article *')].filter(e=>e.getBoundingClientRect().right>innerWidth+1&&!e.closest('pre,math')).length]);ok('phone '+f,o[0]<=0&&o[1]===0,o.join())}
console.log('errors',errs);await b.close();
