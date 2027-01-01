// Compile and run via tools/test-reader. Uses a private catalog and the real worker.
#define SCRATCH_BOOK_TEST 1
#import "../src/macos/reader/reader.m"
void *blood_mac_nswindow(uint64_t host){return NULL;}

BOOL scratch_book_event(NSWindow *origin,int64_t kind,int64_t ticket){return NO;}
static void require(BOOL value, NSString *what) {
    if (!value) { NSLog(@"Reader test failed: %@",what); exit(1); }
}
static void pump(double seconds) {
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:seconds];
    while (until.timeIntervalSinceNow>0) {
        NSEvent *event=[NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]
            inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event) [NSApp sendEvent:event];
    }
}
static id js(SBReader *r, NSString *source) {
    __block id result; __block BOOL done=NO;
    [r.web evaluateJavaScript:source completionHandler:^(id value,NSError *error){
        if(error) NSLog(@"JS: %@",error);
        if([value isKindOfClass:NSArray.class]) NSLog(@"%@",value);
        result=value; done=YES;
    }];
    for(int i=0;!done && i<300;i++)pump(.02);
    require(done,source); return result;
}
static SBReader *start(NSString *base,NSString *path) {
    SBReader *r=[SBReader new];
    r.base=base;
    [readers addObject:r];
    [r show:path picker:NO];r.window.alphaValue=.01;[r.window orderFront:nil];
    for(int i=0;!r.record[@"state"][@"anchor"] && i<250;i++) pump(.04);
    for(int i=0;i<150 && ![js(r,@"!!doc&&!startup") boolValue];i++)pump(.03);
    require(r.record[@"state"][@"anchor"]!=nil,@"first presentation");
    return r;
}
int main(int argc,char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        readers=[NSMutableSet set];
        NSString *dir=NSProcessInfo.processInfo.arguments[2];
        NSString *base=[dir stringByAppendingPathComponent:@"notes.json"];
        NSString *file=[dir stringByAppendingPathComponent:@"long.epub"];
        NSString *moved=[dir stringByAppendingPathComponent:@"moved.epub"];
        if (argc==4) {
            SBReader *reader=start(base,NSProcessInfo.processInfo.arguments[3]);
            require([js(reader,@"(()=>{const last=runs.at(-1);const p=point(last.i,last.start);travel(p);const r=new Range();r.selectNodeContents(last.t);return Array.from(r.getClientRects()).some(b=>b.left>=0&&b.left<innerWidth)})()") boolValue],@"last passage");
            require(!reader.captured && !reader.request,@"no provider access");
            [reader.window performClose:nil];pump(.25);
            return 0;
        }
        SBReader *r=start(base,file);
        require([js(r,@"chapters.length") intValue]==40,@"spine order");
        NSString *shot=NSProcessInfo.processInfo.environment[@"READER_SNAPSHOT"];
        if (shot) {
            __block BOOL done=NO;
            [r.web takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image, NSError *error){
                NSBitmapImageRep *rep=[NSBitmapImageRep imageRepWithData:image.TIFFRepresentation];
                [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:shot atomically:YES];
                done=YES;
            }];
            for(int i=0;!done && i<250;i++) pump(.02);
            require(done,@"snapshot deadline");
        }
        NSLog(@"Checking %d pages",[js(r,@"lastPage+1") intValue]);
        require([js(r,@"(()=>{let last=-1;for(let i=0;i<=lastPage;i++){goPage(i);const p=capture(),x=chapters[p.i].start+offsetOf(p);if(x<=last)return [i,last,x];last=x}return true})()") isEqual:@YES],@"every page advances");
        require([js(r,@"(()=>{const range=new Range();range.selectNodeContents(runs.at(-1).t);const end=Array.from(range.getClientRects()).at(-1);return end.left>=0&&end.right<=view.clientWidth})()") boolValue],@"last line reachable");
        require([js(r,@"(()=>{let last=Infinity;for(let i=lastPage;i>=0;i--){goPage(i);const p=capture(),x=chapters[p.i].start+offsetOf(p);if(x>=last)return false;last=x}return true})()") boolValue],@"every reverse turn retreats");
        js(r,@"startup=false;change({...prefs,pages:false});restore(point(2,520));settle();true");
        pump(.7);
        require([r.record[@"state"][@"anchor"][@"byte"] intValue]>390,@"resume inside sentence");
        require([r.record[@"state"][@"anchor"][@"i"] intValue]==2,@"cross chapter");
        [r.window performClose:nil];pump(.4);
        require(r.closed,@"close");
        require([NSFileManager.defaultManager moveItemAtPath:file toPath:moved error:nil],@"move");
        SBReader *again=start(base,moved);
        require([again.record[@"state"][@"anchor"][@"i"] intValue]==2,@"resume");
        require([again.store.recent count]==1,@"one edition");
        require(![NSFileManager.defaultManager fileExistsAtPath:base],@"no note writes");
        [again.window close];
        NSString *platePath=[dir stringByAppendingPathComponent:@"plate.epub"];
        SBReader *plate=start(base,platePath);
        require([js(plate,@"change({...prefs,pages:true});restore(point(1,0));settle();!chapters[1].text.trim()&&chapters[1].el.querySelector('img').getBoundingClientRect().width>0&&snapshot().anchor.i===1") boolValue],@"capture illustration between text sections");
        require([js(plate,@"change({...prefs,size:26});capture().i===1") boolValue],@"illustration survives reflow");
        [plate.window performClose:nil];pump(.4);
        plate=start(base,platePath);
        require([js(plate,@"active.i===1&&capture().i===1") boolValue],@"resume on illustration");
        [plate.window close];
        for (NSString *name in @[@"demo.epub",@"two.epub"]) {
            SBReader *demo=start(base,[dir stringByAppendingPathComponent:name]);
            require([js(demo,@"outline[0].title") isEqual:@"Part 1"],@"EPUB 2/3 table of contents");
            require([js(demo,@"book.querySelector('a').click();$('preview').textContent") containsString:@"meander"],@"nonlinear note");
            require([js(demo,@"closePanels();openNav('Find');const q=nav.querySelector('input');q.value='Mara';q.oninput();!nav.textContent.includes('Mara')&&hits.length===1") boolValue],@"unread search result hidden");
            require([js(demo,@"hits[0].click();hits[0].click();active.i>0&&snapshot().anchor.i===0&&!state.coverage.length") boolValue],@"visiting never earns progress");
            require([js(demo,@"returnHome();selectedRange({a:point(0,2),b:point(0,7)});mark('Highlight');state.marks.length===1&&active.i===0") boolValue],@"select and highlight");
            require([js(demo,@"book.querySelector('img').src.startsWith('data:image/png')") boolValue],@"safe local figure");
            require([js(demo,@"(()=>{const a=point(0,20);active=a;restore(a);selectedRange({a,b:point(0,31)});const text=getSelection().toString();for(let i=0;i<200;i++)change({...prefs,pages:i%2===0,size:i%3?21:42});return !!text&&getSelection().toString()===text&&same(active,a)})()") boolValue],@"200 reflows preserve selection");
            require([js(demo,@"change({...prefs,pages:false});travel(point(0,0));visibleText().length>0") boolValue],@"scroll coverage");
            js(demo,@"book.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));selectedRange({a:point(0,0),b:point(0,8)});true");
            pump(.12);
            require([js(demo,@"!getSelection().isCollapsed&&$('selection').hidden") boolValue],@"no selection menu during drag");
            js(demo,@"book.dispatchEvent(new PointerEvent('pointerup',{bubbles:true}));true");
            pump(.12);
            require([js(demo,@"(()=>{const m=$('selection').getBoundingClientRect(),r=getSelection().getRangeAt(0).getClientRects()[0];return m.width>0&&m.left>=0&&m.right<=innerWidth&&Math.abs(m.top-r.bottom-8)<1})()") boolValue],@"menu opens beside selection on release");
            require([js(demo,@"(()=>{const text=chapters[0].text;for(let i=0;i+4<text.length;i+=4){const r=interval(point(0,i),point(0,i+4));if(!r)continue;const line=r.getBoundingClientRect();if(line.top<160||line.bottom>innerHeight-100)continue;book.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));getSelection().setBaseAndExtent(r.endContainer,r.endOffset,r.startContainer,r.startOffset);book.dispatchEvent(new PointerEvent('pointerup',{bubbles:true}));const m=$('selection').getBoundingClientRect();return m.width>0&&Math.abs(line.top-m.bottom-8)<1}return false})()") boolValue],@"reverse drag opens above visible text");
            require([js(demo,@"visit(point(2,0));$('adopt').click();visit(point(4,0));backOne();!originPoint&&snapshot().anchor.i===2") boolValue],@"back after adopting");
            require([js(demo,@"selectedRange({a:point(0,0),b:point(0,8)});editNote();let field=$('notes').querySelector('textarea');field.value='PRIVATE_NOTE';field.oninput();leaveNote();notebook();state.notes.length===1") boolValue],@"one annotation");
            NSSize original=demo.web.bounds.size;
            for (int width=0;width<2;width++) {
                if (width) [demo.window setContentSize:NSMakeSize(480,original.height)];
                js(demo,@"closePanels();getSelection().removeAllRanges();travel(point(0,0));true");
                pump(.15);
                require([js(demo,@"(()=>{renderMargins();const p=document.querySelector('.pin'),r=p.getBoundingClientRect();return p.getAttribute('aria-label')==='Open margin note'&&!p.textContent&&p.querySelector('svg')&&r.width>0&&r.left>=book.getBoundingClientRect().right+4&&r.right<=innerWidth})()") boolValue],@"margin note stays in gutter");
            }
            require([js(demo,@"(()=>{state.notes.push(state.notes[0]);renderMargins();state.notes.pop();const p=document.querySelector('.pin');return p.textContent==='2'&&p.getBoundingClientRect().left>book.getBoundingClientRect().right})()") boolValue],@"stacked notes use a gutter count");
            [demo.window setContentSize:original];pump(.12);
            require([js(demo,@"closePanels();getSelection().removeAllRanges();travel(point(0,0));state.coverage=[[0,0,chapters[0].text.length]];askHere();thread.draft='Who planted the willows?';reviewQuestion('visited');!!review") boolValue],@"local review");
            require(!demo.request && !demo.captured,@"review never sends");
            require([js(demo,@"compose();thread.draft='Who planted the willows?';sendQuestion();!!review&&!busy&&(sendQuestion(),!!busy)") boolValue],@"first ask");
            require(demo.captured.length && ![demo.captured containsString:@"Mara"] && ![demo.captured containsString:@"PRIVATE_NOTE"],@"bounded request");
            [demo answer:demo.request result:@{@"answer":@"Not supported",@"sources":@[]}];
            require([js(demo,@"thread.turns[0].status==='unsupported'") boolValue],@"unsupported answer");
            require([js(demo,@"state.whole=true;invalidate();thread.draft='Who planted the willows?';reviewQuestion('whole');review.excerpts.some(x=>x.text.includes('Mara'))") boolValue],@"whole-book evidence");
            require([js(demo,@"(()=>{const idx=review.excerpts.findIndex(x=>x.text.includes('Mara'));Array.from(ask.querySelectorAll('button')).filter(b=>b.textContent==='Remove excerpt')[idx].click();compose();sendQuestion();return !busy&&!!review&&!review.excerpts.some(x=>x.text.includes('Mara'))})()") boolValue],@"removed text stays excluded on cancel");
            require([js(demo,@"sendQuestion();!!busy") boolValue],@"send reviewed");
            require(![demo.captured containsString:@"Mara"],@"removed excerpt absent");
            NSString *old=demo.request;
            js(demo,@"state.whole=false;invalidate();true");
            [demo answer:old result:@{@"answer":@"stale"}];
            require([js(demo,@"!busy&&thread.turns.at(-1).status==='interrupted'") boolValue],@"late response discarded");
            require([js(demo,@"(()=>{const i=chapters.findIndex(c=>c.text.includes('Mara')),a=point(i,0),b=point(i,chapters[i].text.length);const t={id:newID(),a,b,turns:[],draft:'trees'};exceptionThread=t.id;const first=freeze(t,'visited');invalidate();const later=freeze(t,'visited');return outgoing(first).includes('Mara')&&!outgoing(later).includes('Mara')})()") boolValue],@"no re-pinning of unread text after reset");
            if ([name isEqual:@"demo.epub"]) {
                for (int i=0;i<40;i++) {
                    require([js(demo,@"thread.draft='Where are the trees?';sendQuestion();!!busy") boolValue],@"direct send");
                    NSDictionary *outgoing=[NSJSONSerialization JSONObjectWithData:[demo.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
                    NSDictionary *ex=[outgoing[@"excerpts"] firstObject];
                    require(ex && ![demo.captured containsString:@"Mara"],@"no broad history");
                    [demo answer:demo.request result:@{@"answer":@"See the passage.",@"sources":@[@{@"id":ex[@"id"],@"quote":i==0?@"invented":ex[@"text"]}]}];
                    require([js(demo,i==0?@"thread.turns.at(-1).status==='unsupported'":@"thread.turns.at(-1).status==='verified'") boolValue],@"only verbatim evidence");
                }
            }
            demo.model=@{};
            js(demo,@"thread.draft='Unsent';useModel(null);compose();true");
            for(int i=0;!demo.catalogs && i<200;i++)pump(.025);
            require(demo.catalogs.count==1 && [demo.catalogs[0][@"provider"] isEqual:@"codex"],@"isolated mock catalog");
            require([js(demo,@"$('modelSearch').value='studio/one';$('modelSearch').oninput();ask.querySelector('.models button').click();true") boolValue],@"first use model picker");
            pump(.12);
            require([js(demo,@"provider==='Codex · One'&&ask.querySelector('textarea').value==='Unsent'&&!thread.turns.some(eligible)") boolValue],@"model switch keeps draft and excludes prior history");
            require([js(demo,@"thread.draft='Where are the trees?';sendQuestion();!!busy") boolValue],@"send via chosen model");
            [demo bridge:@{@"op":@"ask",@"provider":demo.model[@"provider"],@"model":demo.model[@"model"],@"wire":demo.captured} catalog:NO];
            for(int i=0;demo.request && i<200;i++)pump(.025);
            require([js(demo,@"thread.turns.at(-1).status==='verified'&&thread.turns.at(-1).answer==='By the bank.'") boolValue],@"mock answer through native bridge");
            js(demo,@"thread.saved=true;thread.draft='Unsent';persist();true");
            [demo.window performClose:nil];pump(.4);
            SBReader *reopened=start(base,[dir stringByAppendingPathComponent:name]);
            require([js(reopened,@"state.threads.some(t=>t.saved&&t.draft==='Unsent')&&!busy&&state.notes[0].body==='PRIVATE_NOTE'") boolValue],@"draft and margin survived");
            require([js(reopened,@"(()=>{const old=state;state={threads:[{}]};validateState();const locked=readOnly&&flush()===null;state=old;return locked})()") boolValue],@"malformed thread locks recovery");
            [reopened.window close];pump(.15);
            reopened=start(base,[dir stringByAppendingPathComponent:name]);
            js(reopened,@"send('forget');true");pump(.15);
            require(reopened.closed&&![reopened.store load:reopened.edition].count,@"forget stays deleted");
        }
        NSLog(@"Reader OK");
    }
}
