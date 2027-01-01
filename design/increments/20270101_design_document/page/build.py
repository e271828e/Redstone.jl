# The generator of the §13.4 reading page, kept as the starting point of the web version.
# It expects new.md, facts.md and old.md beside it, and runs from the repository root of its author.
import re,subprocess,html
GH='https://github.com/e271828e/Redstone.jl/blob/master/src/'
def conv(f,pre,t=None):
    t=t or open(f).read()
    parts=re.split(r'(```.*?```)',t,flags=re.S)
    for i in range(0,len(parts),2):
        p=re.sub(r'\[([^\[\]]+)\]\[[sd][\w-]*\]',r'\1',parts[i])      # section and log citations
        if pre!='new': p=re.sub(r'\[((?:[^\[\]])+)\]\(#g-[\w-]+\)',r'\1',p)   # glossary links
        parts[i]=p.replace('](../src/','](' +GH)
    t=''.join(parts)
    h=subprocess.run(['pandoc','-f','gfm','-t','html','--wrap=none','--syntax-highlighting=none',f'--id-prefix={pre}-',
        f'--shift-heading-level-by={0 if f=="facts.md" else -2}'],input=t,capture_output=True,text=True,check=True).stdout
    h=re.sub(r'<a href="#(?:\w+-)?g-([\w-]+)">',r'<a class="g" href="#g-\1">',h)
    h=re.sub(r'<table[^>]*>','<table class="stack">',h)
    return t,h
V=[('new','new.md','New draft'),('list','facts.md','What went where'),('old','old.md','Current section')]
nav=body=''
# the glossary, from the last commit, without its citations
spec=subprocess.run(['git','-C','.','show','HEAD:design/design.md'],capture_output=True,text=True,check=True).stdout
gl=spec[spec.index('## Appendix D. Glossary'):spec.index('<!-- citation link definitions')]
ents=re.findall(r'<a id="g-([\w-]+)"></a>(.*?)(?=\n\n|\Z)',gl,re.S)
CITE=r'\[[^\[\]]+\]\[[sd][\w-]*\]'
defs={}
for k,e in ents:
    e=re.sub(r'\s*\('+CITE+r'(?:[,;]\s*'+CITE+r')*\)','',' '.join(e.split()))
    defs[k]=e
md='\n\n'.join(f'@@{k}@@ {e}' for k,e in defs.items())
_,gh=conv('glossary','new',md)
defs={k:h.strip() for k,h in re.findall(r'<p>@@([\w-]+)@@ (.*?)</p>',gh,re.S)}
assert len(defs)==len(ents),(len(defs),len(ents))
used=set(re.findall(r'\(#g-([\w-]+)\)',open('new.md').read())); todo=list(used)
while todo:
    for k in re.findall(r'href="#g-([\w-]+)"',defs[todo.pop()]):
        if k not in used: used.add(k); todo.append(k)
import json
DEFS=json.dumps({k:defs[k] for k in sorted(used)},ensure_ascii=False).replace('</','<\\/')
print(len(used),'definitions,',len(DEFS),'bytes')
for pre,f,name in V:
    t,h=conv(f,pre); n=len(open(f).read().split())
    strip=lambda s:re.findall(r'\w+',html.unescape(re.sub(r'<[^>]+>',' ',s)))
    t=re.sub(r'\]\(#g-[\w-]+\)',']',t)
    a=strip(re.sub(r'^\|[-| ]+\|$|^\d+\. ','',re.sub(r'```(julia|text)','',t),flags=re.M).replace(GH,'').replace('(diagnostics.jl)',''))
    b=strip(h); assert a==b,(f,len(a),len(b),next(((x,y,i) for i,(x,y) in enumerate(zip(a,b)) if x!=y),None))
    nav+=f'<a href="#{pre}">{name}<small>{n:,} words</small></a>'
    body+=f'<article id="{pre}">{h}</article>\n'
page='''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Runtime failures draft</title>
<meta name="claude:search" content="A reading page for a proposed rewrite of section 13.4, on runtime failures, of the Redstone.jl design document. It has three views, the new draft, a list of where each ruling and removed fact went, and the current section. Plain long-form text with code blocks and tables. Underlined terms in the draft show their glossary definition in a small pop-up.">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Figtree:wght@400;600;800&family=JetBrains+Mono:wght@400;600&display=swap">
<style>
:root{color-scheme:light dark;--bg:light-dark(#fff,#0e1116);--ink:light-dark(#14161a,#e8eaee);--mute:light-dark(#555b66,#a5acb8);--line:light-dark(#d9dce1,#2b313b);--code:light-dark(#f3f4f6,#181d25);--blue:light-dark(#0a4bd6,#7fb0ff)}
:root[data-theme=light]{color-scheme:light}:root[data-theme=dark]{color-scheme:dark}
*{box-sizing:border-box;min-width:0}
body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.62 Figtree,system-ui,sans-serif;overflow-x:clip}
nav{position:sticky;top:0;z-index:1;display:flex;background:#14161a;padding:0 max(16px,calc(50vw - 380px))}
nav a{flex:1 1 0;padding:12px 10px 10px;min-height:44px;color:#c9ced8;font-weight:600;font-size:15px;line-height:1.25;text-decoration:none;border-bottom:4px solid transparent}
nav small{display:block;font-weight:400;font-size:13px}
nav a[aria-current]{color:#fff;border-color:#ffb400}
a:focus-visible{outline:3px solid #ffb400;outline-offset:-3px}
article,footer{max-width:760px;margin:auto;padding:8px 16px 48px}
article{scroll-margin-top:400px}article[hidden]{display:none}
h1{font-size:clamp(28px,5vw,40px);line-height:1.1;font-weight:800;margin:36px 0 20px;text-wrap:balance}
h2{font-size:24px;line-height:1.2;font-weight:800;margin:48px 0 12px}
h1,h2{scroll-margin-top:84px}
p,li{max-width:70ch}a{color:var(--blue)}nav a{color:#c9ced8}
code{font:.86em/1.5 "JetBrains Mono",ui-monospace,monospace;background:var(--code);padding:.1em .3em;border-radius:3px;overflow-wrap:anywhere}
pre{overflow-x:auto;background:var(--code);padding:14px 16px;border-radius:6px}pre code{background:none;padding:0;font-size:14px;overflow-wrap:normal}
table{width:100%;border-collapse:collapse;font-size:15px;line-height:1.45;margin:20px 0}
th,td{text-align:left;vertical-align:top;padding:10px 14px 10px 0;border-bottom:1px solid var(--line)}th{border-bottom:2px solid var(--ink)}
a.g{color:inherit;text-decoration:underline dotted var(--blue) 1.5px;text-underline-offset:4px;cursor:help}a.g:hover,a.g[aria-expanded=true]{color:var(--blue)}
#pop{position:absolute;z-index:2;width:min(440px,calc(100vw - 32px));max-height:50vh;overflow-y:auto;padding:14px 18px;background:var(--bg);border:1px solid var(--mute);border-radius:8px;box-shadow:0 8px 30px #0005;font-size:15.5px;line-height:1.5}
#pop[hidden]{display:none}#pop:focus{outline:none}#pop button{display:block;min-height:44px;margin:-8px 0 0;padding:0;border:0;background:none;color:var(--blue);font:600 15px Figtree,system-ui,sans-serif;cursor:pointer}
footer{color:var(--mute);font-size:14px;border-top:1px solid var(--line);padding-top:16px}
@media(max-width:600px){nav a{font-size:14px;padding-inline:6px}.stack thead{display:none}.stack tr{display:grid;padding-block:10px;border-bottom:1px solid var(--line)}.stack td{border:0;padding:3px 0}.stack td::before{content:attr(data-l);display:block;color:var(--mute);font-size:13px}}
</style></head><body>
<nav aria-label="Files">'''+nav+'''</nav>
<main>
'''+body+'''</main>
<footer>Draft for review. The text is that of the three files. In the new draft a dotted underline marks a glossary term. Point at it or tap it for the definition. The source links open GitHub, and the references to sections and log entries are plain text.</footer>
<div id="pop" role="dialog" aria-label="Definition" tabindex="-1" hidden></div>
<script>{
const DEFS='''+DEFS+''';
const arts=[...document.querySelectorAll('article')],links=[...document.querySelectorAll('nav a')];
for(const t of document.querySelectorAll('table')){const h=[...t.rows[0].cells].map(c=>c.textContent);for(const r of t.tBodies[0].rows)[...r.cells].forEach((c,i)=>c.dataset.l=h[i])}
const show=()=>{const el=document.getElementById(location.hash.slice(1)),a=(el&&el.closest('article'))||arts[0];
for(const x of arts)x.hidden=x!==a;
for(const l of links)l.hash==='#'+a.id?l.setAttribute('aria-current','page'):l.removeAttribute('aria-current');
el&&el!==a?el.scrollIntoView():scrollTo(0,0)};
addEventListener('hashchange',()=>{shut();show()});
const pop=document.getElementById('pop');let at=null,pinned=false,timer=0,trail=[];
const key=a=>a.getAttribute('href').slice(3);
const fill=()=>{pop.innerHTML=(trail.length>1?'<button type="button">Back</button>':'')+DEFS[trail.at(-1)];pop.scrollTop=0;place()};
const place=()=>{const r=at.getClientRects()[0],w=pop.offsetWidth,h=pop.offsetHeight,vw=document.documentElement.clientWidth;
pop.style.left=Math.max(16,Math.min(r.left,vw-w-16))+'px';
const below=innerHeight-r.bottom>h+12||r.top-64<h+12;
pop.style.top=scrollY+(below?r.bottom+8:r.top-h-8)+'px'};
const open=(a,pin)=>{if(at!==a){shut();at=a;trail=[key(a)];a.setAttribute('aria-expanded','true');pop.hidden=false;fill()}pinned=pinned||pin};
const shut=()=>{clearTimeout(timer);if(at)at.setAttribute('aria-expanded','false');at=null;pinned=false;pop.hidden=true};
const later=(f,ms)=>{clearTimeout(timer);timer=setTimeout(f,ms)};
const leave=e=>{if(e.pointerType==='mouse')later(()=>{pinned||shut()},250)};
for(const a of document.querySelectorAll('article a.g')){a.setAttribute('aria-expanded','false');
a.addEventListener('pointerenter',e=>{if(e.pointerType==='mouse'&&!pinned)later(()=>open(a,false),150)});
a.addEventListener('pointerleave',leave);
a.addEventListener('click',e=>{e.preventDefault();clearTimeout(timer);if(at===a&&pinned){shut();return}open(a,true);if(e.detail===0)pop.focus({preventScroll:true})})}
pop.addEventListener('pointerenter',()=>clearTimeout(timer));pop.addEventListener('pointerleave',leave);
pop.addEventListener('click',e=>{const l=e.target.closest('a.g');e.stopPropagation();
if(l){e.preventDefault();pinned=true;trail.push(key(l));fill();pop.focus({preventScroll:true})}else if(e.target.closest('button')){trail.pop();fill();pop.focus({preventScroll:true})}});
document.addEventListener('click',e=>{if(!e.target.closest('a.g,#pop'))shut()});
addEventListener('keydown',e=>{if(e.key==='Escape'&&at){const a=at;shut();a.focus({preventScroll:true})}});
let wide=innerWidth;addEventListener('resize',()=>{if(innerWidth!==wide){wide=innerWidth;shut()}});
show()}</script>
</body></html>'''
open('index.html','w').write(page); print('text identical in all three;',len(page),'bytes')
