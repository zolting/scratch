// Compile and run via tools/reader-bench. Shares the window helpers of the reader tests.
#pragma clang diagnostic ignored "-Wreturn-type"
#define main reader_tests
#import "test-reader.m"
#undef main
#import <libproc.h>
#import <sys/resource.h>

static BOOL yes(id object,SEL name) { return YES; }
static double now(void) { return NSDate.date.timeIntervalSince1970*1000; }
static double footprint(void) {
    struct rusage_info_v4 info;
    return proc_pid_rusage(getpid(),RUSAGE_INFO_V4,(rusage_info_t *)&info) ? 0 : info.ri_phys_footprint/1048576.0;
}
static void step(double seconds) {
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:seconds];
    while (until.timeIntervalSinceNow>0) @autoreleasepool {
        NSEvent *event=[NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:.002]
            inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event) [NSApp sendEvent:event];
    }
}
// Like js, for a function body that can wait for frames.
static id run(SBReader *r,NSString *body) {
    __block id result; __block BOOL done=NO;
    [r.web callAsyncJavaScript:body arguments:@{} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id value,NSError *error){
        if (error) NSLog(@"JS: %@",error.userInfo[@"WKJavaScriptExceptionMessage"] ?: error);
        result=value; done=YES;
    }];
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:60];
    while (!done && until.timeIntervalSinceNow>0) step(.002);
    require(done,body);
    return result;
}
static void expect(SBReader *r,NSString *body,NSString *what) {
    id value=run(r,body);
    if (![value isEqual:@YES]) NSLog(@"Got %@",value);
    require([value isEqual:@YES],what);
}
// frame resolves once the next frame is painted. The rest build synthetic passages.
static NSString *tools=@"window.frame=()=>new Promise(r=>requestAnimationFrame(()=>{const c=new MessageChannel();c.port1.onmessage=()=>r(performance.timeOrigin+performance.now());c.port2.postMessage(0)}));"
    "window.clock=()=>performance.timeOrigin+performance.now();"
    "window.median=a=>a.slice().sort((x,y)=>x-y)[a.length>>1];"
    "window.plain=()=>{closePanels();getSelection().removeAllRanges();state.marks=[];state.notes=[];paintMarks();paintNotes();change({...original});};"
    "window.spread=(n,len)=>{const out=[];for(let k=0;k<n;k++){const r=runs[Math.floor((k+.5)/n*runs.length)];let a=r.start,b=Math.min(r.start+len,r.start+r.t.length);while(offsetOf(point(r.i,a))===null)a++;while(offsetOf(point(r.i,b))===null)b++;if(a<b)out.push({id:newID(),a:point(r.i,a),b:point(r.i,b)})}return out};"
    "window.prose=r=>r.t.length>120&&!r.t.parentElement.closest('a,pre,table,h1,h2,h3,h4');"
    "window.goTo=(where)=>{const from=Math.floor(runs.length*where),r=runs.slice(from).find(prose)||runs.slice(0,from).findLast(prose);travel(point(r.i,r.start));return r};"
    "window.lit=n=>{state.marks=n?spread(n,60).map(m=>({...m,kind:'Highlight',label:'x'})):[];paintMarks()};"
    // Highlights may not slow an action much. The plain page sets the pace, since machines differ.
    "window.slowed=async(n,act,undo)=>{const times=[];for(const k of [0,0,n,n]){lit(k);await frame();await frame();const t=performance.now();act();await frame();times.push(Math.round(performance.now()-t));if(times.length<4)undo()}return Math.min(times[2],times[3])<=3*Math.max(times[0],times[1])+100?'':times.join(' ')};"
    "window.calls=(name,f)=>{const old=window[name];let n=0;window[name]=function(...a){n++;return old.apply(this,a)};try{f()}finally{window[name]=old}return n};true";

static SBReader *openBook(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    js(r,tools);
    size(r,1024,720);
    js(r,@"plain();true");
    return r;
}

static void checks(NSString *base,NSString *dir) {
    __weak SBReader *reader;
    __weak WKWebView *web;
    SBReader *r;
    @autoreleasepool {
    r=openBook(base,[dir stringByAppendingPathComponent:@"complex.epub"]);
    NSLog(@"Checking %@",js(r,@"JSON.stringify({pages:lastPage+1,stride,runs:runs.length,characters:doc.total})"));
    expect(r,@"return lastPage>600&&stride===1000&&book.clientWidth===636&&runs.length>10000",@"the book is long and the viewport is fixed");
    expect(r,@"return [...book.querySelectorAll('table')].some(t=>t.scrollWidth>t.clientWidth||t.scrollHeight>t.clientHeight)",@"a table scrolls");

    // One scrolling table must not give the whole book a layer of its own.
    expect(r,@"goPage(40);const b=getComputedStyle(book);return b.transform==='none'&&b.willChange==='auto'&&b.left===-40*stride+'px'",@"pages move without a transform");
    expect(r,@"let last=-1;for(let i=0;i<=lastPage;i+=13){goPage(i);const p=capture(),x=chapters[p.i].start+offsetOf(p);if(x<=last)return [i,last,x];last=x}goPage(lastPage);const q=new Range();q.selectNodeContents(runs.at(-1).t);const e=[...q.getClientRects()].at(-1);return e.left>=0&&e.right<=innerWidth",@"every page stays in reading order");
    expect(r,@"travel(point(0,0));for(let i=0;i<12;i++){turn(1);const k=firstRun(),q=new Range();for(let j=k;j<k+30;j++){q.selectNodeContents(runs[j].t);const b=[...q.getClientRects()].find(b=>b.left>=0&&b.right<innerWidth&&b.top>40&&b.bottom<innerHeight-60&&b.width>20);if(!b)continue;const e=document.elementFromPoint(b.left+b.width/2,b.top+b.height/2);if(!e||!book.contains(e)||!(e.contains(runs[j].t)||runs[j].t.parentElement.contains(e)))return [i,j,e?.tagName];break}}return true",@"text answers a click straight after a turn");
    expect(r,@"travel(point(2,0));const q=new Range();const a=[...chapters[2].el.querySelectorAll('a[data-ref]')].find(a=>{const b=a.getBoundingClientRect();return b.left>0&&b.right<innerWidth&&b.top>40&&b.bottom<innerHeight-60});const b=a.getBoundingClientRect(),e=document.elementFromPoint(b.left+b.width/2,b.top+b.height/2);e.click();const peek=!$('peek').hidden;if(peek)closePeek();return isCall(a)?peek&&!originPoint:originPoint!==null&&historyStack.length===1",@"links answer on the new page");

    // Saved positions count bytes. Compare the index with a plain walk of the text.
    expect(r,@"const enc=new TextEncoder(),dec=()=>new TextDecoder('utf-8',{fatal:true,ignoreBOM:true});let s=11;const pick=n=>(s=(s*48271)%2147483647)%n;for(let k=0;k<1200;k++){const i=pick(chapters.length),c=chapters[i],o=pick(c.text.length+1),bytes=enc.encode(c.text.slice(0,o)).length;if(point(i,o).byte!==bytes)return ['point',i,o];const p={i,path:c.path,version:1,byte:bytes+pick(4)},all=c.all=c.all||enc.encode(c.text);let was=null;if(p.byte<=all.length)try{was=dec().decode(all.subarray(0,p.byte)).length}catch{}if(offsetOf(p)!==was)return ['offsetOf',i,p.byte,offsetOf(p),was];if(was===null){if(at(p)!==null)return ['at',i,p.byte];continue}const [t,n]=at(p);if(t.nodeType!==3)continue;const q=new Range();q.setStart(c.el,0);q.setEnd(t,n);if(q.toString().length!==was||toPoint(t,n).byte!==p.byte)return ['toPoint',i,p.byte]}for(const c of chapters)delete c.all;return true",@"indexed positions match the text");
    expect(r,@"const c=chapters[3];for(const el of c.el.querySelectorAll('p,li,ol')){const q=new Range();q.setStart(c.el,0);q.setEnd(el,el.childNodes.length);if(offsetOf(toPoint(el,el.childNodes.length))!==q.toString().length)return el.outerHTML.slice(0,80)}return offsetOf(toPoint(c.el,0))===0",@"element boundaries map to the text around them");
    expect(r,@"return ['x',-1,1.5,NaN,chapters[0].bytes.at(-1)+1].every(byte=>offsetOf({i:0,path:chapters[0].path,version:1,byte})===null)&&offsetOf({...point(0,3),path:'other'})===null&&offsetOf({...point(0,3),version:2})===null",@"invalid positions stay invalid");

    // Adding or removing one highlight leaves the rest alone.
    expect(r,@"state.marks=spread(300,60).map(m=>({...m,kind:'Highlight',label:'x'}));paintMarks();const h=CSS.highlights.get('marked'),n=state.marks.length,first=[...h][0];window.keep=first;goTo(.4);const k=firstRun();selectedRange({a:point(runs[k+1].i,runs[k+1].start),b:point(runs[k+1].i,runs[k+1].start+9)});const added=calls('interval',()=>mark('Highlight'));if(CSS.highlights.get('marked')!==h||h.size!==n+1||!h.has(first)||added>4)return ['add',h.size,added];const gone=calls('interval',()=>removeMark(state.marks.at(-1)));if(h.size!==n||gone)return ['remove',h.size,gone];view.dispatchEvent(new KeyboardEvent('keydown',{key:'z',metaKey:true,bubbles:true,cancelable:true}));return h.size===n+1&&h.has(first)&&state.marks.length===n+1",@"one highlight is added, removed and restored alone");
    expect(r,@"const h=CSS.highlights.get('marked');const m=state.marks.at(-1),sel={a:m.a,b:m.b};selectedRange(sel);const size=h.size;mark('Highlight');if(h.size!==size-1)return h.size;view.dispatchEvent(new KeyboardEvent('keydown',{key:'z',metaKey:true,bubbles:true,cancelable:true}));return h.size===size&&[...h].every(r=>!r.collapsed)",@"highlighting the same passage again removes it");
    expect(r,@"const texts=state.marks.slice(0,40).map(m=>interval(m.a,m.b).toString());for(const size of [30,17,21])change({...prefs,size});change({...prefs,pages:false});change({...prefs,pages:true});return state.marks.slice(0,40).every((m,k)=>interval(m.a,m.b).toString()===texts[k])&&[...CSS.highlights.get('marked')].slice(0,40).every((r,k)=>r.toString()===texts[k])",@"highlights keep their words through reflow");

    // Only notes near the page are measured.
    expect(r,@"plain();const r=goTo(.5);state.notes=spread(200,90).map(m=>({...m,text:'t',body:'b'}));state.notes.push({id:newID(),a:point(r.i,r.start),b:point(r.i,r.start+30),text:'t',body:'here'});paintNotes();const n=calls('interval',()=>renderMargins());if(n>8||document.querySelectorAll('.pin').length<1)return [n,document.querySelectorAll('.pin').length];for(const p of [{size:28},{size:21},{pages:false},{pages:true}]){change({...prefs,...p});travel(point(r.i,r.start));if(!document.querySelectorAll('.pin').length)return p}turn(1);turn(1);turn(1);const here=noteSpan(state.notes.at(-1)),span=shownSpan();return here[1]<=span[0]",@"margin notes follow the page");
    expect(r,@"state.notes=[];paintNotes();return calls('shownSpan',()=>renderMargins())===0&&!document.querySelectorAll('.pin').length",@"no notes, no measuring");

    // The preview restyles only the selected passage and always gives its color back.
    expect(r,@"plain();const r=goTo(.3);selectedRange({a:point(r.i,r.start+2),b:point(r.i,r.start+40)});placeTail();if(tail.hidden)return 'no tail';tailHover=tail.querySelector('[data-action=highlight]');describeTail();const p=r.t.parentElement,clear=e=>/, 0\\)$|transparent/.test(getComputedStyle(e,'::selection').backgroundColor),on=book.querySelectorAll('.trial').length;if(!on||on>4||!clear(p)||clear(p.nextElementSibling)||!CSS.highlights.has('trial'))return [on,clear(p)];tailHover=tail.querySelector('[data-action=copy]');describeTail();return !clear(p)&&!book.querySelector('.trial')&&!CSS.highlights.has('trial')",@"the highlight preview stays in the passage");
    expect(r,@"tailHover=tail.querySelector('[data-action=highlight]');describeTail();tailHover.click();await frame();await frame();if(CSS.highlights.has('trial')||state.marks.length!==1)return 'kept';const r=runs[firstRun()+1];selectedRange({a:point(r.i,r.start),b:point(r.i,r.start+5)});await frame();await frame();return !book.querySelector('.trial')",@"a click leaves no preview behind");
    expect(r,@"getSelection().removeAllRanges();const r=goTo(.6);let n=0;tail.hidden=false;const old=describeTail;describeTail=()=>{n++};const b=tail.querySelector('[data-action=note]');for(const e of [b,b.firstChild,b,b.firstChild])e.dispatchEvent(new PointerEvent('pointerover',{bubbles:true}));describeTail=old;hideTail();return n===1",@"moving inside one button describes it once");

    // A size still moving lays out one chapter and then agrees with a full layout.
    expect(r,@"plain();const r=goTo(.45),here=()=>{const q=new Range();q.selectNodeContents(r.t);const b=q.getClientRects()[0];return [Math.round(b.left),Math.round(b.top)].join()};change({...prefs,size:25});const pages=lastPage,place=here();change({...original});travel(point(r.i,r.start));for(const size of [22,23,24,25])adjust({...prefs,size});const away=book.querySelectorAll('.away').length;if(away<20||here()!==place)return [away,here(),place];turn(1);turn(-1);return !book.querySelector('.away')&&lastPage===pages&&here()===place&&state.prefs.size===25||[book.querySelectorAll('.away').length,lastPage,pages,here(),place]",@"a moving size shows the same page, and a turn completes it");
    expect(r,@"adjust({...prefs,size:20});const s=flush();return !book.querySelector('.away')&&s.prefs.size===20&&!startup",@"closing mid-change saves the new size");
    expect(r,@"change({...original});const a=point(4,chapters[4].text.length-20),b=point(5,20);travel(a);selectedRange({a,b});const text=getSelection().toString();adjust({...prefs,size:26});const kept=!chapters[4].el.classList.contains('away')&&!chapters[5].el.classList.contains('away');finishLayout();return kept&&text.length>20&&getSelection().toString()===text",@"a selection across chapters survives");
    js(r,@"plain();window.r0=goTo(.45);window.p0=active;true");
    for (int i=0;i<12;i++) {[r.web setFrameSize:NSMakeSize(1024-i*8,720-i*4)];step(.016);}
    size(r,1024,720);
    expect(r,@"await new Promise(r=>setTimeout(r,350));return !book.querySelector('.away')&&!startup&&lastPage>600&&same(active,p0)",@"resizing keeps the place and finishes");

    // Figures arrive through the private scheme and nothing else does.
    expect(r,@"const i=chapters.findIndex(c=>c.plate);if(i<0)return 'no plate';travel(point(i,0));const img=chapters[i].plate;img.loading='eager';await img.decode();const b=img.getBoundingClientRect();if(img.naturalWidth!==900||b.left<0||b.right>innerWidth)return b.left;adjust({...prefs,size:30});finishLayout();const stays=capture().i===i;turn(1);const next=capture().i;turn(-1);return stays&&next===i+1&&capture().i===i",@"an image-only page loads and keeps its place");
    expect(r,@"const out=[];for(const src of ['scratch-art://book/9999','scratch-art://book/0x1','scratch-art://other/0','scratch-art://book/dir/0','scratch-art://book/0?x=1','data:image/gif;base64,R0lGODlhAQABAAAAACw=','file:///etc/hosts']){const i=new Image();out.push(await new Promise(d=>{i.onload=()=>d(src);i.onerror=()=>d('');i.src=src}))}return out.join('')===''",@"no other image source resolves");

    // A zoomed figure covers the page but leaves it live. An inert book costs about
    // 90 ms or more for every highlight on it.
    expect(r,@"plain();const i=chapters.findIndex(c=>c.plate),img=chapters[i].plate;travel(point(i,0));await img.decode();img.focus({preventScroll:true});const slow=await slowed(20,()=>img.click(),unzoom);if($('zoom').matches(':modal')||slow)return slow||'modal';const top=(x,y)=>document.elementFromPoint(x,y);if(top(4,4)!==$('zoom')||top(innerWidth-4,innerHeight-4)!==$('zoom')||!$('sheet').contains(top(innerWidth/2,innerHeight/2)))return 'uncovered';return document.activeElement===$('dismiss')",@"a zoomed figure opens at once over a highlighted book");
    expect(r,@"const at=page,key=(key,o)=>document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true,cancelable:true,...o})),inside=()=>$('zoom').contains(document.activeElement);key('Tab');if(!inside())return 'tab';key('Tab',{shiftKey:true});if(!inside())return 'back';view.focus();if(!inside())return 'focus';key('ArrowRight');key('PageDown');if(page!==at)return 'turned';const r=runs.find(prose);document.execCommand('selectAll');if(!getSelection().isCollapsed)return 'selected';getSelection().setBaseAndExtent(r.t,0,r.t,9);key('a');const notes=state.notes.length;getSelection().removeAllRanges();if(notes)return 'noted';const img=chapters[capture().i].plate;key('Escape');if($('zoom').open||document.activeElement!==img)return 'escape';img.click();$('zoom').click();const ok=!$('zoom').open&&page===at;plain();return ok",@"keys stay with a zoomed figure and closing returns to it");
    expect(r,@"const img=chapters[capture().i].plate,r=runs.findLast(prose);img.click();visit(point(r.i,r.start));const there=page;await frame();const ok=!$('zoom').open&&page===there&&capture().i===r.i&&document.activeElement===view;backOne();return ok",@"a citation closes a zoomed figure and stays at its place");
    expect(r,@"const i=chapters.findIndex(c=>c.plate),c=chapters[i],img=c.plate,a=document.createElement('a'),r=runs.findLast(prose),depth=historyStack.length;travel(point(i,0));a.dataset.ref=chapters[r.i].path.split('/').at(-1);img.replaceWith(a);a.append(img);wireLinks(a.parentElement,c.path,i);const at=page,out=[];img.click();out.push($('zoom').open&&page===at);unzoom();img.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true,cancelable:true}));out.push($('zoom').open&&page===at&&historyStack.length===depth);unzoom();a.click();out.push(!$('zoom').open&&capture().i===r.i);backOne();a.replaceWith(img);return out.every(Boolean)||out",@"a linked figure opens, and its link still works");

    // Contents covers the page too. Hidden text costs the same as an inert book.
    expect(r,@"plain();goTo(.45);const put=()=>toggleNav('Contents'),slow=await slowed(20,put,put);if(nav.hidden)return 'closed';const shut=await slowed(20,put,put),open=!nav.hidden;plain();return slow||shut||!open",@"Contents opens at once over a highlighted book");
    expect(r,@"plain();change({...original,pages:false});goTo(.5);const slow=await slowed(100,()=>{$('caption').textContent='x'},()=>{$('caption').textContent=''});const kept=()=>book.querySelectorAll('.kept').length,lot=kept();plain();return slow||(lot>1&&!kept()?true:['kept',lot,kept()])",@"a change beside a highlighted book stays quick while scrolling");

    // The docked question leaves the page where it is.
    size(r,1200,760);
    expect(r,@"plain();const r=goTo(.55);if(page<50)return page;const q=new Range();q.selectNodeContents(r.t);const before=q.getClientRects()[0].left;selectedRange({a:point(r.i,r.start),b:point(r.i,r.start+30)});askHere();const after=q.getClientRects()[0].left,room=ask.getBoundingClientRect().left;const ok=ask.classList.contains('docked')&&after===before&&after>=20&&book.getBoundingClientRect().width>0&&after+600<=room;closePanels();return ok&&q.getClientRects()[0].left===before",@"Ask docks beside the current page");

    // Agents answer in their own time without moving what is already listed.
    expect(r,@"const real=send,sent=[];send=(op,v)=>{sent.push(op)};try{getSelection().removeAllRanges();askHere();catalogs=null;loadingModels=false;openModels('');drawModels(true);const rows=()=>[...modelMenu.querySelectorAll('.list .model')],words=()=>modelMenu.querySelector('.list').textContent;if(sent.at(-1)!=='models'||!/Checking installed/.test(words()))return words();const old=rows().length;receiveModels({group:{provider:'b',label:'Bee',current:'b2',models:[{id:'b1',name:'B One'},{id:'b2',name:'B Two'}]}});const row=rows()[old];if(!/B Two/.test(row.textContent)||!/Checking other/.test(words()))return words();row.focus();receiveModels({group:{provider:'a',label:'Ay',current:'',models:[],login:'Sign in to Ay'}});receiveModels({group:{provider:'c',label:'Cee',current:'',models:[{id:'c1',name:'C One'}]}});if(document.activeElement!==row||rows()[old]!==row||!/Sign in to Ay/.test(words()))return 'moved';receiveModels({done:true});if(/Checking/.test(words())||loadingModels)return 'still checking';const s=$('modelSearch');s.value='c one';s.oninput();const found=rows().map(b=>b.title).join();s.value='zzz';s.oninput();return found==='c1'&&/No matching/.test(words())}finally{send=real;closeModels();closePanels()}",@"models appear as each agent answers");
    expect(r,@"const real=send;send=()=>{};try{catalogs=null;loadingModels=false;askHere();openModels('');drawModels(true);receiveModels({group:{provider:'b',label:'Bee',current:'',models:[]}});setDisabled(true);const reset=catalogs===null&&!loadingModels;setDisabled(false);return reset}finally{send=real;closePanels()}",@"turning Ask off forgets a partial list");

    // Nothing may keep a closed reader, its page or its book.
    reader=r;
    web=r.web;
    [r.window performClose:nil];
    r=nil;
    }
    for (int i=0;(reader || web) && i<100;i++) step(.03);
    require(!reader && !web,@"a closed reader is released at once");

    r=openBook(base,[dir stringByAppendingPathComponent:@"volume.epub"]);
    NSLog(@"Checking %@",js(r,@"JSON.stringify({pages:lastPage+1,stride,runs:runs.length,characters:doc.total})"));
    expect(r,@"return lastPage>300&&chapters[0].text.length>500000",@"one very long chapter");
    expect(r,@"goTo(.5);const p=active;adjust({...prefs,size:24});const none=!book.querySelector('.away');return none&&same(p,active)&&!startup",@"a single chapter lays out in full");
    [r.window performClose:nil];
    NSLog(@"Reader checks OK");
}

static void mouse(SBReader *r,NSEventType type,double x,double y) {
    static NSInteger number;
    if (type==NSEventTypeLeftMouseDown) ++number;
    NSEvent *event=[NSEvent mouseEventWithType:type location:[r.web convertPoint:NSMakePoint(x,r.web.isFlipped ? y : r.web.bounds.size.height-y) toView:nil]
        modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:r.window.windowNumber context:nil eventNumber:number
        clickCount:type==NSEventTypeLeftMouseDown || type==NSEventTypeLeftMouseUp pressure:type==NSEventTypeLeftMouseUp ? 0 : 1];
    if (type==NSEventTypeLeftMouseDown) [r.web mouseDown:event];
    else if (type==NSEventTypeLeftMouseUp) [r.web mouseUp:event];
    else if (type==NSEventTypeLeftMouseDragged) [r.web mouseDragged:event];
    else for (NSTrackingArea *area in r.web.trackingAreas)
        if (area.owner!=r.web && [area.owner respondsToSelector:@selector(mouseMoved:)]) {[(id)area.owner mouseMoved:event];break;}
}
static double middle(NSArray *values) {
    NSArray *sorted=[values sortedArrayUsingSelector:@selector(compare:)];
    return sorted.count ? [sorted[sorted.count/2] doubleValue] : NAN;
}
// Real pointer events, timed from the event to the frame that shows its result.
static NSDictionary *pointer(SBReader *r) {
    NSMutableDictionary *times=[NSMutableDictionary dictionary];
    for (NSString *key in @[@"drag",@"tail",@"hover",@"click"]) times[key]=[NSMutableArray array];
    js(r,@"window.seen={};for(const t of ['mousemove','pointerup','click'])window.addEventListener(t,async e=>{const x=t+(t==='mousemove'?Math.round(e.clientX*4)/4:'');seen[x]=0;seen[x]=await frame()},true);true");
    double (^shown)(NSString *,double)=^double(NSString *key,double sent){
        for (int i=0;i<400;i++) {
            double at=[js(r,[NSString stringWithFormat:@"window.seen['%@']||0",key]) doubleValue];
            if (at) return at-sent;
            step(.005);
        }
        return NAN;
    };
    // WebKit holds back about one synthetic event in forty until the next one.
    // Repeat such a pass instead of timing the wait.
    int done=0;
    for (int attempt=0;done<4 && attempt<16;attempt++) {
        NSArray *line=run(r,[NSString stringWithFormat:@"plain();goTo(%f);await new Promise(r=>setTimeout(r,350));const v=view.getBoundingClientRect();for(let k=firstRun();k<runs.length;k++){const q=new Range();q.selectNodeContents(runs[k].t);if(!prose(runs[k]))continue;const b=[...q.getClientRects()].find(b=>b.width>260&&b.left>=v.left&&b.right<=v.right&&b.top>=v.top+60&&b.bottom<v.bottom-80);if(b)return [b.left+20,(b.top+b.bottom)/2,b.left+220]}",.1+attempt%5*.1]);
        if (![line isKindOfClass:NSArray.class]) continue;
        double x=[line[0] doubleValue],y=[line[1] doubleValue],end=[line[2] doubleValue];
        NSMutableArray *drags=[NSMutableArray array];
        mouse(r,NSEventTypeLeftMouseDown,x,y);step(.03);
        for (int k=1;k<=6;k++) {
            double at=round(x+(end-x)*k/6);
            js(r,@"seen={};true");
            // Land anywhere within a frame, not always just before one.
            step(.002*(k*5%9));
            double sent=now();
            mouse(r,NSEventTypeLeftMouseDragged,at,y);
            [drags addObject:@(shown([NSString stringWithFormat:@"mousemove%g",at],sent))];
        }
        double sent=now();
        mouse(r,NSEventTypeLeftMouseUp,end,y);
        double tail=shown(@"pointerup",sent);
        if (isnan(tail)) {mouse(r,NSEventTypeLeftMouseUp,end,y);step(.2);continue;}
        NSArray *button=run(r,@"await frame();if(tail.hidden)return null;const b=tail.querySelector('[data-action=highlight]').getBoundingClientRect();return [Math.round(b.left+b.width/2),b.top+b.height/2]");
        require([button isKindOfClass:NSArray.class],@"the Tail follows a real drag");
        double bx=[button[0] doubleValue],by=[button[1] doubleValue];
        mouse(r,NSEventTypeMouseMoved,bx,by+70);step(.1);
        js(r,@"seen={};true");
        sent=now();
        mouse(r,NSEventTypeMouseMoved,bx,by);
        double hover=shown([NSString stringWithFormat:@"mousemove%g",bx],sent);
        if (isnan(hover)) continue;
        require([js(r,@"CSS.highlights.has('trial')&&!!book.querySelector('.trial')") boolValue],@"hover previews the highlight");
        sent=now();
        mouse(r,NSEventTypeLeftMouseDown,bx,by);mouse(r,NSEventTypeLeftMouseUp,bx,by);
        double click=shown(@"click",sent);
        if (isnan(click)) {mouse(r,NSEventTypeLeftMouseUp,bx,by);step(.2);continue;}
        require([js(r,@"state.marks.length===1&&getSelection().isCollapsed") boolValue],@"a click highlights the passage");
        for (NSNumber *ms in drags) if (!isnan(ms.doubleValue)) [times[@"drag"] addObject:ms];
        [times[@"tail"] addObject:@(tail)];
        [times[@"hover"] addObject:@(hover)];
        [times[@"click"] addObject:@(click)];
        ++done;
        step(.35);
    }
    require(done==4,@"enough pointer passes");
    return times;
}
static BOOL timings(NSString *base,NSArray<NSString *> *books,double limit) {
    printf("%-10s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s  %s\n","book","pages","open","drag","tail","hover","click","turn","mark","notes","list","size","full","relaid","app MiB over opens");
    BOOL met=YES;
    for (NSUInteger b=0;b<books.count;b++) @autoreleasepool {
        NSString *name=books[b].lastPathComponent.stringByDeletingPathExtension;
        if (![@[@"complex",@"volume",@"long"] containsObject:name]) name=[NSString stringWithFormat:@"book %lu",b+1];
        NSMutableArray *opens=[NSMutableArray array],*sizes=[NSMutableArray array];
        NSDictionary *moves,*js1;
        int pages=0;
        for (int i=0;i<8;i++) @autoreleasepool {
            SBReader *r=[SBReader new];
            r.base=base;[readers addObject:r];
            [r show:nil picker:NO];isolate(r);
            while (!r.ready) step(.002);
            step(.03);
            js(r,tools);settleFocus(r);
            js(r,@"{const old=begin;begin=d=>{old(d);window.opened=0;frame().then(t=>window.opened=t)}};true");
            double began=now();
            [r open:books[b] expected:nil];
            for (int k=0;k<4000 && ![js(r,@"window.opened&&!startup") boolValue];k++) step(.005);
            [opens addObject:@([js(r,@"window.opened||0") doubleValue]-began)];
            [sizes addObject:@(footprint())];
            if (!i) {
                size(r,1024,720);
                js(r,@"plain();true");
                pages=[js(r,@"lastPage+1") intValue];
                js1=run(r,@"const o={},T=async(n,f)=>{const a=[];for(let i=0;i<n;i++){const t=performance.now();f(i);await frame();a.push(performance.now()-t)}return median(a)};goTo(.4);o.turn=await T(20,()=>turn(1));"
                    "state.marks=spread(500,70).map(m=>({...m,kind:'Highlight',label:'x'}));paintMarks();const k=runs[firstRun()+1];const sel=i=>({a:point(k.i,k.start+i),b:point(k.i,k.start+i+1)});o.mark=await T(8,i=>{state.marks.push({id:newID(),kind:'Highlight',...sel(i),label:'x'});paintMarks();syncNavigation();persist()});"
                    "state.notes=spread(200,90).map(m=>({...m,text:'t',body:'b'}));paintNotes();o.notes=await T(16,i=>turn(i%2?-1:1));o.list=await T(8,()=>toggleNav('Contents'));plain();goTo(.5);await frame();"
                    "const a=[];for(let i=0;i<16;i++){const t=performance.now();adjust({...prefs,size:18+i%8});await frame();a.push(performance.now()-t)}o.size=median(a);const t=performance.now();finishLayout();o.full=performance.now()-t;o.relaid=(()=>{const t=performance.now();change({...prefs,size:21});return performance.now()-t})();return o");
                require([js1 isKindOfClass:NSDictionary.class],@"timings on this book");
                js(r,@"state.prefs={...original};true");
                moves=pointer(r);
                js(r,@"plain();state.threads=[];true");
            }
            [r.window performClose:nil];
            for (int k=0;!r.closed && k<400;k++) step(.01);
            r=nil;step(.1);
        }
        require(pages>100,@"timings need a real book");
        double drag=middle(moves[@"drag"]),tail=middle(moves[@"tail"]),hover=middle(moves[@"hover"]),click=middle(moves[@"click"]);
        NSMutableArray *mib=[NSMutableArray array];
        for (NSNumber *size in sizes) [mib addObject:[NSString stringWithFormat:@"%.0f",size.doubleValue]];
        printf("%-10s %6d %6.0f %6.0f %6.0f %6.0f %6.0f %6.0f %6.0f %6.0f %6.0f %6.0f %6.0f %6.0f  %s\n",name.UTF8String,pages,middle(opens),drag,tail,hover,click,
            [js1[@"turn"] doubleValue],[js1[@"mark"] doubleValue],[js1[@"notes"] doubleValue],[js1[@"list"] doubleValue],[js1[@"size"] doubleValue],[js1[@"full"] doubleValue],[js1[@"relaid"] doubleValue],
            [mib componentsJoinedByString:@" "].UTF8String);
        fflush(stdout);
        if (limit>0) for (NSNumber *ms in @[@(drag),@(tail),@(hover),@(click)]) if (!(ms.doubleValue<=limit)) met=NO;
    }
    return met;
}

int main(int argc,char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        stayBehind();
        [NSApp finishLaunching];
        // Events and focus reach the test window without activating it.
        for (NSString *name in @[@"isKeyWindow",@"isMainWindow"])
            method_setImplementation(class_getInstanceMethod(NSWindow.class,NSSelectorFromString(name)),(IMP)yes);
        readers=[NSMutableSet set];
        looks=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@"tools/book-looks.json"] options:0 error:nil];
        recentModels=@[@{@"provider":@"fixture",@"label":@"Offline",@"model":@"fixture",@"name":@"Fixture"}];
        // worker, private directory, limit, then the books. No book runs the checks.
        NSArray<NSString *> *args=NSProcessInfo.processInfo.arguments;
        NSString *base=[args[2] stringByAppendingPathComponent:@"notes.json"];
        if (args.count==4) {checks(base,args[2]);return 0;}
        double limit=args[3].doubleValue;
        if (timings(base,[args subarrayWithRange:NSMakeRange(4,args.count-4)],limit)) return 0;
        fprintf(stderr,"A pointer response took longer than %g ms.\n",limit);
        return 1;
    }
}
