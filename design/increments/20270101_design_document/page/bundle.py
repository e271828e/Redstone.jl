# Packs the web pages that docs/design.jl builds into one HTML file, for the user to read on a phone.
#   python3 -I bundle.py <built pages> <out.html>
#   python3 -I bundle.py <built pages> <out.html> <draft folder> <page> <address>
# The second form opens on a draft, such as `13.html s13-1`. Its tabs are the new text, the list of
# what went where and the old text, from list.md and old.md in the draft folder.
import sys,glob,os,re,json,gzip,base64,subprocess
D,out,R,PAGE,AT=(sys.argv[1:]+[None]*3)[:5]; rd=lambda f:open(D+'/'+f).read()
pages={}
for f in glob.glob(D+'/*.html'):
    t=open(f).read(); g=lambda a,b:t[t.index(a)+len(a):t.index(b,t.index(a))]
    pages[os.path.basename(f)]=dict(t=g('<title>','</title>'),s=g('<nav id="side" aria-label="Pages">','</nav>\n<main>'),m=g('<main>','</main>'),n=g('<nav aria-label="Sources">','</nav>'))
if R:
    md=lambda f,sh:subprocess.run(['pandoc','-f','gfm-gfm_auto_identifiers','-t','html','--wrap=none','--syntax-highlighting=none',f'--shift-heading-level-by={sh}'],input=re.sub(r'\[([^\[\]]+)\]\((?:#|\.\./)[^)]*\)',r'\1',re.sub(r'\[([^\[\]]+)\]\[[sd][\w-]*\]',r'\1',open(R+'/'+f).read())),capture_output=True,text=True,check=True).stdout
    for k,f,sh,title in (('list.html','list.md',0,'What went where'),('old.html','old.md',-1,'Current text')): pages[k]=dict(t=title,s=pages[PAGE]['s'],m='<article>'+md(f,sh)+'</article>')
    for k,p in pages.items(): p['n']=''.join(f'<a href="{h}"{" aria-current=true" if h.split("#")[0]==k else ""}>{l}</a>' for h,l in ((PAGE+'#'+AT,'New'),('list.html','List'),('old.html','Old')))
js=lambda f:json.loads(rd(f).split(' = ',1)[1].rstrip().rstrip(';'))
blob=base64.b64encode(gzip.compress(json.dumps(dict(pages=pages,popups=js('popups.js'),records=js('records.js')),ensure_ascii=False).encode(),9)).decode()
code=rd('pages.js')
def sub(a,b):
    global code
    assert code.count(a)==1,a; code=code.replace(a,b)
sub("a.hash.slice(1)","a.getAttribute('href').split('#')[1]")
sub("document.head.append(s);","setTimeout(s.onload);")
sub("s.src = 'records.js';","")
t=rd('index.html')
t=t.replace('<link rel="stylesheet" href="pages.css">','<style>'+rd('pages.css')+'#back{position:fixed;z-index:2;left:16px;bottom:20px;min-height:44px;padding:0 18px;border:1px solid var(--mute);border-radius:22px;background:var(--bg);color:var(--ink);font:600 15px Figtree,system-ui,sans-serif;box-shadow:0 4px 16px #0004}</style>')
t=t.replace('<script src="popups.js" defer></script><script src="pages.js" defer></script>','')
t=re.sub(r'<main>.*</main>',lambda m:'<main><p>Loading …</p></main><button type="button" id="back" hidden>← Back</button>',t,flags=re.S)
router='''
const run=()=>{CODE};
(async()=>{try{
const raw=Uint8Array.from(atob(document.getElementById('data').textContent),c=>c.charCodeAt(0));
const data=JSON.parse(await new Response(new Blob([raw]).stream().pipeThrough(new DecompressionStream('gzip'))).text());
window.POPUPS=data.popups;window.RECORDS=data.records;
const main=document.querySelector('main'),side=document.getElementById('side'),tabs=document.querySelector('header nav'),back=document.getElementById('back');
let file=null;const trail=[];
const go=(f,id)=>{if(f!==file){const p=data.pages[f];file=f;document.title=p.t;main.innerHTML=p.m;side.innerHTML=p.s;tabs.innerHTML=p.n;
for(const t of main.querySelectorAll('article table')){if(!t.tHead)continue;t.classList.add('stack');const n=[...t.tHead.rows[0].cells].map(c=>c.textContent);for(const r of t.tBodies[0].rows)[...r.cells].forEach((c,i)=>c.dataset.label=n[i])}}
const el=id&&document.getElementById(id);el?el.scrollIntoView():scrollTo(0,0)};
go(START);run();
document.addEventListener('click',e=>{const a=e.target.closest('a');if(!a||e.defaultPrevented)return;const [f,id]=a.getAttribute('href').split('#'),to=f||file;
if(!(to in data.pages))return;e.preventDefault();trail.push([file,scrollY]);back.hidden=false;go(to,id)});
back.addEventListener('click',()=>{const [f,y]=trail.pop();go(f);scrollTo(0,y);back.hidden=!trail.length});
}catch(e){document.querySelector('main').textContent='The pages could not load: '+e}})();
'''.replace('CODE',code).replace('START',f"'{PAGE}','{AT}'" if R else "'index.html'")
assert '</script' not in router
t=t.replace('</body>','<script type="text/plain" id="data">'+blob+'</script>\n<script>'+router+'</script></body>')
open(out,'w').write(t); print(round(len(t)/1e6,2),'MB',len(pages),'pages')
