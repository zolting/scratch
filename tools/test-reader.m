// Compile and run via tools/test-reader. Uses a private catalog and the real worker.
#define SCRATCH_BOOK_TEST 1
#import "../src/macos/reader/reader.m"
#import <objc/runtime.h>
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
    __block id result; __block BOOL done=NO,threw=NO;
    [r.web evaluateJavaScript:source completionHandler:^(id value,NSError *error){
        if(error) {threw=YES;NSLog(@"JS: %@",error);}
        if([value isKindOfClass:NSArray.class]) NSLog(@"%@",value);
        result=value; done=YES;
    }];
    for(int i=0;!done && i<300;i++)pump(.02);
    require(done && !threw,source); return result;
}
static void replace(Class type,SEL name,id block) {
    Method method=class_getInstanceMethod(type,name);
    if (method) class_replaceMethod(type,name,imp_implementationWithBlock(block),method_getTypeEncoding(method));
}
// Tests run while someone works on this Mac. Keep every window behind theirs and
// never take the keyboard. macOS also activates a new app at its first window unless
// its activation policy is Prohibited.
static void stayBehind(void) {
    for (NSString *name in @[@"orderFront:",@"makeKeyAndOrderFront:"])
        replace(NSWindow.class,NSSelectorFromString(name),^(NSWindow *w,id sender){[w orderBack:sender];});
    replace(NSWindow.class,@selector(orderFrontRegardless),^(NSWindow *w){[w orderBack:nil];});
    replace(NSWindow.class,@selector(makeKeyWindow),^(NSWindow *w){});
    replace(NSApplication.class,NSSelectorFromString(@"activate"),^(id app){});
    replace(NSApplication.class,NSSelectorFromString(@"activateIgnoringOtherApps:"),^(id app,BOOL others){});
}
// Show a window without taking part in the desktop around it. It must not catch
// the pointer, stop painting when covered or react when another app is focused.
static void isolate(SBReader *r) {
    r.window.alphaValue=.01;r.window.ignoresMouseEvents=YES;r.window.hasShadow=NO;
    r.window.animationBehavior=NSWindowAnimationBehaviorNone;[r.window orderBack:nil];
    SEL occlusion=NSSelectorFromString(@"_setWindowOcclusionDetectionEnabled:");
    if ([r.web respondsToSelector:occlusion]) ((void (*)(id,SEL,BOOL))[r.web methodForSelector:occlusion])(r.web,occlusion,NO);
}
static void settleFocus(SBReader *r) {
    js(r,@"for(const t of ['blur','focus'])window.addEventListener(t,e=>{if(e.target===window&&e.isTrusted)e.stopImmediatePropagation()},true);true");
}
static SBReader *start(NSString *base,NSString *path) {
    SBReader *r=[SBReader new];
    r.base=base;
    [readers addObject:r];
    [r show:path picker:NO];isolate(r);
    for(int i=0;!r.record[@"state"][@"anchor"] && i<250;i++) pump(.04);
    for(int i=0;i<150 && ![js(r,@"!!doc&&!startup") boolValue];i++)pump(.03);
    require(r.record[@"state"][@"anchor"]!=nil,@"first presentation");
    settleFocus(r);
    return r;
}
// Saving and closing take longer on a busy machine. Wait for them, not for a fixed time.
static void until(BOOL (^done)(void),NSString *what) {
    for (int i=0;i<500 && !done();i++) pump(.02);
    require(done(),what);
}
// A check that returns text instead of true says what it saw.
static void check(SBReader *r,NSString *source,NSString *what) {
    id got=js(r,source);
    if ([got isKindOfClass:NSString.class]) NSLog(@"Saw %@",got);
    require(![got isKindOfClass:NSString.class] && [got boolValue],what);
}
// AppKit can constrain a window to the runner's desktop. Test the requested
// WebKit viewport even on small screens and wait for the reader's reflow.
static void size(SBReader *r,CGFloat w,CGFloat h) {
    NSSize target=NSMakeSize(w,h);
    // The page has its new size a moment before it hears of it and lays itself out again.
    js(r,@"window.sized||(window.sized=(addEventListener('resize',()=>{window.sized=innerWidth+'x'+innerHeight}),innerWidth+'x'+innerHeight));true");
    [r.window setContentSize:target];
    if (!NSEqualSizes(r.web.bounds.size,target)) [r.web setFrameSize:target];
    NSString *ready=[NSString stringWithFormat:@"window.sized==='%.0fx%.0f' && !startup && (!doc || !prefs.pages || stride===view.clientWidth)",w,h];
    for (int i=0;i<300;i++) {
        pump(.03);
        if ([js(r,ready) boolValue]) return;
    }
    NSLog(@"Viewport wanted %@, got %@",NSStringFromSize(target),js(r,@"JSON.stringify({innerWidth,innerHeight,startup,stride})"));
    require(NO,@"reader viewport settled");
}
// Real key events, so default actions such as a new line are covered too.
static void key(SBReader *r,NSString *chars,unsigned short code,NSEventModifierFlags flags) {
    [r.window makeFirstResponder:r.web];
    int sent=[js(r,@"if(!window.keysUp){window.keysUp=1;window.addEventListener('keyup',()=>window.keysUp++,true)}window.keysUp") intValue];
    for (NSNumber *type in @[@(NSEventTypeKeyDown),@(NSEventTypeKeyUp)])
        [r.window sendEvent:[NSEvent keyEventWithType:type.unsignedIntegerValue location:NSZeroPoint modifierFlags:flags
            timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:r.window.windowNumber context:nil
            characters:chars charactersIgnoringModifiers:chars isARepeat:NO keyCode:code]];
    // macOS looks at each key first, which can take a while on a busy machine.
    for (int i=0;i<250 && !r.closed && [js(r,@"window.keysUp") intValue]<=sent;i++) pump(.02);
    pump(.06);
}
static NSString *passages=@"window.pick=(from,to,i=0)=>{const t=chapters[i].text,x=t.indexOf(from),y=t.indexOf(to,x)+to.length;getSelection().removeAllRanges();selectedRange({a:point(i,x),b:point(i,y)});placeTail();return tail.hidden?'hidden':tail.dataset.place};"
    "window.touches=b=>tailPage.selected.some(r=>overlaps({left:b.left,right:b.right,top:b.top+1,bottom:b.bottom-1},r));"
    "window.inside=e=>{const b=e.getBoundingClientRect();return b.width>0&&b.left>=0&&b.top>=0&&b.right<=innerWidth&&b.bottom<=innerHeight};"
    "window.type=(text,all)=>{question.focus();if(all)question.select();document.execCommand('insertText',false,text)};"
    "state.coverage=[[0,0,chapters[0].text.length]];true";
static void selectionTail(SBReader *r) {
    js(r,passages);
    // Every size, spacing, palette and width keeps the Tail clear of the selection.
    for (NSNumber *width in @[@1060,@480,@1400]) {
        size(r,width.doubleValue,800);
        for (NSNumber *flow in @[@"true",@"false"])
            check(r,[NSString stringWithFormat:@"(()=>{for(const size of [14,21,42])for(const lead of [1.25,1.5,2]){change({...prefs,pages:%@,size,lead,theme:size%%3});travel(point(0,0));for(const [from,to] of [['A river leaves','in the trees.'],['willows ran','long arc'],['In April','October'],['By','June']]){pick(from,to);if(tail.hidden)continue;const b=tail.getBoundingClientRect();if(!inside(tail)||touches(b))return false;if(tail.dataset.place==='line'&&tailPage.blocked.some(q=>overlaps({left:b.left,right:b.right,top:b.top+1,bottom:b.bottom-1},q)))return false}}return true})()",flow],[NSString stringWithFormat:@"tail placement at %@",width]);
    }
    size(r,1060,800);
    js(r,@"change({...prefs,pages:true,size:21,lead:1.5,theme:0});travel(point(0,0));showTarget({name:'River walks',status:5});true");
    check(r,@"pick('A river leaves','in the trees.')==='line'&&Math.abs(tailSpot.left-tailPage.last.right-4)<.1&&tailSpot.top>tailPage.first.bottom",@"tail continues a wrapped line");
    check(r,@"['above','below'].includes(pick('willows ran','long arc'))",@"tail leaves following words alone");
    check(r,@"Array.from(tail.querySelectorAll('button:not([hidden])')).map(b=>b.getAttribute('aria-label')).join()==='Highlight,Note,Quote to River walks,Copy with source,Define,Ask'",@"six named actions in order");
    check(r,@"!tail.innerText.trim()",@"no permanent labels");
    // Keyboard focus names an action, keeps the selection and moves nothing.
    check(r,@"(()=>{pick('A river leaves','in the trees.');const text=getSelection().toString(),lefts=()=>Array.from(tail.querySelectorAll('button')).map(b=>b.getBoundingClientRect().left).join(),was=lefts(),list=tail.querySelectorAll('button');list[0].focus();list[0].dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight',bubbles:true}));list[1].dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight',bubbles:true}));return document.activeElement===quoteButton&&getSelection().toString()===text&&lefts()===was})()",@"keyboard keeps the selection");
    pump(.15);
    check(r,@"!tail.hidden&&document.activeElement===quoteButton&&getSelection().toString().startsWith('A river')&&(tailHover=quoteButton,describeTail(),tailLabel.textContent==='Quote to River walks⌘ ↩')&&!tailTrace.hidden",@"focus reveals the destination and a trace");
    check(r,@"(()=>{const before=JSON.stringify(state);tailHover=null;describeTail();if(tailTrace.hidden===quoteButton.matches(':focus-visible'))return false;quoteButton.blur();pick('A river leaves','in the trees.');for(const b of tail.querySelectorAll('button')){tailHover=b;describeTail()}tailHover=tail.querySelector('[data-action=highlight]');describeTail();const on=CSS.highlights.has('trial');tailHover=null;describeTail();return on&&!CSS.highlights.has('trial')&&tailTrace.hidden&&JSON.stringify(state)===before})()",@"previews never change saved data");
    check(r,@"(()=>{const name='<b>Projects</b> / River restoration / Field notebook for the long October walk, second draft';showTarget({name,status:5});tailHover=quoteButton;describeTail();return tailLabel.hidden&&tailTip.textContent.startsWith('Quote to '+name)&&!tailTip.querySelector('b')&&inside(tailTip)&&!touches(tailTip.getBoundingClientRect())})()",@"a long destination is shown in full as text");
    check(r,@"showTarget({name:'',status:5});tailHover=quoteButton;describeTail();const none=quoteButton.getAttribute('aria-label')==='Choose insertion point'&&tailTrace.hidden;tailHover=null;none",@"no destination, no quote preview");
    check(r,@"(()=>{setDisabled(true);placeTail();const four=tail.getBoundingClientRect().width===146;setDisabled(false);placeTail();return four&&tail.getBoundingClientRect().width===178})()",@"Ask off leaves four actions");
    // In one go: a selection event still on its way would place it again.
    check(r,@"window.dispatchEvent(new PointerEvent('pointercancel'));tail.hidden&&!getSelection().isCollapsed",@"cancel hides the tail only");
    js(r,@"pick('A river leaves','in the trees.');window.dispatchEvent(new Event('blur'));window.left=tail.hidden;window.dispatchEvent(new Event('focus'));true");pump(.15);
    check(r,@"left&&!tail.hidden&&getSelection().toString().startsWith('A river')",@"the tail returns with its window");
    js(r,@"pick('A river leaves','in the trees.');change({...prefs,size:30});true");pump(.15);
    check(r,@"!tail.hidden&&!touches(tail.getBoundingClientRect())",@"tail follows a reflow");
    js(r,@"tail.querySelector('[data-action=highlight]').click();true");pump(.1);
    check(r,@"state.marks.length===1&&tail.hidden",@"highlight from the tail");
    [r.window performClose:nil];pump(.3);
}
// The last model used is the default everywhere. Agents favorites cover the first time.
static void modelDefault(NSString *base,NSString *path,NSString *other) {
    NSArray *saved=recentModels;
    NSString *file=[base stringByAppendingString:@".model-favorites"];
    recentModels=nil;
    SBReader *r=start(base,path);
    check(r,@"!provider&&!quickModels.length",@"no model to begin with");
    js(r,@"askHere();true");
    check(r,@"$('modelChoice').hidden&&$('submitQuestion').textContent==='Choose a model'",@"one way to choose the first model");
    js(r,@"question.focus();document.execCommand('insertText',false,'Why?');true");
    key(r,@"\r",36,0);
    check(r,@"askView==='compose'&&question.value==='Why?\\n'",@"Return adds a line before a model is chosen");
    key(r,@"\r",36,NSEventModifierFlagCommand);
    check(r,@"modelsOpen()&&allModels&&askView==='compose'&&document.activeElement===$('modelSearch')&&!busy&&!thread.turns.length",@"Command Return asks for a model first");
    key(r,@"\033",53,0);
    check(r,@"!modelsOpen()&&!ask.hidden&&document.activeElement===$('submitQuestion')&&question.value==='Why?\\n'",@"Escape leaves the menu and keeps the draft");
    for(int i=0;!r.catalogs && i<200;i++)pump(.025);
    r.catalogs=nil;
    SBReader *empty=start(base,other);
    js(empty,@"askHere();question.focus();document.execCommand('insertText',false,'Kept');catalogs=[];$('submitQuestion').click();true");
    [@"[{\"id\":\"studio/fav\",\"name\":\"Fav\",\"provider\":\"Codex\"},{\"id\":\"x\",\"name\":\"X\",\"provider\":\"Unknown\"},{\"id\":7},\"bad\"]" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [r selectModel:@{@"provider":@"unknown",@"model":@"x"}];
    require(!r.model.count && !recentModels.count,@"unknown routes are refused");
    [r selectModel:@{@"provider":@"codex",@"model":@"studio/fav"}];pump(.1);
    require(!r.catalogs && [r.model[@"model"] isEqual:@"studio/fav"] && recentModels.count==1,@"a favorite works before agents answer");
    check(r,@"provider==='Codex · Fav'&&$('submitQuestion').textContent==='Send'&&!$('modelChoice').hidden",@"ready to send after one choice");
    require([empty.model isEqual:r.model],@"fills another book with no model");
    check(empty,@"!provider&&modelsOpen()&&$('submitQuestion').textContent==='Choose a model'&&(drawComposer(),$('submitQuestion').click(),$('submitQuestion').focus(),!modelsOpen()&&!busy&&!thread.turns.length)",@"a model from another window never turns the click that closes the menu into Send");
    pump(.1);
    check(empty,@"!busy&&document.activeElement===question",@"and the next key sends nothing");
    check(empty,@"provider==='Codex · Fav'&&question.value==='Kept'&&$('submitQuestion').textContent==='Send'&&!$('submitQuestion').disabled",@"its draft is ready too");
    r.catalogs=@[@{@"provider":@"claude",@"label":@"Claude",@"current":@"b",@"models":@[@{@"id":@"a",@"name":@"A"},@{@"id":@"b",@"name":@"B"}]}];
    [r selectModel:@{@"provider":@"claude",@"model":@"a"}];pump(.1);
    require([empty.model[@"model"] isEqual:@"studio/fav"],@"never changes a recipient another book shows");
    js(r,@"window.rowsOf=()=>[...modelMenu.querySelectorAll('h3,.model')].map(x=>x.textContent).join('|');catalogs=[{provider:'claude',label:'Claude',current:'b',models:[{id:'a',name:'A'},{id:'b',name:'B'}]}];$('modelChoice').click();true");
    check(r,@"modelsOpen()&&!ask.hidden&&!question.hidden&&rowsOf()==='AClaude|FavCodex|All models'&&modelMenu.querySelector('.model').getAttribute('aria-pressed')==='true'&&document.activeElement===modelMenu.querySelector('.model')||rowsOf()",@"the model in use, then the others, once each");
    check(r,@"(()=>{const box=modelMenu.getBoundingClientRect(),b=$('modelChoice').getBoundingClientRect();return box.bottom<=b.top&&box.top>=0&&box.left>=0&&box.right<=innerWidth&&[...modelMenu.querySelectorAll('.model')].every(x=>x.offsetHeight===32)})()",@"a line each, over the name");
    check(r,@"($('modelChoice').click(),!modelsOpen())&&($('modelChoice').click(),modelsOpen())",@"its button closes it again");
    js(r,@"window.tap=(k,e=document.activeElement)=>e.dispatchEvent(new KeyboardEvent('keydown',{key:k,bubbles:true,cancelable:true}));tap('ArrowDown');tap('ArrowDown');document.activeElement.click();true");
    check(r,@"allModels&&rowsOf()==='Claude|BDefault|A'&&document.activeElement===$('modelSearch')||rowsOf()",@"all models take its place, each agent's default first");
    check(r,@"(()=>{const s=$('modelSearch');tap('Enter');const stayed=modelsOpen();tap('ArrowDown');const rows=modelMenu.querySelectorAll('.model'),first=document.activeElement===rows[0];tap('ArrowDown');const second=document.activeElement===rows[1];s.oninput();const held=document.activeElement.textContent==='A';tap('ArrowUp');tap('ArrowUp');return stayed&&first&&second&&held&&document.activeElement===s})()",@"keyboard moves through models");
    check(r,@"(()=>{const s=$('modelSearch'),top=()=>s.getBoundingClientRect().top,was=top();s.value='zzz';s.oninput();const still=top()===was&&/No matching/.test(modelMenu.textContent);tap('Escape');const back=!allModels&&document.activeElement.textContent==='All models';tap('Escape');return still&&back&&!modelsOpen()&&!ask.hidden&&document.activeElement===$('modelChoice')})()",@"Escape takes one step, and the field stays put");
    check(r,@"(()=>{catalogs.push({provider:'opencode',label:'OpenCode',current:'',models:[{id:'one/twin',name:'Twin'},{id:'two/twin',name:'Twin'},{id:'three/solo',name:'Solo'}]});$('modelChoice').click();modelMenu.querySelector('.foot .model').click();const s=$('modelSearch'),say=q=>{s.value=q;s.oninput();return rowsOf()};const all=say('tw')+' '+say('solo')+' '+say('three/');closeModels();catalogs.pop();return all==='OpenCode|Twinone/twin|Twintwo/twin OpenCode|Solo OpenCode|Solothree/solo'||all})()",@"an ID shows only when the name is not enough");
    check(r,@"(()=>{$('modelChoice').click();const rows=[...modelMenu.querySelectorAll('.model')];rows.at(-1).focus();tap('Tab');const first=document.activeElement===rows[0];modelMenu.focus();tap('ArrowDown');const on=document.activeElement===rows[0];tap('Tab');const second=document.activeElement===rows[1];closeModels();return first&&on&&second||[first,on,second].join()})()",@"Tab stays in the menu, and a click beside a row keeps its keys");
    check(r,@"(()=>{const old=catalogs,own=quickModels,now=bookModel;quickModels=[];bookModel={};catalogs=[];openModels('#modelChoice');const s=$('modelSearch'),none=/No agents found/.test(modelMenu.textContent)&&s.hidden&&!s.getClientRects().length&&modelMenu.offsetHeight<200;closeModels();catalogs=old;quickModels=own;bookModel=now;return none})()",@"nothing to search without an agent");
    check(r,@"(()=>{const old=quickModels,now={...bookModel},m=k=>({provider:'x',label:'X',model:'m'+k,name:'M'+k});quickModels=[{...m(0),favorite:true}];for(const k of [0,1,2,3,4,5]){useModel(m(k));rememberModel()}const said=ownModels().map(x=>x.name).join();quickModels=old;useModel(now);return said==='M5,M4,M3,M2,M0'||said})()",@"four recent models, and a favorite stays one after it is used");
    js(r,@"catalogs.push({provider:'codex',label:'Codex',current:'',models:[{id:'studio/fav',name:'Fav'}]});$('modelChoice').click();modelMenu.querySelector('.foot .model').click();true");
    js(r,@"$('modelSearch').value='fav';$('modelSearch').oninput();$('modelSearch').dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true,cancelable:true}));true");pump(.1);
    check(r,@"provider==='Codex · Fav'&&!modelsOpen()&&askView==='compose'&&document.activeElement===question&&!busy",@"Return picks a match and never sends");
    require(!r.captured && !empty.captured,@"choosing shares nothing");
    // Other windows have pushed it out of the recent ones since.
    NSMutableArray *newer=[NSMutableArray array];
    for(int i=0;i<4;i++)[newer addObject:@{@"provider":@"codex",@"label":@"Codex",@"model":[NSString stringWithFormat:@"n%d",i],@"name":@"New"}];
    NSArray *kept=recentModels;
    recentModels=newer;r.catalogs=nil;
    js(r,@"$('modelChoice').click();[...modelMenu.querySelectorAll('.model')].find(b=>b.textContent==='AClaude').click();true");pump(.1);
    check(r,@"bookModel.model==='a'&&!modelsOpen()",@"whatever the menu shows can be chosen");
    recentModels=kept;
    js(r,@"$('modelChoice').click();[...modelMenu.querySelectorAll('.model')].find(b=>/Fav/.test(b.textContent)).click();true");pump(.1);
    check(r,@"(()=>{const old=quickModels,m={provider:'opencode',label:'OpenCode',name:'Twin',favorite:true};quickModels=[...old,{...m,model:'one/twin'},{...m,model:'two/twin'}];$('modelChoice').click();const said=rowsOf();closeModels();quickModels=old;return /\\|Twinone\\/twin\\|Twintwo\\/twin\\|/.test(said)||said})()",@"two of one name show their IDs");
    [r.window performClose:nil];[empty.window performClose:nil];pump(.4);
    r=start(base,path);
    require([r.model[@"model"] isEqual:@"studio/fav"],@"last used is the default");
    [r.window performClose:nil];pump(.3);
    recentModels=nil;
    r=start(base,path);
    js(r,@"askHere();true");
    check(r,@"provider==='Codex · Fav'&&$('submitQuestion').textContent==='Send'",@"an Agents favorite is the first default");
    require(!recentModels.count && !r.catalogs && !r.captured,@"a default alone runs and shares nothing");
    [r.window performClose:nil];pump(.3);
    // An update keeps the recipient chosen in an earlier build over a favorite.
    savedChoice=@{@"provider":@"claude",@"label":@"Claude",@"model":@"a",@"name":@"A"};
    r=start(base,path);
    js(r,@"askHere();true");
    require([r.model isEqual:savedChoice] && !recentModels.count,@"the earlier choice stays");
    check(r,@"provider==='Claude · A'&&quickModels.map(m=>m.model).join()==='a,studio/fav'",@"a favorite is offered, not swapped in");
    [r selectModel:@{@"provider":@"codex",@"model":@"studio/fav"}];
    require(recentModels.count==2 && [recentModels[1] isEqual:savedChoice],@"the earlier choice becomes a recent model");
    require([quickModels(base).firstObject[@"model"] isEqual:@"studio/fav"],@"a later choice wins over the earlier build's");
    [r.window performClose:nil];pump(.3);
    recentModels=nil;
    savedChoice=@{@"provider":@"claude"};
    require([quickModels(base).firstObject[@"model"] isEqual:@"studio/fav"],@"an incomplete earlier choice is skipped");
    savedChoice=nil;
    [@"not json" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    require(!quickModels(base).count,@"a damaged favorites file is ignored");
    [NSFileManager.defaultManager removeItemAtPath:file error:nil];
    recentModels=saved;
}
// A damaged record opens for reading only. The tail then offers only a copy.
static void recovery(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    NSString *record=[[base stringByAppendingString:@".books"] stringByAppendingPathComponent:r.edition];
    [r.window performClose:nil];pump(.4);
    require([NSFileManager.defaultManager fileExistsAtPath:record],@"saved record");
    [@"damaged" writeToFile:record atomically:NO encoding:NSUTF8StringEncoding error:nil];
    r=[SBReader new];r.base=base;[readers addObject:r];
    [r show:path picker:NO];isolate(r);
    for(int i=0;i<300 && ![js(r,@"typeof doc!=='undefined'&&!!doc&&!startup") boolValue];i++)pump(.03);
    require(r.locked,@"damaged record locks");
    settleFocus(r);
    js(r,passages);
    check(r,@"readOnly&&pick('A river leaves','in the trees.')==='line'",@"the tail opens in recovery");
    check(r,@"Array.from(tail.querySelectorAll('button')).filter(b=>b.offsetWidth).map(b=>b.getAttribute('aria-label')).join()==='Copy with source'",@"recovery offers only a copy");
    check(r,@"(()=>{const b=tail.getBoundingClientRect(),c=tail.querySelector('[data-action=copy]').getBoundingClientRect();return b.width===50&&c.width===32&&c.left>=b.left&&c.right<=b.right&&inside(tail)&&!touches(b)})()",@"the tail fits one action");
    check(r,@"(()=>{const text=getSelection().toString(),b=tail.querySelector('[data-action=copy]');b.focus();for(const k of ['ArrowRight','ArrowLeft','End','Home'])document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key:k,bubbles:true,cancelable:true}));return document.activeElement===b&&getSelection().toString()===text&&!tail.hidden})()",@"keys stay on the one action");
    // Record messages instead of sending them, so the clipboard stays alone.
    check(r,@"(()=>{const sent=window.sent=[],old=send;send=(...a)=>sent.push(a);for(const [key,metaKey] of [['Enter',true],['j',true],['x',false]])view.dispatchEvent(new KeyboardEvent('keydown',{key,metaKey,bubbles:true,cancelable:true}));const quiet=!sent.length&&ask.hidden&&$('notes').hidden;tail.querySelector('[data-action=copy]').click();send=old;return quiet&&sent.length===1&&sent[0][0]==='copy'&&sent[0][1].startsWith('A river leaves')})()",@"copy works and shortcuts change nothing");
    check(r,@"(()=>{for(const [from,to] of [['willows ran','long arc'],['In April','October']]){pick(from,to);if(tail.hidden||tail.getBoundingClientRect().width!==50||touches(tail.getBoundingClientRect()))return false}return true})()",@"recovery placement stays clear");
    [r.window performClose:nil];pump(.4);
    require([[NSString stringWithContentsOfFile:record encoding:NSUTF8StringEncoding error:nil] isEqual:@"damaged"],@"the damaged record is untouched");
}
static SBReader *library(NSString *base) {
    SBReader *r=[SBReader new];
    r.base=base;[readers addObject:r];
    [r show:nil picker:NO];isolate(r);
    // Every part starts at once, and a busy machine can take a while to show the first page.
    for(int i=0;i<800 && ![js(r,@"typeof $==='function'&&($('shelf').children.length>1||!$('current').hidden||$('home').classList.contains('bare'))") boolValue];i++)pump(.03);
    return r;
}
// The shelf shows each book's own cover, and the last one where reading stopped.
static void bookshelf(NSString *base,NSString *path,NSString *plain) {
    SBReader *r=library(base);
    check(r,@"$('current').hidden&&$('shelf').children.length===1&&$('open').offsetWidth>150&&$('filter').hidden",@"an empty shelf offers one place");
    [r.window performClose:nil];pump(.3);
    r=start(base,plain);[r.window performClose:nil];pump(.5);
    r=start(base,path);
    NSString *edition=r.edition;
    js(r,passages);
    js(r,@"travel(point(0,chapters[0].text.length-40));settle(false);true");
    check(r,@"(()=>{const w=snapshot().words,t=chapters[0].text.replace(/\\s+/g,' ');return w.length>20&&!w.startsWith('…')&&t.includes(w.slice(0,30).trim())&&stoppedAt(point(0,0)).length>20&&!stoppedAt(point(0,0)).startsWith(chapters[0].title)})()",@"the sentence at this place is kept");
    [r.window performClose:nil];pump(.5);
    require([r.store cover:edition].length>100,@"cover saved beside the record");
    r=library(base);size(r,1060,800);
    for(int i=0;i<60&&![js(r,@"!!$('current').querySelector('img')?.naturalWidth") boolValue];i++)pump(.03);
    check(r,@"$('current').querySelector('img').naturalWidth===300&&$('current').querySelector('.stopped').textContent.length>20&&/^Continue/.test($('current').querySelector('.place').textContent)",@"the last book leads with its cover and place");
    check(r,@"$('shelf').firstElementChild===$('open')&&$('shelf').children.length===2&&!$('shelf').querySelector('img')&&$('shelf').querySelector('.cover b').textContent.length>3",@"a book without art is bound with its title");
    size(r,480,500);
    check(r,@"(()=>{const s=$('current').querySelector('.stopped');return s.scrollHeight<=s.clientHeight+1&&$('home').scrollWidth<=$('home').clientWidth})()",@"the passage and shelf fit a small window");
    check(r,@"document.body.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}));true",@"Return continues");
    for(int i=0;i<150&&![js(r,@"!!doc&&!startup") boolValue];i++)pump(.03);
    require([r.edition isEqual:edition],@"the same book opens");
    js(r,@"send('forget');true");pump(.3);
    require(![r.store cover:edition]&&![r.store load:edition].count,@"forgetting removes the cover too");
}
// Panels sit beside the page and a finished action leaves nothing over the text.
static void panels(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    size(r,1100,860);
    js(r,passages);
    js(r,@"change({...original});travel(point(0,0));window.box=e=>e.getBoundingClientRect();window.quietly=()=>$('warning').hidden;window.press=(key,more={},on=view)=>on.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true,cancelable:true,...more}));true");
    check(r,@"{openNav('Contents');const p=box($('page')),n=box(nav),row=nav.querySelector('.row'),x=box(row.querySelector('.words')).left-box(book).left;!nav.classList.contains('docked')&&Math.abs(n.left-p.left)<2&&n.right>p.right+100&&Math.abs(x)<1.5&&box(nav.querySelector('.bar')).left>p.right&&view.ariaHidden==='true'||[n.left,p.left,n.right,p.right,x].join()}",@"Contents is written on the page, in line with its text");
    check(r,@"{const was=page;for(const b of [$('launch'),view])for(const key of ['PageDown','ArrowRight',' '])press(key,{},b);const still=page===was;closePanels();still&&view.ariaHidden===null}",@"no key turns the page under Contents");
    // The text stays visible to WebKit, or it searches the whole book for every highlight.
    check(r,@"{openNav('Contents');const p=box($('page')),c=getComputedStyle($('page'),'::after'),paper=getComputedStyle($('leaf')).backgroundColor,out=[];if(getComputedStyle(book).visibility!=='visible'||getComputedStyle(book).opacity!=='1')out.push('hidden text');if(c.content==='none'||c.backgroundColor!==paper||Math.abs(parseFloat(c.width)-p.width+2)>1||Math.abs(parseFloat(c.height)-p.height+2)>1)out.push('cover '+[c.content,c.backgroundColor,c.width,c.height]);const at=(x,y)=>view.contains(document.elementFromPoint(x,y))&&out.push('open at '+[x,y]);for(let y=p.top;y<p.bottom;y+=40)for(let x=p.left;x<p.right;x+=40)at(x,y);for(let k=0;k<12;k+=.5){at(p.left+k,p.top+.5);at(p.left,p.top+k);at(p.left+k,p.top+12-k);at(p.right-.5-k,p.top+.5);at(p.right-.5,p.top+k)}closePanels();if(getComputedStyle($('page'),'::after').content!=='none')out.push('still covered');!out.length||out.join()}",@"Contents covers the page without hiding its text");
    check(r,@"{openNav('Contents');const was=page,on=()=>document.activeElement,row=on(),out=[],tab=(more)=>press('Tab',more,on());if(!row.matches('.row'))out.push('row');view.focus();if(on()!==row)out.push('page');const a=document.createElement('a');a.tabIndex=0;a.textContent='link';chapters.at(-1).el.append(a);a.focus();if(on()!==row||page!==was)out.push('link');a.remove();document.execCommand('selectAll');if(!getSelection().isCollapsed)out.push('selected');const first=stopsIn(nav)[0],all=stopsIn(document.body).filter(x=>!x.disabled&&!$('page').contains(x));row.focus();const seen=new Set();for(let k=0;k<all.length;k++){tab({shiftKey:true});seen.add(on())}if(on()!==row||seen.size!==all.length||!seen.has(document.querySelector('header button:not(:disabled)')))out.push('back '+seen.size+' of '+all.length);for(let k=0;k<all.length;k++){tab();seen.delete(on())}if(on()!==row||seen.size)out.push('on');first.blur();document.activeElement.blur();tab();if(on()!==first)out.push('from nowhere');on().blur();view.focus();if(on()!==row)out.push('nowhere');closePanels();if(on()!==view)out.push('closed');!out.length||out.join()}",@"nothing on the covered page takes the keyboard or is selected");
    check(r,@"{change({...prefs,pages:false});finishLayout();travel(point(2,0));const a=document.createElement('a');a.tabIndex=0;a.textContent='link';chapters.at(-1).el.append(a);const lies=()=>[view.scrollTop,book.offsetWidth,box(book).left].join(),was=lies(),out=[];openNav('Contents');if(lies()!==was)out.push('opened '+was+' '+lies());if(view.offsetHeight-view.clientHeight||getComputedStyle(view).overflowY!=='hidden')out.push('bar');a.focus();if(lies()!==was||!nav.contains(document.activeElement))out.push('moved '+was+' '+lies());closePanels();if(lies()!==was)out.push('closed '+was+' '+lies());a.remove();change({...prefs,pages:true});finishLayout();travel(point(0,0));!out.length||out.join()}",@"Contents keeps the place and the width of a page that scrolls");
    check(r,@"openNav('Marks');nav.classList.contains('docked')&&box(nav).left>box($('page')).right",@"Marks dock beside the page");
    check(r,@"view.click();turn(1);const open=!nav.hidden;goPage(0);active=capture();open&&!nav.hidden",@"it stays open while reading");
    check(r,@"toggleType();nav.hidden&&!$('settings').hidden&&box(book).right<box($('settings')).left",@"one panel at a time");
    size(r,620,720);
    check(r,@"closePanels();notebook();const n=box($('notes'));!$('notes').classList.contains('docked')&&n.bottom<=box($('foot')).top&&inside($('notes'))",@"a sheet leaves the footer in reach");
    size(r,1100,860);
    // Success shows in the page. Only a failure says anything.
    check(r,@"closePanels();pick('A river leaves','in the trees.');mark('Highlight');mark('Bookmark');state.marks.length===2&&quietly()&&bookmark.getAttribute('aria-pressed')==='true'",@"marking is silent");
    check(r,@"pick('A river leaves','in the trees.');showTarget({name:'River walks',status:7});quietly()&&tailTrace.classList.contains('landed')&&box(tailTrace).right<=box(book).left&&getSelection().isCollapsed",@"a quote lands in the margin");
    pump(1.9);
    check(r,@"!tailTrace.classList.contains('landed')&&tailTrace.hidden",@"its mark fades on its own");
    check(r,@"pick('A river leaves','in the trees.');mark('Highlight');mark('Bookmark');!state.marks.length&&quietly()",@"removing is silent");
    check(r,@"press('z',{metaKey:true});press('z',{metaKey:true});press('z',{metaKey:true});state.marks.length===2&&CSS.highlights.get('marked').size===1",@"Command Z restores what was removed");
    check(r,@"warn('Save failed',true);warn('Minor');const kept=$('warning').textContent.includes('Save failed');$('warning').querySelector('button').click();kept&&quietly()",@"a passing message never hides a failure");
    // An empty note leaves no trace, and puts its passage back in hand.
    check(r,@"pick('A river leaves','in the trees.');editNote();leaveNote();!state.notes.length&&getSelection().toString().startsWith('A river')",@"an empty note is dropped");
    check(r,@"editNote();const f=$('notes').querySelector('textarea');f.value='kept';f.oninput();press('Enter',{metaKey:true},f);$('notes').hidden&&state.notes.length===1&&getSelection().isCollapsed&&quietly()",@"a finished note puts itself away");
    check(r,@"notebook();removeNote(state.notes[0]);closePanels();const gone=!state.notes.length;press('z',{metaKey:true});gone&&state.notes[0].body==='kept'",@"a deleted note comes back");
    // The way back sits in the footer and steps aside once reading goes on.
    check(r,@"getSelection().removeAllRanges();travel(point(0,0));window.far=toPoint(runs.at(-1).t,0);visit(far);const b=$('jumpBack');!b.hidden&&$('foot').contains(b)&&box(b).top>=box(view).bottom-1&&snapshot().anchor.byte===0",@"the way back is clear of the text");
    check(r,@"$('jumpBack').click();page===0&&$('jumpBack').hidden&&!originPoint",@"back returns");
    check(r,@"$('next').focus();press('PageDown',{},$('next'));const moved=page===1;press('PageUp',{},$('next'));moved&&page===0",@"page keys work from the footer");
    size(r,480,360);
    js(r,@"goPage(0);settle(false);true");
    check(r,@"/^\\d+ pages? left in chapter$/.test($('left').textContent)&&(goPage(lastPage),settle(false),$('left').textContent==='')",@"pages left in the chapter");
    check(r,@"(()=>{const h=document.createElement('h1');h.innerHTML='Chapter 3<br/>The Bend';return wordsOf(h)==='Chapter 3 The Bend'})()",@"broken headings read as words");
    // At every height on the page, and without the help of newer versions of WebKit.
    check(r,@"(()=>{const h=document.createElement('h2'),gap=document.createElement('div'),p=chapters[0].el.querySelector('p:nth-of-type(2)')||chapters[0].el.querySelector('p');h.textContent='The Bend';h.style.cssText='break-after:auto;margin-top:0';gap.style.breakBefore='column';p.before(gap,h);const v=view.getBoundingClientRect(),out=[];let low=0;for(let y=0;y<v.height;y+=3){gap.style.height=y+'px';const a=h.getBoundingClientRect(),b=p.getClientRects()[0];low=Math.max(low,a.top);if(b.left>=a.right||b.left<a.left-1)out.push([y,a.left,a.top,a.bottom,b.left,b.top].map(Math.round).join(' '))}h.remove();gap.remove();return !out.length&&low>v.top+70||[low,v.top,v.bottom,...out.slice(0,4)].join(', ')})()",@"a heading never ends a page alone");
    [r.window performClose:nil];pump(.3);
}
static void questionFlow(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    // The default 636pt column needs another 424pt for the dock and margins.
    size(r,1100,860);
    js(r,passages);
    js(r,@"window.long='The narrator keeps saying that a river leaves a record, and I follow that as a claim about soil and willows. But it also reads as though it is about memory, because the farmer points at the whole field when he is asked about a single ford. Is the author setting up the landscape as a witness, or am I reading that into it because of the still water on the first page?\\n\\nI would also like to understand the order of events. The shortcut happens in April, the bend goes quiet by June, and the visit with the map is in October. Does the text say how long the channel took to dry out, and does anything explain why the willows follow the arc when the map shows nothing there? Please point me to the exact lines, since I am writing this up for a small reading group and want to quote them accurately.';change({...original});travel(point(0,0));pick('A river leaves','in the trees.');askHere();true");
    pump(.1);
    check(r,@"tail.hidden&&document.activeElement===question&&$('submitQuestion').disabled&&question.clientHeight<60&&CSS.highlights.get('asking').size===1",@"a short question opens small");
    check(r,@"ask.classList.contains('docked')&&book.getBoundingClientRect().right<ask.getBoundingClientRect().left&&book.getBoundingClientRect().left>=24",@"docked beside the whole column");
    size(r,1067,800);
    check(r,@"!ask.classList.contains('docked')&&inside(ask)",@"sheet below the docking threshold");
    size(r,1068,800);
    check(r,@"ask.classList.contains('docked')&&book.getBoundingClientRect().right<ask.getBoundingClientRect().left&&book.getBoundingClientRect().left>=24",@"docked at the threshold");
    size(r,1100,860);
    // Return always starts a line, at any length. Only Command Return submits.
    js(r,@"type('Why the field?');true");
    check(r,@"$('submitQuestion').title==='Send · ⌘↩'&&question.getAttribute('aria-keyshortcuts')==='Meta+Enter'",@"one set of keys");
    key(r,@"\r",36,0);
    check(r,@"question.value==='Why the field?\\n'&&!busy&&!thread.turns.length",@"Return adds a line to a short question");
    key(r,@"\r",36,NSEventModifierFlagShift);
    check(r,@"question.value==='Why the field?\\n\\n'&&!busy&&!thread.turns.length",@"Shift Return adds a line too");
    js(r,@"type('',true);question.value='';question.dispatchEvent(new Event('input'));true");
    key(r,@"\r",36,NSEventModifierFlagCommand);
    check(r,@"!busy&&!thread.turns.length&&question.value===''",@"an empty question is never sent");
    js(r,@"type('Why the field?',true);true");
    check(r,@"(()=>{for(const metaKey of [false,true])for(const init of [{isComposing:true},{keyCode:229},{repeat:true}])question.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',metaKey,bubbles:true,cancelable:true,...init}));return !busy&&!thread.turns.length&&question.value==='Why the field?'})()",@"IME and held keys never send");
    check(r,@"(()=>{const confirm=new KeyboardEvent('keydown',{key:'Enter',keyCode:229,bubbles:true,cancelable:true});question.dispatchEvent(confirm);return !confirm.defaultPrevented})()",@"IME confirmation is left to WebKit");
    // The limit counts UTF-8 bytes. Say so in any script.
    check(r,@"draftLimit('a'.repeat(7372))===''&&draftLimit('a'.repeat(7373))==='0.7 KB left of 8 KB.'&&draftLimit('a'.repeat(8192))==='Almost at the 8 KB limit.'",@"room left");
    check(r,@"[['a',8193,'0.1'],['a',9216,'1.0'],['a',9217,'1.1'],['é',4608,'1.0'],['河',3072,'1.0'],['🧑‍🔬',1024,'3.0']].every(([c,n,kb])=>draftLimit(c.repeat(n))==='Too long to send: '+kb+' KB over the 8 KB limit. The whole draft is kept.')",@"size over the limit in any script");
    js(r,@"type('河'.repeat(2731),true);true");
    check(r,@"$('submitQuestion').disabled&&$('askLimit').textContent.startsWith('Too long to send: 0.1 KB over')&&(type('河'.repeat(2730),true),!$('submitQuestion').disabled&&$('askLimit').textContent==='Almost at the 8 KB limit.')",@"the notice and Send agree at the boundary");
    // Two paragraphs fit, with every control in view at each size.
    js(r,@"type(long,true);true");
    check(r,@"question.value===long&&question.scrollHeight<=question.clientHeight+1",@"two paragraphs fit beside the book");
    NSArray *sizes=@[@[@1060,@800],@[@900,@700],@[@480,@720],@[@480,@360],@[@1400,@900]];
    for (NSArray *s in sizes) {
        size(r,[s[0] doubleValue],[s[1] doubleValue]);
        for (NSString *type in @[@"21",@"42"])
            check(r,[NSString stringWithFormat:@"change({...prefs,size:%@,theme:%@});inside(ask)&&inside(question)&&inside($('submitQuestion'))&&inside($('askScope'))&&inside($('modelChoice'))&&question.value===long&&question.clientHeight>=40&&document.activeElement===question&&question.scrollTop+question.clientHeight>=question.scrollHeight-1",type,type.intValue>21?@"2":@"0"],[NSString stringWithFormat:@"composer at %@ type %@",s,type]);
    }
    size(r,480,720);
    js(r,@"change({...prefs,size:21,theme:0});travel(point(0,0));compose();true");
    check(r,@"question.clientHeight>280&&!$('askPassage').hidden",@"a long draft takes the room and quotes its passage");
    check(r,@"type('Why?',true);$('askPassage').hidden&&ask.getBoundingClientRect().top>passageLines(thread).bottom",@"a short one leaves the passage in view");
    // The draft, caret and paragraphs survive every detour.
    js(r,@"type(long,true);question.setSelectionRange(120,140);question.dispatchEvent(new Event('keyup'));window.within=(e,a=e.getBoundingClientRect(),b=$('leaf').getBoundingClientRect())=>a.left===b.left+1&&a.right===b.right-1&&a.top===b.top+1&&a.bottom===b.bottom-1;window.safe=()=>question.value===long&&question.selectionEnd===140&&thread.draft===long;true");
    check(r,@"safe()&&(showIndex(),compose(),safe())",@"questions and back");
    check(r,@"$('modelChoice').click();closeModels(question);safe()",@"models and back");
    check(r,@"(()=>{const box=$('spoilers'),flip=()=>box.querySelector('input').click();$('askScope').click();const open=box.matches(':popover-open')&&inside(box)&&box.contains(document.activeElement)&&/first \\d+% of the book/.test(box.textContent);flip();const all=state.whole&&/whole book/.test(box.textContent)&&$('askScope').textContent==='Spoilers allowed';flip();document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));const ok=open&&all&&!state.whole&&$('askScope').textContent==='Avoid spoilers'&&!box.matches(':popover-open')&&!ask.hidden&&document.activeElement===$('askScope')&&($('askScope').click(),box.matches(':popover-open'))&&($('askScope').click(),!box.matches(':popover-open'));question.focus();return ok&&safe()})()",@"the spoiler setting keeps the draft");
    check(r,@"receiveModel({provider:'fixture',label:'Offline',model:'fixture',name:'A very long model name '.repeat(8)});compose();safe()&&inside($('modelChoice'))&&inside($('askScope'))&&inside($('submitQuestion'))",@"a long model name leaves room for the rest");
    js(r,@"receiveModel({provider:'fixture',label:'Offline',model:'fixture',name:'Fixture'});$('askPage').click();true");
    check(r,@"ask.classList.contains('full')&&safe()&&document.activeElement===question&&within(ask)&&inside(question)",@"a full page keeps the caret");
    js(r,@"$('askPage').click();true");
    key(r,@"\033",53,0);
    until(^{return [js(r,@"ask.hidden&&!CSS.highlights.has('asking')&&getSelection().toString().startsWith('A river')&&!tail.hidden") boolValue];},@"Escape returns to the passage");
    js(r,@"getSelection().removeAllRanges();true");
    check(r,@"askHere();safe()&&state.threads.length===1",@"Ask resumes the draft on this page");
    // Nothing is cut off or sent when a paste is too long.
    js(r,@"window.huge=(long+'\\n\\n').repeat(12);type(huge,true);true");
    check(r,@"question.value===huge&&thread.draft===huge&&$('submitQuestion').disabled&&/Too long to send/.test($('askLimit').textContent)&&inside($('askLimit'))&&question.scrollTop>0",@"a long paste is kept whole");
    key(r,@"\r",36,NSEventModifierFlagCommand);
    check(r,@"!busy&&!thread.turns.length&&thread.draft.startsWith(huge)&&/Too long/.test($('askError').textContent)",@"a long paste is never sent");
    check(r,@"(()=>{const data=new DataTransfer();data.setData('text/plain','x'.repeat(100001));const e=new ClipboardEvent('paste',{clipboardData:data,cancelable:true,bubbles:true});question.dispatchEvent(e);return e.defaultPrevented&&question.value.startsWith(huge)&&/Nothing was pasted/.test($('askError').textContent)})()",@"an oversized paste is refused, not cut");
    // Sending, interruption and retry keep paragraphs and the next draft.
    js(r,@"type(long,true);true");
    require(!r.captured,@"nothing sent while drafting");
    key(r,@"\r",36,NSEventModifierFlagCommand);
    check(r,@"!!busy&&busy.question===long&&question.value===''&&$('submitQuestion').textContent==='Stop'&&inside($('submitQuestion'))&&document.activeElement===question",@"Command Return sends once");
    NSDictionary *wire=[NSJSONSerialization JSONObjectWithData:[r.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    require([wire[@"question"] componentsSeparatedByString:@"\n\n"].count==2,@"paragraphs reach the agent");
    check(r,@"$('submitQuestion').dispatchEvent(new MouseEvent('click',{detail:2,bubbles:true}));!!busy",@"a double-click on Send never stops it");
    js(r,@"type('And next?');true");
    key(r,@"\r",36,0);
    check(r,@"!!busy&&thread.turns.length===1&&question.value==='And next?\\n'",@"Return while answering adds a line");
    js(r,@"type('And next?',true);true");
    key(r,@"\r",36,NSEventModifierFlagCommand);
    check(r,@"!!busy&&thread.turns.length===1&&question.value==='And next?'&&/draft is kept/.test($('askError').textContent)",@"Command Return while answering keeps the next draft");
    check(r,@"$('submitQuestion').click();!busy&&thread.turns[0].status==='interrupted'&&question.value==='And next?'",@"Stop keeps the next draft");
    check(r,@"Array.from(askBody.querySelectorAll('button')).find(b=>b.textContent==='Try again').click();!!busy&&busy.question===long&&thread.turns.length===1&&question.value==='And next?'&&(stopQuestion(),compose(),true)",@"trying again sends both paragraphs and keeps the next draft");
    pump(.5);
    [r.window performClose:nil];pump(.4);
    r=start(base,path);
    js(r,passages);
    check(r,@"state.threads.length===1&&state.threads[0].draft==='And next?'&&state.threads[0].turns[0].question.split('\\n\\n').length===2",@"draft survives closing the book");
    // Ask reads up to the page on screen unless the reader opens the whole book.
    js(r,@"getSelection().removeAllRanges();state.whole=false;state.coverage=[];goPage(0);active=capture();askHere(true);window.ends=f=>Math.max(...f.excerpts.map(x=>endOf(x.range)));true");
    check(r,@"ends(freeze(thread,'What happens with the map in October?'))<=limitOf(thread)&&limitOf(thread)<doc.total",@"nothing past this page is used");
    js(r,@"window.seek=(q,limit,taken=[])=>lookup(q,limit,taken),window.last=list=>Math.max(0,...list.map(endOf));true");
    check(r,@"(()=>{const here=limitOf(thread),near=seek('map October',here),all=seek('map October',doc.total);state.whole=true;const mode=freeze(thread,'Why?').mode,far=limitOf(thread);state.whole=false;return last(near)<=here&&last(all)>here&&mode==='whole'&&far===doc.total})()",@"a search stops at this page unless the whole book is chosen");
    check(r,@"(()=>{const f=freeze(thread,'What happens with the map in October?'),words=f.excerpts.map(x=>extract(x.range)).join('').length;return words<=7200&&JSON.parse(outgoing(f)).chapters.every(t=>chapters.some(c=>c.title.startsWith(t)&&c.start<limitOf(thread)))})()",@"a question starts with the page, not the whole search");
    check(r,@"(()=>{const taken=freeze(thread,'Why?').excerpts.map(x=>x.range),found=seek('willows river map field April October',doc.total,taken),all=[...taken,...found];return found.length>1&&found.length<=24&&found.reduce((n,x)=>n+length8(extract(x)),0)<=24576&&all.every(([i,a,b],k)=>all.every(([j,c,d],m)=>k===m||i!==j||b<=c||d<=a))&&!seek('zyzzyva',doc.total).length})()",@"found passages are bounded, new and never repeat");
    // Each passage says where it comes from, and the page on screen is named.
    check(r,@"(()=>{const w=JSON.parse(outgoing(freeze(thread,'Why?'))),ids=w.excerpts.map(x=>x.id);return w.page.length>0&&w.page.every(x=>ids.includes(x))&&!w.context&&w.excerpts.every(x=>/ \\(\\d+%\\)$/.test(x.where))&&w.chapter===chapterAt(active.i,offsetOf(active))})()",@"the page and every place are named");
    check(r,@"(()=>{const keep=headings,c=chapters[0];headings=[{at:0,end:3,i:0,title:'One',full:'Part I · One'},{at:40,end:43,i:0,title:'Two',full:'Part I · Two'},{at:doc.total,end:doc.total+5,i:0,title:'Later',full:'Later'}];const ok=chapterAt(0,39)==='Part I · One'&&chapterAt(0,40)==='Part I · Two'&&chapterAt(1,0)===chapters[1].title&&chapterTitles(doc.total).join()==='One,Two';headings=Array.from({length:900},(_,k)=>({at:k,end:k,i:0,title:'Chapter '+k,full:''}));const list=chapterTitles(doc.total);headings=keep;return ok&&list[0]==='Chapter 0'&&list.length>200&&list.reduce((n,x)=>n+length8(x),0)<=4096})()",@"several chapters in one file keep their names");
    check(r,@"(()=>{const c=chapters[0],k=c.text.indexOf(' ',200)+1,end=c.text.indexOf(' ',k),t={id:newID(),a:point(0,k),b:point(0,end),draft:'',turns:[]};state.threads.push(t);const w=JSON.parse(outgoing(freeze(t,'?'))),far=inContext(freeze(t,'?'),end);state.threads.pop();return w.focus.length===1&&w.page.length===0&&w.context.includes('⟦'+c.text.slice(k,end)+'⟧')&&w.context.length>200&&far.endsWith('⟧')})()",@"a selected word is shown in its sentence, within the limit");
    check(r,@"(()=>{const keep=state.threads,u=(question,date)=>({question,date});state.threads=[];const none=readerLanguage('lead?'),own=readerLanguage('ça veut dire quoi ?');state.threads=[{turns:[u('Pourquoi est-ce que la rivière tourne ?',1),u('Qui est le capitaine dans ce chapitre ?',2)]}];const code=readerLanguage('lead?'),other=readerLanguage('What is this?');state.threads=keep;return none===navigator.language&&own==='fr'&&readerLanguage('佐伯って誰？')==='ja'&&readerLanguage('Tu es sûr ? On ne la reverra plus ?')==='fr'&&code==='fr'&&other==='en'})()",@"short questions follow the reader's language");
    // Nothing names what is still ahead, and nothing that saw further comes back.
    check(r,@"(()=>{const keep=headings,c=chapters[0];headings=[{at:40,end:49,i:0,title:'Mara dies',full:'Mara dies'}];const ahead=chapterAt(0,0,45)+whereIs([0,0,20],30)+chapterAt(0,44,45),reached=chapterAt(0,0,50);headings=[{at:0,end:3,i:0,title:'One',full:'One'},{at:chapters[1].start+40,end:chapters[1].start+49,i:1,title:'Mara dies',full:'Mara dies'}];const before=chapterAt(1,0,chapters[1].start+30);headings=keep;return ahead==='(0%)'&&reached==='Mara dies'&&before==='One'})()",@"a later heading never names an earlier page");
    check(r,@"(()=>{const u={status:'verified',route:modelKey(),generation:state.generation,mode:'here',history:[],excerpts:[{range:[0,0,20]}],limit:500};return !eligible(u,499)&&eligible(u,500)&&eligible({...u,limit:undefined},20)&&!eligible({...u,limit:undefined},19)&&!eligible({...u,limit:undefined,history:[{}]},20)})()",@"an answer from further on stays out, whatever it quotes");
    check(r,@"(()=>{const keep=headings;headings=[{at:0,end:3,i:0,title:'One',full:'One'},{at:chapters[1].start+900,end:chapters[1].start+903,i:1,title:'Two',full:'Two'}];const tail=chapterAt(1,0),next=chapterAt(1,900);headings=keep;return tail==='One'&&next==='Two'})()",@"text well before a heading keeps the chapter before it");
    check(r,@"(()=>{const keep=outline.slice(),old=headings;headings=null;outline.splice(0,outline.length,{title:'Mara dies',p:point(1,0),level:0},{title:'Arrival',p:point(0,0),level:1});const first=bookHeadings()[0].full;outline.splice(0,outline.length,...keep);headings=old;return first==='Arrival'&&titleEnd({text:'x Mara     dies. Then',start:100},2,'Mara dies')===115&&titleEnd({text:'Chapter 17 MARA DIES Then',start:0},0,'Mara dies')===20&&titleEnd({text:'SEVENTEEN Mara’s death. Then',start:0},0,\"Mara's death\")===22&&titleEnd({text:'SEVENTEEN '+'x'.repeat(900)+' Mara dies. Then',start:0},0,'17. Mara Dies')===920&&titleEnd({text:'In 1812 '+'x'.repeat(900)+' Then',start:0},0,'Mara Dies — Pt. 2')>400&&titleEnd({text:'SEVENTEEN '+'x'.repeat(900)+' Mara dies. Then',start:0},0,'Chapter XVII: Mara Dies')===920&&titleEnd({text:'SEVENTEEN '+'x'.repeat(900),start:0},0,'Chapter 17')>400&&titleEnd({text:'XVII',start:0},0,'Mara dies')===4})()",@"a heading never borrows the name of a part still ahead");
    check(r,@"(()=>{const keep=chapters.slice(),seen=visibleText,c={...chapters[0],start:0,passages:null,breaks:[],links:[],text:'Mara walked by the river. '.repeat(1600)};chapters.splice(0,chapters.length,c);visibleText=()=>[[0,20000,29000]];const old=offsetOf;offsetOf=(p)=>p.at||0;const t={a:{i:0,at:0},b:{i:0,at:16200}},g=gather(t);c.text='Mara walked by the river. '.repeat(769)+'x'+'川'.repeat(3000)+'a'.repeat(6000);const mixed=gather(t),full=[];visibleText=()=>[[0,20000,22720],[1,0,1]];c.text=c.text.slice(0,20000)+'川'.repeat(2720);chapters.push({...c,start:c.text.length,text:'川'});for(let n=16100;n<16384;n+=40)full.push(...gather({a:t.a,b:{i:0,at:n}}).ranges);offsetOf=old;visibleText=seen;chapters.splice(0,chapters.length,...keep);return mixed.page.length===1&&full.every(([i,a,b])=>a<b)&&g.focus===1&&g.page.length===1&&g.page[0][1]===20000&&g.page[0][2]>25000&&g.ranges.reduce((n,x)=>n+x[2]-x[1],0)<=24576})()",@"a long selection still leaves room for the page");
    // A one-chapter book made of these paragraphs, for one search.
    js(r,@"window.tide='The tide went out and nobody spoke of it again that day, though the lamp burned on. '.repeat(6);window.within=(parts,f)=>{const keep=chapters.slice(),c={...chapters[0],start:0,passages:null,links:[]},starts=[0];for(const p of parts)starts.push(starts.at(-1)+p.length);c.text=parts.join('');c.breaks=starts.slice(1,-1);chapters.splice(0,chapters.length,c);try{return f(c,(q,k,limit=c.text.length)=>lookup(q,limit,[]).some(x=>x[1]<=starts[k]&&x[2]>starts[k]))}finally{chapters.splice(0,chapters.length,...keep)}};true");
    // The first place a name comes up is always there, however often or seldom it does later.
    check(r,@"within(Array.from({length:60},(_,k)=>tide+(k===1?'Young Starbuck. ':k===3?'Here is Mara. ':k>9?'Starbuck shouted and Starbuck ran and Starbuck fell. ':'')),(c,has)=>has('Starbuck',1)&&!has('starbuck',1)&&has('Mara Starbuck',3))",@"a name's first mention");
    check(r,@"within(Array.from({length:60},(_,k)=>k===3?tide.repeat(2)+'Here is Mara. ':tide+(k>9&&k<40?'The whale broke the boat, the oar, the line and the harpoon. '.repeat(3):'')),(c,has)=>has('Mara whale boat oar line harpoon',3)&&!has('mara whale boat oar line harpoon',3))",@"a name that comes up once, among stronger matches");
    check(r,@"within(Array.from({length:20},(_,k)=>tide+'Mara waited. '+(k===19?'Quartz. ':'')),(c)=>lookup('Mara quartz',c.text.length,[[0,c.breaks[18],c.text.length]]).some(x=>x[1]===0))",@"a first mention when the best match was already sent");
    check(r,@"within([tide,tide+'ガラスとネコ。',tide+'カメ。'],(c,has)=>has('ガ'.normalize('NFD'),1)&&!has('ガ'.normalize('NFD'),2)&&has('ﾈ',1))",@"one character, however it is typed");
    check(r,@"within(Array.from({length:60},(_,k)=>tide+(k===1?'山田一郎が来た。':k===3?'山田花子が来た。':k>9?'山田花子と山田花子と山田花子。':'')),(c,has)=>has('山田花子',3))",@"a whole Japanese name's first mention");
    // Nothing past the limit decides where the last paragraph is cut.
    check(r,@"(()=>{const long='Mara waited by the water and Lara did not come '.repeat(60),text=long.slice(0,700)+'. '+long.slice(700),cut=(tail)=>within([tide,text.slice(0,1000)+tail+text.slice(1000)],()=>JSON.stringify(lookup('Mara Lara',tide.length+900,[])));return cut('')===cut('. ')&&cut('')===cut('\\n')&&cut('').length>20})()",@"unread text never moves a passage");
    // A name or a quotation in another script doesn't change the language.
    check(r,@"['Her name was 李 and that is what they told me.','What does 李 mean?','Who is 山田花子?','What does ありがとう mean?','佐伯って誰でしたっけ？','Razumikhinは誰ですか','李是谁？','사에키는 누구예요?'].map(x=>languageOf([x])).join()==='en,en,en,en,ja,ja,zh,ko'&&bookLanguage([[0,0,400]])==='en'",@"the language around a quoted name");
    check(r,@"['Het was een koude avond in oktober en de wind blies door de straten. Hij liep langs het water en dacht aan wat zij hem had gezegd.','Gallia est omnis divisa in partes tres, quarum unam incolunt Belgae, aliam Aquitani, tertiam qui ipsorum lingua Celtae appellantur.','Il écrivait le mot dans son cahier et la pluie tombait sur les toits de la ville.'].map(x=>within([x],()=>bookLanguage([[0,0,x.length]]))).join()===',,fr'&&languageOf(['?','佐伯って誰？'])==='ja'",@"an unlisted language stays unnamed");
    // Short paragraphs reach the limit on passages, long ones the limit on size.
    check(r,@"(()=>{const size=(text)=>within(Array.from({length:60},()=>text),(c)=>{const found=lookup('Mara river stone lamp',c.text.length,[]);return [found.length,found.reduce((n,x)=>n+sent(x,c.text.length),0)]}),[many,light]=size(tide+'Mara by the river. '),[few,heavy]=size((tide+'Mara by the river. ').repeat(3));return many>=22&&light<searchLimit&&few<many&&heavy<=searchLimit&&heavy>searchLimit-2000&&within(Array.from({length:60},(_,k)=>k<3?tide.repeat(2)+['Mara. ','Lara. ','Sara. '][k]:tide+(k>9&&k<36?'The river, the stone, the whale and the boat. '.repeat(3):'')),(c)=>lookup('Mara Lara Sara river stone whale boat',c.text.length,[]).length)===24})()",@"both limits of a search");
    // The first pages repeat every name, and one character can be a word.
    check(r,@"(()=>{const c={...chapters[0],start:0,passages:null,breaks:[],links:[]},keep=chapters.slice(),use=(text)=>{chapters.splice(0,chapters.length,{...c,text,passages:null})};use('Mara walked by the river. '.repeat(8));const few=seek('Mara',doc.total).length;use('父が土地を売った。'.repeat(60));const one=seek('父',doc.total).length;use('Jump here and read on.');chapters[0].links=[[0,9],[10,4]];const part=[mostlyLinks([0,0,12]),mostlyLinks([0,5,22])];chapters.splice(0,chapters.length,...keep);return few>0&&one>0&&part.join()==='true,false'})()",@"early pages, single characters and links that overlap a passage");
    // A follow-up goes with the page on screen, wherever its first question was.
    check(r,@"(()=>{const keep=thread.a;goPage(3);const seen=visibleText(),t={...thread,a:point(0,0),b:undefined},f=freeze(t,'And here?'),page=f.excerpts.filter(x=>f.page.includes(x.id)).map(x=>x.range),all=f.excerpts.map(x=>x.range);const ok=page.length>0&&page[0][0]===seen[0][0]&&page[0][1]===seen[0][1]&&page.at(-1)[2]===seen.at(-1)[2]&&all.some(x=>x[0]===0&&x[1]===0)&&all.every(([i,a,b],k)=>all.every(([j,c,d],m)=>k===m||i!==j||b<=c||d<=a))&&all.every((x,k)=>!k||endOf(all[k-1])<=endOf(x));goPage(0);return ok})()",@"a follow-up sends the page on screen and the first passage");
    // Search copes with accents, ligatures and scripts without spaces.
    check(r,@"terms('Micromégas œil').join()===terms('micromegas OEIL').join()&&terms('八十万円で売った').includes('十万')&&terms('父が土地').includes('土地')&&terms('a river').join()==='river'&&terms('ガラス').join()==='ガラ,ラス'",@"words match across spellings and scripts");
    check(r,@"(()=>{const c=chapters[0],old=c.links,[i,a,b]=passagesOf(0,doc.total)[0];c.links=[[a,b-a]];const skip=mostlyLinks([i,a,b]),none=!seek(c.text.slice(a,b),b).length;c.links=[];const read=!mostlyLinks([i,a,b]);c.links=old;return skip&&none&&read})()",@"contents pages are never searched");
    // Models straighten quotes and dashes. The book's own words still match.
    check(r,@"(()=>{const t='He said “the river’s edge — gone” twice.',at=q=>{const p=locate(t,q);return p&&t.slice(...p)};return at('\"the river\\'s  edge - gone\"')==='the river’s edge — gone'&&at('river’s edge')==='river’s edge'&&!at('the rivers edge')&&!at('…')&&!at('he')})()",@"quotes match through punctuation");
    check(r,@"(()=>{const x=freeze(thread,'Where?').excerpts[0],turn={excerpts:[x]};x.text=extract(x.range);return verify(turn,{answer:'It’s the author’s view.',sources:[{id:x.id,quote:'never in this book'},{id:'other',quote:x.text.trim().slice(0,30)},{id:x.id,quote:x.text.trim().slice(0,30)}]})&&turn.answer==='It’s the author’s view.'&&turn.sources.length===1&&interval(turn.sources[0].a,turn.sources[0].b).toString()===turn.sources[0].quote&&!verify(turn,{answer:' '})})()",@"an answer stands and only quotes from the book become links");
    require(!r.captured,@"no surprise request");
    // A long answer arrives under its question, then stays where it was read.
    size(r,1024,720);
    js(r,@"askHere(true);thread.draft='Why does the river bend?';compose();sendQuestion();window.part=(text,reset)=>receivePart({id:busy.id,text,reset});window.box=()=>$(busy.id).querySelector('.answer');window.row=()=>$(thread.turns.at(-1).id).firstChild.getBoundingClientRect().top-askBody.getBoundingClientRect().top;true");
    check(r,@"/Thinking/.test(ask.textContent)&&box().hidden",@"waiting says so");
    check(r,@"part('It **bends** because <img src=x onerror=alert(1)>');box().querySelector('strong').textContent==='bends'&&!box().querySelector('img')&&box().textContent.includes('<img')&&!/Thinking/.test(ask.innerText)",@"answer text never becomes markup");
    check(r,@"(()=>{part('\\n\\n## The bank\\n\\n- soft *clay*\\n- roots\\n\\n3. third');const b=box();return b.querySelector('h4').textContent==='The bank'&&b.querySelectorAll('ul li').length===2&&b.querySelector('em').textContent==='clay'&&b.querySelector('ol').start===3})()",@"headings and lists are drawn");
    check(r,@"(()=>{const d=t=>{const b=node('div');drawAnswer(b,t);return b},q=(t,s)=>d(t).querySelectorAll(s);const code=q('Look:\\n```js\\nconst a = *b*;\\n\\nrun();\\n```\\nDone.','pre'),table=q('| Who | What |\\n|---|:-:|\\n| Ann | **oak** |\\n| Bo | a\\\\|b |','td'),nest=d('1. one\\n   - a\\n   - b\\n2. two\\n   more\\n3. three');return code.length===1&&code[0].textContent==='const a = *b*;\\n\\nrun();'&&table.length===4&&!!table[1].querySelector('strong')&&table[3].textContent==='a|b'&&nest.querySelectorAll('ol').length===1&&nest.querySelector('ol').children.length===3&&nest.querySelectorAll('ol ul li').length===2&&/two\\nmore/.test(nest.textContent)})()",@"code, tables and nested lists are drawn");
    check(r,@"(()=>{const d=t=>{const b=node('div');drawAnswer(b,t);return b};const v=d('> O Rose\\n> thou art sick\\n\\nUse `a*b*c` and [this](https://x.test).\\n\\n---');box().append(v);const two=getComputedStyle(v.querySelector('blockquote')).whiteSpace.includes('pre-line')||getComputedStyle(v.querySelector('blockquote')).whiteSpaceCollapse==='preserve-breaks';v.remove();return two&&v.querySelector('blockquote').textContent==='O Rose\\nthou art sick'&&v.querySelector('code').textContent==='a*b*c'&&!v.querySelector('a')&&/and this\\.$/.test(v.children[1].textContent)&&!/---/.test(v.textContent)})()",@"verse keeps its lines, and links and rules leave no trace");
    check(r,@"(()=>{const first=box().firstChild;for(let i=0;i<60;i++)part('\\n\\nParagraph '+i+' '+'of the slow river '.repeat(12));return first===box().firstChild&&inside(ask)&&row()>=0&&row()<6&&askBody.scrollHeight>askBody.clientHeight*2})()",@"a growing answer keeps its question at the top");
    check(r,@"(()=>{askBody.dispatchEvent(new WheelEvent('wheel'));askBody.scrollTop+=200;const at=askBody.scrollTop;part('\\n\\nMore.');return askBody.scrollTop===at})()",@"scrolling takes over");
    [r answer:r.request result:@{@"answer":[@"" stringByPaddingToLength:30000 withString:@"The river bends slowly. Then it turns.\n\n" startingAtIndex:0],@"sources":@[]}];
    check(r,@"!busy&&thread.turns[0].status==='verified'&&thread.turns[0].answer.length>29000",@"a long answer is kept whole");
    check(r,@"(()=>{const h=JSON.parse(outgoing(freeze(thread,'And then?'))).history;return h.length===1&&h[0].answer===thread.turns[0].answer})()",@"a follow-up remembers a long answer");
    check(r,@"(()=>{const one=thread.turns[0];for(let i=0;i<150;i++)thread.turns.push({...one,id:newID(),question:'Question '+i,answer:one.answer.slice(0,6000)});const f=freeze(thread,'And now?'),h=JSON.parse(outgoing(f)).history;return h.at(-1).question==='Question 149'&&h.length>=10&&h.reduce((n,x)=>n+length8(x.question+x.answer),0)<=64010&&length8(JSON.stringify({...f,asked:0}))<4096&&length8(JSON.stringify(state.threads))<2097152})()",@"a hundred and fifty exchanges stay small");
    check(r,@"(()=>{const u=thread.turns.at(-1),old=u.answer;u.answer='é'.repeat(32768)+'\\n\\n'+'é'.repeat(9000);const [{length}]=earlier(thread);u.answer='é'.repeat(20000)+'\\n\\n'+'é'.repeat(20000);const at=earlier(thread)[0].length;u.answer=old;thread.turns.length=1;return length<=32768&&length>30000&&at===20000})()",@"an oversized answer is cut between paragraphs");
    // A stopped answer keeps what was written, and never counts as context.
    js(r,@"thread.draft='Again?';compose();sendQuestion();part('Half an answer');true");
    check(r,@"$('submitQuestion').click();thread.turns.at(-1).status==='interrupted'&&/Half an answer/.test(ask.innerText)&&/Stopped/.test(ask.innerText)&&freeze(thread,'?').history.length===1",@"Stop keeps the part already written");
    // Questions from other discussions are listed. Their answers come back only when asked for.
    js(r,@"window.past=(question,answer,more={})=>{const t={id:newID(),a:point(0,0),draft:'',turns:[]};t.turns.push({id:newID(),thread:t.id,question,answer,status:'verified',mode:'here',route:modelKey(),generation:state.generation,date:Date.now(),history:[],excerpts:[excerpt([0,0,20])],sources:[],limit:30,...more});state.threads.push(t);return t};window.kept=state.threads.slice();window.fresh=()=>{const t={id:newID(),a:point(0,0),draft:'',turns:[]};state.threads.push(t);return t};true");
    check(r,@"(()=>{past('Who is the ferryman?','Think of a lighthouse keeper.');past('What does April mean here?','A month.');past('Later?','Mara dies.',{limit:doc.total+1});past('Whole?','All of it.',{mode:'whole'});past('Stopped?','Half',{status:'interrupted'});past('Elsewhere?','Private.',{route:JSON.stringify(['other','m'])});past('Same agent?','Other company.',{route:JSON.stringify(['fixture','two'])});past('Broken?','x',{route:'[\"codex\",null]'});past('Unknown?','x',{route:undefined});const old=past('Left out?','Short.',{limit:undefined}),n=limitOf(fresh());old.a=point(0,0);old.b=point(chapters.length-1,chapters.at(-1).text.length);const f={...freeze(fresh(),'What did you compare the ferryman to?'),id:'x'},{rows,older}=f.asked,found=recall('ferryman',f),none=recall('zyzzyva',{...f,question:'zyzzyva?'}),again=remembered({...f,recalled:[{turn:found[0].turn.id}]}).length;return older===0&&rows.some(x=>/ferryman/.test(x))&&n<doc.total&&!rows.some(x=>/Later|Whole|Stopped|Elsewhere|Same agent|Broken|Unknown|Left out/.test(x))&&!/lighthouse/.test(outgoing(f))&&found.length===1&&found[0].turn.answer.includes('lighthouse')&&!none.length&&again===remembered(f).length-1})()",@"only earlier questions this company answered, up to here");
    check(r,@"(()=>{const was=state.threads;state.threads=kept.slice();past('Who is at the river?','Think of a lighthouse keeper.');for(let i=0;i<9;i++)past('Filler '+i,'x');const f={...freeze(fresh(),'What did you compare the river to earlier?'),id:'x',limit:doc.total},found=recall('Who is at the river?',f);state.threads=was;return found.length===1&&/river/.test(found[0].turn.question)})()",@"a word found nowhere never hides the exchange that matches");
    check(r,@"languageOf(['¿Me puedes explicar esto?'])!=='en'&&languageOf(['Me explica isso?'])!=='en'&&languageOf(['Tu peux me résumer ?'])==='fr'&&languageOf(['Quiz me on something you told me about.'])==='en'&&languageOf(['Quiz me on chapter four'])!=='fr'",@"small words shared between languages don't decide");
    check(r,@"(()=>{const s=(a,b)=>sameCompany(JSON.stringify(a),JSON.stringify(b));return s(['codex','a'],['codex','b'])&&s(['gemini','a'],['gemini',''])&&!s(['codex','a'],['claude','a'])&&s(['opencode','x/a'],['opencode','x/a'])&&s(['opencode','a\"b'],['opencode','a\"b'])&&!s(['opencode','claude-x'],['opencode','gemini-4'])&&!s(['opencode','router/anthropic/a'],['opencode','router/openai/b'])&&[undefined,'[\"codex\",null]','[\"codex\",','[\"codex\",\"a\\\\q\"]','null','\"ab\"',{toString:null}].every(x=>!sameCompany(x,x)&&!sameCompany(x,JSON.stringify(['codex','a'])))})()",@"another model of the same company, and only when that is certain");
    check(r,@"(()=>{const c=chapters[0],k=c.text.indexOf('river'),t=past('meaning?','Water.');t.a=point(0,k);t.b=point(0,k+5);for(let i=0;i<60;i++)past('Filler '+i,'x');const f=freeze(fresh(),'?');const few=f.asked.rows.length===40&&f.asked.older>=20;state.threads=state.threads.filter(x=>x===t||kept.includes(x));const one=askedBefore(f);return few&&one.rows[0]==='“river” meaning?'&&length8(JSON.stringify(f.asked))<4096})()",@"a looked-up word is named, and a long list says what it leaves out");
    js(r,@"state.threads=kept.slice();const ferry=past('Who is the ferryman?','Think of a lighthouse keeper.');compose();thread.draft='What did you compare the ferryman to?';sendQuestion();searchAsked({id:busy.id,query:'Who is the ferryman?'});true");pump(.2);
    NSDictionary *back=[NSJSONSerialization JSONObjectWithData:[r.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    require([back.allKeys isEqual:@[@"asked"]] && [[back[@"asked"] firstObject][@"answer"] containsString:@"lighthouse"] && [[back[@"asked"] firstObject] count]==3,@"an earlier answer comes back when asked for");
    check(r,@"/Reading what you asked before/.test(ask.innerText)&&busy.recalled.length===1&&!busy.searches",@"what comes back is recorded and shown");
    [r answer:r.request result:@{@"answer":@"A lighthouse keeper.",@"sources":@[]}];
    check(r,@"(()=>{const d=askBody.lastChild.querySelector('.shared');d.open=true;d.dispatchEvent(new Event('toggle'));const ok=/One earlier answer/.test(d.textContent)&&/other questions? you asked/.test(d.textContent);thread.turns.pop();state.threads=kept.slice();compose();return ok})()",@"what was shared counts other questions");
    // Names the model guessed for its search are pointed out.
    js(r,@"thread.draft='Who drew it?';compose();sendQuestion();busy.limit=doc.total;searchBook({id:busy.id,query:'Zachary Quill map river October'});true");pump(.2);
    NSDictionary *sent=[NSJSONSerialization JSONObjectWithData:[r.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    require([sent[@"passages"] count]>0 && [r.record[@"state"][@"threads"] description].length,@"a search returns passages");
    check(r,@"/Reading what it found/.test(ask.innerText)&&busy.searches.length===1&&busy.excerpts.every(x=>x.text===undefined)",@"the search is recorded and shown");
    [r answer:r.request result:@{@"answer":@"Zachary drew the river map.",@"sources":@[@{@"id":[sent[@"passages"] firstObject][@"id"],@"quote":[[sent[@"passages"] firstObject][@"text"] substringToIndex:40]}]}];
    check(r,@"thread.turns.at(-1).sources.length===1&&thread.turns.at(-1).unknown.join()==='Zachary'&&/Not in this much of the book: Zachary/.test(ask.innerText)",@"found words can be quoted, and a guessed name is flagged");
    check(r,@"(()=>{const d=askBody.lastChild.querySelector('.shared');d.open=true;d.dispatchEvent(new Event('toggle'));return d.querySelectorAll('blockquote').length===thread.turns.at(-1).excerpts.length&&/Searched the book/.test(d.textContent)&&!/Zachary/.test(d.textContent)&&/earlier exchange/.test(d.textContent)})()",@"what was shared includes the search, without words that could spoil");
    pump(.5);
    [r.window performClose:nil];pump(.4);
    // Passages saved with their words by an earlier version still open, and shrink.
    r=start(base,path);
    js(r,passages);
    check(r,@"(()=>{const t=state.threads.find(t=>t.turns.some(u=>u.searches));return !readOnly&&t.turns.length===3&&t.turns.every(u=>u.excerpts.every(x=>x.sum))})()",@"questions reopen by reference");
    check(r,@"(()=>{const x=state.threads.find(t=>t.turns.length).turns[0].excerpts[0],{sum}=x;x.text=extract(x.range);delete x.sum;validateState();const old=!readOnly;x.sum='0';delete x.text;const keep=state;validateState();const changed=readOnly;state=keep;readOnly=false;x.sum=sum;return old&&changed})()",@"older copies load, and changed text is noticed");
    [r.window performClose:nil];pump(.3);
}
// A word is looked up beside its line, in a thread of its own.
static void wordFlow(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    size(r,1400,860);
    js(r,passages);
    js(r,@"state.coverage=[];window.card=()=>wordCard.innerText;window.press=(name)=>[...wordCard.querySelectorAll('button')].find(b=>b.getAttribute('aria-label')===name||b.textContent===name).click();window.choose=(w)=>pick(w,w);window.offers=()=>!tail.querySelector('[data-action=define]').hidden;goPage(0);active=capture();true");
    check(r,@"choose('willows')!=='hidden'&&offers()&&(pick('A river leaves','in the trees.'),!offers())&&!definable({a:{i:0},b:{i:0},text:'  '})",@"a word can be defined, a passage can't");
    js(r,@"choose('willows');tail.querySelector('[data-action=define]').click();true");pump(.1);
    NSDictionary *wire=[NSJSONSerialization JSONObjectWithData:[r.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    require([wire[@"question"] isEqual:@"?"] && [wire[@"context"] containsString:@"⟦willows⟧"] && [wire[@"asked"][@"words"] count]==0,@"Define asks what the word means here");
    for (int i=0;i<100&&![js(r,@"!!word&&!wordCard.hidden&&inside(wordCard)") boolValue];i++) pump(.03);
    check(r,@"word&&ask.hidden&&tail.hidden&&inside(wordCard)&&/^willows/.test(card())&&/Thinking/.test(card())&&/Stop/.test(card())&&CSS.highlights.get('defining').size===1||[!!word,ask.hidden,tail.hidden,wordCard.hidden,JSON.stringify(wordCard.getBoundingClientRect()),innerWidth,innerHeight,card(),CSS.highlights.get('defining')?.size].join()",@"a card opens by the word");
    check(r,@"(()=>{const c=wordCard.getBoundingClientRect(),q=interval(word.a,word.b).getBoundingClientRect();return wordSide==='beside'&&c.left>book.getBoundingClientRect().right-1&&c.top<q.bottom})()",@"the margin holds the card when it has room");
    js(r,@"receivePart({id:busy.id,text:'Trees with *thin* branches'});true");
    check(r,@"wordCard.querySelector('.answer em').textContent==='thin'",@"its answer arrives as it is written");
    check(r,@"(()=>{const close=wordCard.querySelector('.head button');close.focus();receivePart({id:busy.id,text:' that bend'});return close.isConnected&&document.activeElement===close})()",@"the buttons stay put while it grows");
    [r answer:r.request result:@{@"answer":@"Trees with *thin* branches that grow near water.",@"sources":@[]}];
    check(r,@"!busy&&/near water/.test(card())&&/Ask more/.test(card())&&!/Stop/.test(card())&&/near water/.test($('wordStatus').textContent)",@"the card shows the answer");
    // Every size keeps the card in the window and off the word.
    for (NSArray *s in @[@[@1400,@860],@[@1060,@800],@[@700,@600],@[@480,@360]]) {
        size(r,[s[0] doubleValue],[s[1] doubleValue]);
        for (NSNumber *type in @[@14,@21,@42]) {
            check(r,[NSString stringWithFormat:@"change({...prefs,size:%@});travel(point(0,chapters[0].text.indexOf('willows')));closeWord();choose('willows');define();(()=>{const c=wordCard.getBoundingClientRect();return inside(wordCard)&&inside(wordCard.querySelector('.foot'))&&![...interval(word.a,word.b).getClientRects()].some(q=>overlaps(c,q))})()",type],[NSString stringWithFormat:@"card at %@ by %@, size %@",s[0],s[1],type]);
        }
    }
    size(r,1400,860);
    js(r,@"change({...prefs,size:21});travel(point(0,0));closeWord();window.clear=()=>inside(wordCard)&&![...interval(word.a,word.b).getClientRects()].some(q=>overlaps(wordCard.getBoundingClientRect(),q));true");
    // It follows its word through a resize, a docked panel and scrolling.
    js(r,@"goPage(0);active=capture();choose('willows');define();true");
    size(r,760,700);
    check(r,@"!!word&&clear()",@"a resize keeps the card by its word");
    size(r,1400,860);
    check(r,@"openNav('Find');!!word&&nav.classList.contains('docked')&&clear()",@"a docked panel moves the card along");
    js(r,@"closePanels();closeWord();true");
    size(r,1500,860);
    check(r,@"goPage(0);active=capture();choose('willows');define();const was=wordSide;toggleType();const p=openGlance();was==='beside'&&!!word&&p.classList.contains('docked')&&clear()&&!overlaps(wordCard.getBoundingClientRect(),p.getBoundingClientRect())",@"a docked panel never lies under the card");
    js(r,@"closePanels();closeWord();true");
    size(r,480,640);
    check(r,@"goPage(0);active=capture();choose('In April');define();openNav('Find');const gone=!word;closePanels();state.threads=state.threads.filter(t=>wordText(t)==='willows');stopQuestion();gone",@"a panel over the page closes the card");
    js(r,@"change({...prefs,pages:false});travel(point(0,chapters[0].text.indexOf('willows')));choose('willows');define();view.scrollTop+=interval(word.a,word.b).getBoundingClientRect().top-100;true");pump(.1);
    check(r,@"!!word&&clear()&&wordSide==='under'",@"the card opens under a word near the top");
    js(r,@"view.scrollTop-=innerHeight-260;true");pump(.1);
    check(r,@"!!word&&clear()&&wordSide==='over'",@"scrolling never pushes the card off the window");
    js(r,@"closeWord();change({...prefs,pages:true});true");
    size(r,1400,860);
    js(r,@"travel(point(0,0));true");
    check(r,@"(()=>{choose('willows');define();const again=!busy&&/near water/.test(card())&&state.threads.length===1;press('Close');return again&&!word&&wordCard.hidden&&!CSS.highlights.has('defining')&&state.threads.length===1})()",@"a word looked up before answers at once");
    key(r,@"\033",53,0);
    js(r,@"choose('willows');define();true");
    key(r,@"\033",53,0);
    check(r,@"!word&&wordCard.hidden&&!!doc",@"Escape closes the card");
    check(r,@"choose('willows');define();turn(1);settle();!word",@"turning the page closes it");
    js(r,@"goPage(0);active=capture();choose('willows');define();press('Ask more');true");
    check(r,@"!word&&!ask.hidden&&thread.word&&!busy&&document.activeElement===question&&/Define/.test(askBody.innerText)&&/near water/.test(askBody.innerText)",@"Ask more continues without asking again");
    js(r,@"thread.draft='Why by a river?';sendQuestion();true");pump(.1);
    wire=[NSJSONSerialization JSONObjectWithData:[r.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    require([wire[@"history"] count]==1 && [[wire[@"history"] firstObject][@"answer"] containsString:@"near water"],@"the discussion knows the definition");
    // A question being answered is never dropped for a word.
    check(r,@"closePanels();choose('river');define();busy&&busy.question!=='?'&&/Waiting for your last/.test(card())&&!word.turns.length&&wordCard.querySelector('.foot').hidden",@"a word waits for a question");
    [r answer:r.request result:@{@"answer":@"Their roots like wet soil.",@"sources":@[]}];
    pump(.1);
    check(r,@"busy?.question==='?'&&busy.thread===word.id&&busy.asked===1&&busy.words===1",@"then it is looked up");
    wire=[NSJSONSerialization JSONObjectWithData:[r.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    require([wire[@"asked"][@"words"] isEqual:@[@"willows"]] && [wire[@"asked"][@"rows"] count]==1 && [[wire[@"asked"][@"rows"] firstObject] containsString:@"Why by a river?"],@"words go as a list apart from questions");
    check(r,@"choose('record');define();state.threads.length===2&&busy.thread===word.id&&wordText(word)==='record'&&/Thinking/.test(card())",@"a second word replaces one still being looked up");
    check(r,@"press('Stop');!busy&&/Stopped/.test(card())&&(press('Try again'),busy?.thread===word.id&&word.turns.length===1)",@"Stop, then try again");
    pump(.1);
    [r answer:r.request result:@{@"error":@"failed"}];
    check(r,@"!busy&&/No answer came back/.test(card())&&(press('Close'),state.threads.length===1)",@"a failed word leaves nothing behind");
    js(r,@"choose('record');define();closeWord();true");pump(.1);
    [r answer:r.request result:@{@"answer":@"A mark left behind.",@"sources":@[]}];
    check(r,@"!word&&state.threads.length===2&&(choose('record'),define(),/mark left/.test(card()))",@"an answer that arrives late is kept");
    check(r,@"closeWord();showIndex();const rows=askBody.innerText;closePanels();/willows/.test(rows)&&/record/.test(rows)&&/1 discussion · 1 word/.test(rows)&&!/^\\?$/m.test(rows)",@"the index names the words");
    check(r,@"(()=>{const list=wordList(Array.from({length:900},(_,k)=>({t:{a:point(0,k%90),b:point(0,k%90+9)}})));return list.words.length>20&&list.words.reduce((n,x)=>n+length8(x),0)<=2048&&list.words.length+list.more<=90})()",@"the word list stays short");
    // The card and the index stay in step.
    js(r,@"showIndex();choose('record');define();true");
    check(r,@"/mark left/.test(card())&&(state.threads.find(t=>t.a.byte===word.a.byte&&t!==word)===undefined)&&(dropQuestion(word),!word&&wordCard.hidden)",@"deleting a word closes its card");
    check(r,@"undoRemoval();closePanels();askHere(true);thread.draft='Why?';sendQuestion();following=false;choose('river');define();showIndex();state.threads.length===3",@"a word waits beside a question");
    js(r,@"closePanels();choose('river');define();true");
    check(r,@"/Waiting/.test(card())&&(stopQuestion(),!busy&&/Look up/.test(card())&&!following)",@"a stopped question frees the word that waited");
    js(r,@"window.listed=()=>[...askBody.querySelectorAll('.terms button')].map(b=>b.textContent);press('Look up');true");
    check(r,@"busy?.thread===word.id&&!following&&(closeWord(),showIndex(),listed().includes('river'))",@"looking up beside a discussion doesn't scroll it");pump(.1);
    [r answer:r.request result:@{@"error":@"failed"}];
    check(r,@"!listed().includes('river')&&(closePanels(),thread=null,state.threads=state.threads.filter(t=>t.word),state.threads.length===2)",@"a failed word leaves the list too");
    // Nothing is chosen for the reader. The word waits while they pick.
    js(r,@"useModel(null);choose('river');define();true");
    check(r,@"!busy&&/Choose a model/.test(card())&&(press('Choose a model'),modelsOpen()&&ask.hidden&&wordText(word)==='river')",@"a word asks for a model first, from its card");
    check(r,@"document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));!modelsOpen()&&wordText(word)==='river'&&/Choose a model/.test(card())&&wordCard.contains(document.activeElement)",@"closing the menu leaves the word");
    js(r,@"press('Choose a model');receiveModel({provider:'fixture',label:'Offline',model:'fixture',name:'Fixture'});drawWord();window.stayed=modelsOpen()&&/Choose a model/.test(card());wordCard.querySelector('.foot button').focus();document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));true");pump(.1);
    check(r,@"stayed&&!modelsOpen()&&ask.hidden&&!busy&&/Look up/.test(card())&&document.activeElement===wordCard",@"a model chosen in another window sends nothing");
    js(r,@"closeWord();useModel(null);choose('river');define();press('Choose a model');receiveModel({provider:'fixture',label:'Offline',model:'fixture',name:'Fixture'});[...modelMenu.querySelectorAll('.model')].find(b=>/Fixture/.test(b.textContent)).click();true");pump(.1);
    check(r,@"!modelsOpen()&&busy?.thread===word?.id",@"choosing that one here looks the word up");
    js(r,@"stopWord();closeWord();true");
    size(r,480,360);
    js(r,@"useModel(null);choose('river');define();press('Choose a model');true");
    check(r,@"(()=>{const out=[];for(const top of [60,110,160,210,260]){wordCard.style.top=top+'px';wordCard.style.bottom='auto';placeModels();const l=modelMenu.querySelector('.list').getBoundingClientRect(),b=modelMenu.getBoundingClientRect();if(l.height<37||b.top<0||b.bottom>innerHeight)out.push([top,l.height,b.top,b.bottom].join('/'))}return !out.length||out.join()})()",@"a short window still shows models to choose");
    size(r,1060,800);
    js(r,@"closeWord();useModel(null);choose('river');define();press('Choose a model');closeWord();true");pump(.1);
    check(r,@"!modelsOpen()&&(receiveModel({provider:'fixture',label:'Offline',model:'fixture',name:'Fixture'}),!busy&&!word)",@"leaving the word closes its menu");
    js(r,@"useModel(null);choose('river');define();press('Choose a model');[...modelMenu.querySelectorAll('.model')].find(b=>/Fixture/.test(b.textContent)).click();true");pump(.2);
    check(r,@"!modelsOpen()&&ask.hidden&&busy?.thread===word.id&&/Thinking/.test(card())",@"choosing one looks the word up");
    js(r,@"closeWord();stopQuestion();forgetWord(state.threads.at(-1));true");
    check(r,@"state.threads.length===2&&state.threads.every(t=>t.turns.length)",@"no empty thread remains");
    // Only the lookup itself gives way, not a follow-up that happens to be a question mark.
    js(r,@"choose('willows');define();askMore();thread.draft='?';sendQuestion();closePanels();choose('river');define();true");
    check(r,@"busy?.question==='?'&&busy.thread!==word.id&&!word.turns.length",@"a follow-up is never dropped for a word");
    js(r,@"closeWord();stopQuestion();thread=null;closePanels();choose('river');define();thread=word;compose();true");pump(.1);
    check(r,@"!ask.hidden&&$('submitQuestion').textContent==='Stop'&&(choose('pasture'),define(),busy.thread===word.id&&!ask.hidden&&$('submitQuestion').textContent==='Send'&&/Stopped/.test(askBody.innerText))",@"an open discussion sees its question replaced");
    // Turning questions off, or deleting them, takes the card along.
    check(r,@"setDisabled(true);const off=!word&&wordCard.hidden&&!busy&&!CSS.highlights.has('defining');setDisabled(false);off",@"Disable Ask closes the card");
    check(r,@"closePanels();thread=null;choose('willows');define();/near water/.test(card())&&($('clearThreads').click(),$('confirm').querySelector('button').click(),!word&&!state.threads.length)",@"deleting questions closes the card");
    js(r,@"goPage(0);active=capture();true");
    // Answers see as far as the reader has read. A look ahead doesn't count.
    check(r,@"(()=>{const far=(...list)=>{state.coverage=list;return furthest()};return far()===0&&far([0,0,90])===90&&far([0,0,90],[0,50000,51000])===90&&far([0,0,90],[0,50000,56000])===56000&&far([0,0,90],[0,3000,3100])===3100&&far([0,40000,41000])===0})()",@"a place counts once it has been read");
    check(r,@"(()=>{goPage(1);settle();const end=endOf(visibleText().at(-1));state.coverage=[[0,0,end]];goPage(0);settle();active=capture();originPoint=null;const t={a:point(0,0),turns:[]},far=limitOf(t)===end&&pageEnd()<end;startReread();const back=limitOf(t)===pageEnd()&&furthest()===pageEnd(),undone=undoRemoval()&&limitOf(t)===end;return far&&back&&undone})()",@"a reread starts from this page, and can be undone");
    check(r,@"(()=>{const seen=visibleText,was=state.coverage;goPage(1);active=capture();visibleText=()=>[];startReread();const at=chapters[active.i].start+offsetOf(active),ok=at>0&&furthest()===at;visibleText=seen;undoRemoval();state.coverage=was;goPage(0);active=capture();return ok})()",@"a reread from a picture keeps what came before");
    js(r,@"closePanels();const end=doc.total;state.coverage=chapters.map((c,i)=>[i,0,c.text.length]);travel(point(chapters.length-1,0));visit(point(0,0));askHere(true);$('askScope').click();true");
    check(r,@"!!originPoint&&limitOf(thread)===doc.total&&/Start a reread/.test($('spoilers').textContent)&&/read to the end/.test($('spoilers').textContent)",@"a visit keeps the place read");
    js(r,@"showLater=true;query='river';findHits();[...$('spoilers').querySelectorAll('button')].at(-1).click();true");
    check(r,@"!originPoint&&!showLater&&limitOf(thread)===pageEnd()&&limitOf(thread)<doc.total&&hits.every(h=>chapters[h.i].start+h.b<=pageEnd())",@"a reread from a visit hides what came after");
    key(r,@"z",6,NSEventModifierFlagCommand);
    check(r,@"limitOf(thread)===doc.total&&$('spoilers').matches(':popover-open')&&originPoint?.i===chapters.length-1&&document.activeElement===$('spoilers').querySelector('input')",@"Command Z undoes a reread and its place");
    check(r,@"(()=>{const b=$('spoilers').getBoundingClientRect(),q=$('askScope').getBoundingClientRect();return inside($('spoilers'))&&b.top>=60&&!overlaps(b,q)&&$('spoilers').scrollHeight<=$('spoilers').clientHeight+1})()",@"the spoiler setting is whole and clear of its button");
    js(r,@"$('spoilers').hidePopover();closePanels();change({...prefs,pages:false});travel(point(0,0));originPoint=null;state.coverage=[];window.late=point(chapters.length-1,40);active=late;dirty=true;true");
    check(r,@"(()=>{const t={a:point(0,0),turns:[]},ok=limitOf(t)===pageEnd()&&limitOf(t)<chapters.at(-1).start;askHere(true);const here=thread.a.i===0&&(f=>f.limit===pageEnd()&&f.excerpts.length>0&&f.excerpts.every(x=>endOf(x.range)<=pageEnd()))(freeze(thread,'Why?'));closePanels();state.threads=state.threads.filter(t=>t.turns.length);thread=null;return ok&&here})()",@"scrolling back leaves the place ahead at once");
    // In one step, before the reader's own timers settle the place.
    check(r,@"(()=>{window.art=[1,2,3].map(()=>{const d=document.createElement('div');d.style.cssText='height:900px;background:#888';chapters[0].el.querySelector('p').after(d);return d});view.scrollTop+=art[1].getBoundingClientRect().top-view.getBoundingClientRect().top;active=late;dirty=true;const p=capture(),first=chapters[0].el.querySelector('p').textContent,ok=!pageEnd()&&p.i===0&&offsetOf(p)>0&&chapters[0].text.slice(0,offsetOf(p)).trim().endsWith(first.trim())&&limitOf({a:point(0,0),turns:[]})===offsetOf(p);return ok||JSON.stringify({p,end:pageEnd(),limit:limitOf({a:point(0,0),turns:[]}),coverage:state.coverage,originPoint,top:view.scrollTop,height:view.clientHeight})})()",@"scrolling back to pictures leaves the place ahead too");
    js(r,@"art.forEach(d=>d.remove());travel(point(0,0));true");
    check(r,@"(()=>{query='river';hitLimit=doc.total+9000;hits=[{i:chapters.length-1,a:0,b:5}];hit=-1;showLater=false;nextHit(1);const ok=hits.every(h=>chapters[h.i].start+h.b<=hitLimit)&&hitLimit<chapters.at(-1).start+5;query='';return ok})()",@"Find next checks its matches again");
    js(r,@"change({...prefs,pages:true});state.coverage=chapters.map((c,i)=>[i,0,c.text.length]);travel(point(chapters.length-1,0));true");
    check(r,@"(()=>{const keep=chapters.map(c=>c.start),total=doc.total;chapters.forEach((c,i)=>c.start+=i*9000);originPoint=point(chapters.length-1,0);state.coverage=[[0,0,chapters[0].text.length]];const far=reached()===furthest()&&furthest()<9000;state.coverage.push([chapters.length-1,0,1]);const close=reached()===furthest();chapters.forEach((c,i)=>c.start=keep[i]);return far&&close})()",@"going back from a look ahead leaves it out");
    // A lookup cut short by closing the book is gone when it opens again.
    check(r,@"closePanels();travel(point(chapters.length-1,0));selectedRange({a:point(0,0),b:point(0,1)});define(true);!word&&!busy",@"a word off the page can't be looked up");
    check(r,@"query='';travel(point(0,0));choose('river');define();!!word&&busy?.thread===word.id",@"one more word");pump(.3);
    [r.window performClose:nil];pump(.4);
    r=start(base,path);
    check(r,@"!readOnly&&!state.threads.some(t=>t.word)",@"a word cut short leaves nothing behind");
    [r.window performClose:nil];pump(.3);
}
// Going to a place and back. See docs/epub/navigation.md.
// Two long discussions, and shorthand for the checks on getting around.
static NSString *around=@"change({...original});window.P=runs.filter(x=>x.t.length>160&&!x.t.parentElement.closest('a,pre,table,h1,h2,h3,h4'));"
    "window.talk=(k,n)=>{const x=P[k],t={id:newID(),a:point(x.i,x.start),b:point(x.i,x.start+40),draft:'',turns:[]};for(let j=0;j<n;j++)t.turns.push({id:newID(),thread:t.id,question:'Question '+j+' of '+k+'?',answer:('A paragraph of the answer that goes on for a while. '.repeat(8)+'\\n\\n').repeat(8),status:'verified',mode:'here',route:modelKey(),generation:state.generation,provider:'Offline',date:Date.now()-(n-j)*6e4,history:[],excerpts:[excerpt([x.i,x.start,x.start+40])],sources:[],limit:30});state.threads.push(t);return t};"
    "state.coverage=chapters.map((c,i)=>[i,0,c.text.length]);window.A=talk(60,4);window.B=talk(200,2);"
    "window.open=t=>{closePanels();travel(t.a);thread=t;compose()};"
    // Halfway through an earlier answer, by the words at the top.
    "window.midway=()=>{foldTurn(A.turns[1],true);showTurnTop(A.turns[1].id);askBody.scrollTop+=300;following=false;window.was=askBody.scrollTop};"
    "window.still=()=>!ask.hidden&&askView==='compose'&&thread===A&&(Math.abs(askBody.scrollTop-was)<2||'at '+askBody.scrollTop+', not '+was);"
    "window.box=e=>e.getBoundingClientRect();window.inside=b=>b.width>0&&b.left>=0&&b.right<=innerWidth;window.press=(key,o={})=>document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true,cancelable:true,...o}));"
    "window.seen=x=>document.querySelector(x)?.getClientRects().length>0;"
    "const real=send;window.ops=[];send=(op,v)=>{ops.push(op);if(!['switch','close'].includes(op))real(op,v)};true";
static void gettingAround(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    // A block of its own, so each step can name what it looks at.
    void (^see)(NSString *,NSString *)=^(NSString *source,NSString *what){check(r,[NSString stringWithFormat:@"{%@}",source],what);};
    size(r,1280,860);
    js(r,around);
    // The book moves and the margin stays.
    see(@"open(A);midway();showInBook(B.a,B.b);const there=still();backOne();there===true&&same(active,A.a)&&still()",@"a cited passage and Back leave the answer where it was");
    see(@"forwardOne();same(active,B.a)&&CSS.highlights.get('shown').size===1&&historyStack.length>0&&(forwardOne(),same(active,B.a))&&(backOne(),same(active,A.a))&&still()",@"forward undoes Back once");
    see(@"forwardOne();visit(point(1,0));const none=!forwardStack.length;backOne();backOne();none&&same(active,A.a)",@"a new visit ends the way forward");
    see(@"showInBook(B.a,B.b);leaveAsk();backOne();ask.hidden&&same(active,A.a)",@"Back never opens what was closed");
    see(@"open(A);showInBook(B.a,B.b);thread=B;compose();backOne();thread===B&&!ask.hidden&&same(active,A.a)",@"or changes the discussion");
    // The button puts the margin away and brings it back.
    see(@"open(A);midway();$('launch').click();const shut=ask.hidden&&document.activeElement===view;$('launch').click();shut&&still()&&ask.contains(document.activeElement)||still()",@"Questions brings back the same line");
    see(@"showIndex(true);const i=askBody.querySelector('input');i.value='paragraph';i.dispatchEvent(new Event('input'));askBody.scrollTop=12;const at=askBody.scrollTop;leaveAsk();$('launch').click();at>0&&askView==='index'&&askBody.querySelector('input').value==='paragraph'&&askBody.scrollTop===at||[askView,askBody.scrollTop,askBody.scrollHeight,askBody.clientHeight].join()",@"a search too");
    see(@"closePanels();travel(point(0,0));askHere(true);closePanels();$('launch').click();askView==='index'",@"an empty question does not count");
    // A glance covers it for a moment.
    see(@"open(A);midway();question.focus();toggleType();const beside=!ask.hidden&&ask.classList.contains('docked')&&!covered();press('Escape');beside&&$('type').hidden&&document.activeElement===question&&still()",@"Aa opens over the margin");
    see(@"toggleNav('Contents');const away=ask.hidden&&!nav.hidden;nav.querySelector('.bar > button').click();away&&document.activeElement===question&&still()",@"closing Contents uncovers the discussion");
    see(@"openNav('Find');toggleNav('Find');still()",@"closing Find too");
    see(@"toggleNav('Contents');const b=nav.querySelectorAll('.row')[1];b.click();const ok=nav.hidden&&still();travel(A.a);ok",@"and so does choosing a chapter");
    see(@"const call=[...book.querySelectorAll('a[data-ref]')].find(isCall);travel(toPoint(call,0));const kept=still();call.focus();call.click();const over=!$('peek').hidden&&!ask.hidden&&$('peekBar').querySelector('h2').textContent==='Footnote';press('Escape');kept===true&&over&&$('peek').hidden&&document.activeElement===call&&still()",@"a footnote opens over the page beside the discussion");
    see(@"closePanels();selectedRange({a:A.a,b:A.b});editNote();const f=$('notes').querySelector('textarea');f.value='Half a thought';f.oninput();f.setSelectionRange(4,4);openNav('Find');const away=$('notes').hidden;press('Escape');const g=$('notes').querySelector('textarea');away&&document.activeElement===g&&g.value==='Half a thought'&&g.selectionStart===4&&state.notes.length===1",@"a note waits under Find with its caret");
    see(@"closePanels();selectedRange({a:B.a,b:B.b});editNote();openNav('Find');const none=state.notes.length===1;press('Escape');const kept=!!writing&&state.notes.length===2;leaveNote();none&&kept&&state.notes.length===1",@"even one not begun");
    // One ladder.
    see(@"open(A);midway();$('askPage').click();ask.classList.contains('full')&&seen('#back')&&$('back').textContent==='All questions'&&!seen('#aa')&&!seen('#launch')&&!seen('#askBar .up')&&!seen('#askBar .shut')&&$('askPage').textContent==='Show the page'&&inside(box($('askPage')))&&box($('askPage')).top<52",@"a full page has one way up and one way back to the book");
    see(@"question.focus();press('Escape');const beside=!ask.classList.contains('full')&&!ask.hidden&&document.activeElement===question&&seen('#aa')&&seen('#askBar .up');beside&&still()",@"Escape goes from the full page to beside the page");
    see(@"press('Escape');ask.hidden&&!ops.includes('close')",@"and then to the page");
    see(@"open(A);$('askPage').click();$('back').click();const list=askView==='index'&&ask.classList.contains('full')&&!seen('#back');press('Escape');list&&askView==='index'&&!ask.classList.contains('full')&&seen('#back')",@"the arrow goes up inside the margin");
    see(@"showTarget({name:'River walks',status:5});const named=$('back').textContent==='River walks'&&$('back').title==='Back to River walks';showTarget({name:'',status:5});named&&$('back').textContent==='Scratch'",@"the way out is called by its name");
    see(@"open(A);midway();$('askPage').click();showInBook(B.a,B.b);const beside=!ask.classList.contains('full')&&same(active,B.a);backOne();const full=ask.classList.contains('full')&&thread===A;press('Escape');beside&&full&&still()",@"Back returns to the full page");
    see(@"$('askPage').click();showInBook(B.a,B.b);leaveAsk();backOne();ask.hidden",@"unless the discussion was closed since");
    see(@"open(A);midway();$('modelChoice').click();const m=modelsOpen();press('Escape');const back=still();showMap('compose');press('Escape');m&&back===true&&still()",@"a model and the summaries give the line back");
    see(@"$('notes').classList.contains('full')||(closePanels(),editNote(state.notes[0]),$('notes').querySelector('.fill').click(),$('back').textContent==='All notes'&&box($('notes')).width===box($('leaf')).width-2&&seen('#notes .fill')&&!seen('#aa')&&($('back').click(),!writing&&$('notes').classList.contains('full')&&!seen('#back'))&&(press('Escape'),!$('notes').classList.contains('full')&&!$('notes').hidden)&&(press('Escape'),$('notes').hidden))",@"a note's full page works the same way");
    // Keys reach the page from a field.
    js(r,@"open(A);visit(B.a,B.b,{trail:'ask'});question.focus();true");
    key(r,@"[",33,NSEventModifierFlagCommand);
    see(@"same(active,A.a)&&document.activeElement===question",@"Back works while writing");
    key(r,@"]",30,NSEventModifierFlagCommand);
    see(@"same(active,B.a)&&document.activeElement===question",@"so does forward");
    js(r,@"window.from0=page;window.px=prefs.size;true");
    key(r,@"\uF72D",121,0);
    see(@"page===from0+1&&document.activeElement===question",@"Page Down turns from an empty field");
    key(r,@"d",2,NSEventModifierFlagCommand);
    see(@"state.marks.length===1&&state.marks[0].kind==='Bookmark'&&document.activeElement===question",@"a bookmark from the field");
    key(r,@"+",24,NSEventModifierFlagCommand);
    see(@"prefs.size===px+1&&document.activeElement===question",@"the text size from the field");
    key(r,@"-",27,NSEventModifierFlagCommand);
    key(r,@"a",0,0);
    see(@"question.value==='a'",@"the caret is still in it");
    js(r,@"window.from0=page;true");
    key(r,@"\uF72D",121,0);
    see(@"page===from0&&question.value==='a'",@"a field with words keeps its own keys");
    js(r,@"question.select();document.execCommand('delete');query='the';hit=-1;true");
    key(r,@"g",5,NSEventModifierFlagCommand);
    see(@"hit>=0&&CSS.highlights.get('found')?.size===1&&document.activeElement===question&&!ask.hidden",@"the next match from the field");
    js(r,@"ops=[];window.from0=page;midway();askBody.focus();askBody.scrollTop=0;true");
    key(r,@"\uF72D",121,0);
    see(@"page===from0&&askBody.scrollTop>100",@"Page Down reads on in the answer that has the keyboard");
    see(@"question.focus();press('F6');const note=ops.join()==='switch'&&document.activeElement===view;press('F6');const margin=document.activeElement===question&&ops.length===1;press('F6');note&&margin&&ops.length===2",@"F6 goes around the page, the margin and the note");
    see(@"open(A);$('askPage').click();askBody.scrollTop=0;question.focus();window.from0=page;window.marks=state.marks.length;press('PageDown');press('d',{metaKey:true});view.focus();press(' ');press('ArrowRight');const ok=page===from0&&askBody.scrollTop>200&&state.marks.length===marks;press('Escape');ok",@"on a full page the keys read the discussion");
    // Lists keep their place.
    js(r,@"closePanels();state.marks=[];state.notes=Array.from({length:40},(_,k)=>{const x=P[k*9];return{id:newID(),a:point(x.i,x.start),b:point(x.i,x.start+60),text:'text '+k,body:'body '+k}});paintNotes();travel(point(P[300].i,P[300].start));window.list=$('notes');window.entries=()=>[...list.querySelectorAll('.entry')];window.shown=e=>{const b=box(e),l=box(list);return b.bottom>l.top+40&&b.top<l.bottom};true");
    see(@"notebook();const e=document.activeElement.closest('.entry'),k=entries().indexOf(e);list.scrollTop>300&&shown(e)&&Math.abs(state.notes[k].a.i-active.i)<2",@"the Notebook opens at this chapter");
    see(@"list.scrollTop=1500;window.was=list.scrollTop;const e=entries().filter(shown)[1];window.mine=e.querySelectorAll('.row')[1];const words=mine.textContent;mine.click();const up=list.querySelector('.up');up.textContent==='All notes'&&!!writing&&(up.click(),Math.abs(list.scrollTop-was)<2&&document.activeElement.textContent===words)",@"All notes returns to the row");
    see(@"const e=document.activeElement.closest('.entry'),k=entries().indexOf(e),top=list.scrollTop;e.querySelector('[aria-label=\"Delete note\"]').click();const g=entries()[k];state.notes.length===39&&g.textContent==='Note deletedUndo'&&g.contains(document.activeElement)&&Math.abs(list.scrollTop-top)<2&&(press('ArrowDown'),document.activeElement===entries()[k+1].querySelector('.row'))&&(press('ArrowUp'),document.activeElement.textContent==='Undo')&&(document.activeElement.click(),state.notes.length===40&&/body/.test(document.activeElement.textContent)&&!list.querySelector('.gone')&&Math.abs(list.scrollTop-top)<2)",@"a deleted note leaves Undo in its row");
    see(@"window.m=state.notes[5];editNote(m);[...list.querySelectorAll('button')].find(b=>b.textContent==='Delete').click();const line=!list.hidden&&!state.notes.includes(m)&&list.querySelector('.gone').textContent==='Note deletedUndo';press('z',{metaKey:true});line&&state.notes.includes(m)&&writing===m&&(leaveNote(),true)",@"a note deleted from its card comes back to it");
    see(@"editNote(m);const f=list.querySelector('textarea');f.setSelectionRange(2,2);noteButton.click();const shut=list.hidden;noteButton.click();const same=writing===m&&list.querySelector('textarea').selectionStart===2;press('Enter',{metaKey:true});const done=list.hidden;noteButton.click();shut&&same&&done&&!writing&&!list.hidden",@"its button brings a note back until it is done");
    js(r,@"closePanels();state.marks=Array.from({length:60},(_,k)=>{const x=P[k*6];return{id:newID(),kind:'Highlight',label:'m '+k,a:point(x.i,x.start),b:point(x.i,x.start+40)}});paintMarks();true");
    see(@"openNav('Marks');const row=document.activeElement,at=nav.scrollTop;at>200&&row.matches('.row')&&(row.nextSibling.click(),state.marks.length===59&&nav.scrollTop===at&&document.activeElement.textContent==='Undo'&&/Highlight removed/.test(nav.innerText))&&(document.activeElement.click(),state.marks.length===60&&nav.scrollTop===at&&document.activeElement.matches('.row'))",@"Marks opens at this chapter and keeps its place");
    see(@"nav.querySelectorAll('.item')[3].lastChild.click();closeGlance();openNav('Marks');!nav.querySelector('.gone')&&removals.length>0&&undoRemoval()",@"Undo leaves the list with it, and Command Z still works");
    // The progress bar is a look, not a move.
    see(@"closePanels();originPoint=null;travel(A.a);settle();const from=active,t=box($('track'));$('track').dispatchEvent(new MouseEvent('click',{clientX:t.left+t.width*.9,clientY:t.top+1,bubbles:true}));const looked=same(originPoint,from)&&same(snapshot().anchor,from)&&!same(active,from)&&!$('jumpBack').hidden;turn(1);looked&&!originPoint&&same(snapshot().anchor,active)",@"the progress bar visits");
    // A narrow window gives the page back for a visit, and the panel on the way back.
    size(r,900,860);
    see(@"open(A);midway();const sheet=!ask.classList.contains('docked');showInBook(B.a,B.b);const read=ask.hidden&&same(active,B.a);backOne();sheet&&read&&same(active,A.a)&&still()",@"Back reopens the discussion a narrow window closed");
    see(@"toggleNav('Contents');nav.querySelectorAll('.row')[1].click();const read=ask.hidden&&nav.hidden;backOne();read&&still()",@"a chapter chosen over it too");
    see(@"closePanels();notebook();list.scrollTop=1500;window.was=list.scrollTop;entries().find(shown).querySelector('.row').click();const read=list.hidden;backOne();read&&!list.hidden&&Math.abs(list.scrollTop-was)<2",@"the Notebook comes back at its row");
    see(@"closePanels();openNav('Marks');nav.scrollTop=700;const at=nav.scrollTop;nav.querySelectorAll('.item')[30].firstChild.click();const read=nav.hidden;backOne();read&&!nav.hidden&&navMode==='Marks'&&nav.scrollTop===at",@"and so does Marks");
    see(@"open(A);showInBook(B.a,B.b);openNav('Find');const i=nav.querySelector('input');i.value='the';i.oninput();press('Enter');const b=box(nav);window.first=hit;nav.classList.contains('slim')&&!covered()&&document.activeElement===i&&b.top>=box(view).bottom-1&&b.height<50&&/^\\d+ of /.test(nav.querySelector('h3').textContent)&&!seen('#nav .row')&&seen('#nav .steps')",@"Find steps through matches in the footer's place");
    see(@"press('Enter');const on=hit===first+1;nav.querySelector('[aria-label=\"Previous match\"]').click();const back=hit===first;nav.querySelector('input').click();const wide=!nav.classList.contains('slim')&&seen('#nav .row');on&&back&&wide&&(nav.querySelector('.row[aria-current]').click(),nav.classList.contains('slim')&&document.activeElement===nav.querySelector('input'))&&(press('Escape'),nav.hidden)",@"its list comes back to choose from");
    see(@"open(A);midway();openNav('Find');press('Enter');press('Escape');const read=nav.hidden&&ask.hidden&&document.activeElement===view;backOne();read&&still()",@"the discussion under it waits for Back");
    // Nothing that can have the keyboard loses part of its ring to the edge it scrolls under.
    // These windows never have the keyboard, so nothing here matches :focus. The same rules
    // on a class draw the same rings.
    js(r,@"for(const s of [...document.styleSheets])for(const x of [...s.cssRules])if(x.cssText.includes(':focus-visible'))s.insertRule(x.cssText.replaceAll(':focus-visible','.ringed'),s.cssRules.length);"
        "window.cut=root=>[...root.querySelectorAll('input,button,summary,textarea')].filter(x=>x.getClientRects().length).filter(x=>{x.classList.add('ringed');const s=getComputedStyle(x),o=s.outlineStyle==='none'?0:parseFloat(s.outlineOffset)+parseFloat(s.outlineWidth);x.classList.remove('ringed');let v=x.parentElement;while(v!==document.body&&getComputedStyle(v).overflowX==='visible')v=getComputedStyle(v).position==='fixed'?document.body:v.parentElement;const b=box(x),c=box(v);return b.left-o<c.left-.5||b.right+o>c.right+.5}).map(x=>nameOf(x).slice(0,20)+' in '+(x.parentElement.id||x.parentElement.className));"
        "window.rings=(...names)=>{const bad=names.flat();return !bad.length||[...new Set(bad)].join(', ')};true");
    see(@"const b=$('launch');b.classList.add('ringed');const on=getComputedStyle(b).outlineStyle!=='none';b.classList.remove('ringed');on",@"rings can be seen here");
    see(@"const out=[];closePanels();showIndex();out.push(cut(ask));open(A);out.push(cut(ask));$('askPage').click();out.push(cut(ask));$('modelChoice').click();out.push(cut(modelMenu));modelMenu.querySelector('.foot .model')?.click();out.push(cut(modelMenu));closeModels();closePanels();notebook();out.push(cut(list));editNote(state.notes[0]);out.push(cut(list));for(const m of ['Contents','Find','Marks']){openNav(m);out.push(cut(nav))}closePanels();toggleType();out.push(cut($('type')));closePanels();rings(...out)",@"focus rings are whole");
    size(r,760,700);
    see(@"closePanels();state.notes.push({...state.notes[0],id:newID(),body:'Left here'});openNav('Contents');const flat=nav.scrollWidth<=nav.clientWidth,all=[...nav.querySelectorAll('.stretch button')],k=all.findIndex(b=>b.closest('.leavings')),on=()=>document.activeElement;all[k-1].focus();for(const key of ['ArrowDown','ArrowDown'])press(key,{},on());const down=on()===all[k+1];for(const key of ['ArrowUp','ArrowUp'])press(key,{},on());const up=on()===all[k-1],alone=nav.matches('.alone');openNav('Find');const own=!nav.matches('.alone')&&nav.scrollWidth<=nav.clientWidth;closePanels();state.notes.pop();k>0&&flat&&down&&up&&alone&&own||[k,flat,down,up,alone,own].join()",@"a narrow Contents is one list, and leaves nothing on Find");
    for (NSArray *s in @[@[@1280,@860],@[@900,@700],@[@480,@720]]) {
        size(r,[s[0] doubleValue],[s[1] doubleValue]);
        see(@"(()=>{const out=[];const all=()=>{const q=[...document.querySelectorAll('header button, .companion .bar button, .companion .bar summary')].filter(x=>x.getClientRects().length).map(x=>[x.textContent||x.title,box(x)]);for(const [n,a] of q){if(a.left<0||a.right>innerWidth)out.push(n+' out');for(const [m,b] of q)if(n!==m&&a.left<b.right-1&&b.left<a.right-1&&a.top<b.bottom-1&&b.top<a.bottom-1&&b.top<52)out.push(n+' over '+m)}};open(A);$('askPage').click();all();showIndex(true);all();closePanels();editNote(state.notes[0]);list.querySelector('.fill').click();all();$('back').click();all();closePanels();return !out.length||out.join()})()",[NSString stringWithFormat:@"the bar of a full page fits at %@",s]);
    }
    [r.window performClose:nil];pump(.3);
}
// What opens over, under or beside something else, and every way back from it.
static void wayBack(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    void (^see)(NSString *,NSString *)=^(NSString *source,NSString *what){check(r,[NSString stringWithFormat:@"{%@}",source],what);};
    size(r,1280,860);
    js(r,around);
    js(r,@"window.list=$('notes');window.track=part=>{const t=box($('track'));$('track').dispatchEvent(new MouseEvent('click',{clientX:t.left+t.width*part,clientY:t.top+1,bubbles:true}))};"
        "window.fresh=()=>{closePanels();getSelection().removeAllRanges();historyStack=[];forwardStack=[];originPoint=null;originPoint=null;sinceJump=0;state.coverage=[];travel(A.a)};"
        "window.find=q=>{openNav('Find');const i=nav.querySelector('input');i.value=q;i.oninput();press('Enter')};"
        "window.hitPage=e=>{e.dispatchEvent(new MouseEvent('mousedown',{bubbles:true,cancelable:true}));e.dispatchEvent(new MouseEvent('click',{bubbles:true,cancelable:true}))};"
        "window.noteOn=(k,body)=>{const x=P[k],m={id:newID(),a:point(x.i,x.start),b:point(x.i,x.start+30),text:'text '+k,body};state.notes.push(m);return m};"
        "window.field=()=>list.querySelector('textarea');window.label=()=>document.activeElement.getAttribute('aria-label')||document.activeElement.textContent;showLater=true;true");
    // The saved place, step by step.
    see(@"fresh();const far=reached();track(.8);toggleNav('Contents');nav.querySelectorAll('.row')[1].click();closePanels();const moved=!originPoint;backOne();moved&&same(snapshot().anchor,A.a)&&reached()<=far&&(backOne(),!originPoint&&same(active,A.a)&&reached()===far)",@"Back to a look is still a look");
    see(@"fresh();track(.5);turn(1);const mine=active;backOne();const home=same(snapshot().anchor,A.a);forwardOne();home&&same(active,mine)&&same(snapshot().anchor,mine)&&!originPoint",@"forward returns to reading where a page was turned");
    see(@"fresh();find('the');closeGlance();turn(1);const mine=active;track(.8);backOne();const kept=same(active,mine)&&!originPoint;nextHit(1);kept&&same(snapshot().anchor,mine)&&!!originPoint",@"a match after Back is only a look");
    see(@"fresh();find('the');const one=active;closeGlance();find('and');backOne();const first=same(active,one);backOne();first&&same(active,A.a)",@"each search has its own way back");
    see(@"fresh();find('the');nextHit(1);nextHit(1);const one=historyStack.length;backOne();one===1&&same(active,A.a)",@"steps through one search share one");
    see(@"fresh();open(A);showInBook(B.a,B.b);const one=active;thread=B;compose();showInBook(A.turns[0].excerpts[0]&&point(3,0),point(3,5));backOne();same(active,one)",@"so do the passages of one discussion and no other");
    see(@"fresh();for(let k=0;k<40;k++)visit(point(k%3,k));const n=historyStack.length;while(historyStack.length)backOne();n===32&&same(active,A.a)&&!originPoint",@"the way to the saved place outlasts a long wander");
    // Undo belongs to its row.
    see(@"fresh();state.notes=[];window.ms=[10,40,70].map(k=>noteOn(k,'body '+k));paintNotes();notebook();for(const _ of [1,2])list.querySelector('[aria-label=\"Delete note\"]').click();toggleType();press('Escape');const rows=list.querySelectorAll('.gone button');const two=rows.length===2;rows[0].click();two&&state.notes.includes(ms[0])&&!state.notes.includes(ms[1])&&list.querySelectorAll('.gone').length===1&&(list.querySelector('.gone button').click(),state.notes.length===3)",@"each Undo brings back its own note");
    // The keyboard stays with what was being written.
    see(@"fresh();open(A);const t={...A.turns[3],id:newID(),status:'sending',answer:'Half',question:'And now?'};A.turns.push(t);busy=t;compose();A.draft='a follow-up';drawComposer();question.focus();question.setSelectionRange(4,4);openNav('Find');busy=null;t.status='verified';t.answer='Whole.';refreshAsk(t);press('Escape');const ok=document.activeElement===question&&question.selectionStart===4&&!!$(t.id);A.turns.pop();A.draft='';ok",@"an answer that arrives under Find leaves the caret alone");
    see(@"open(A);question.focus();toggleType();openNav('Find');press('Escape');document.activeElement===question",@"Aa, then Find, then the question");
    see(@"fresh();editNote(ms[1]);field().setSelectionRange(3,3);openNav('Find');toggleNav('Contents');nav.querySelectorAll('.row')[1].click();const kept=field().selectionStart===3&&document.activeElement===view;noteButton.click();noteButton.click();kept&&document.activeElement===field()&&field().selectionStart===3",@"a chapter chosen over a note keeps its caret");
    see(@"fresh();editNote(ms[1]);noteButton.focus();noteButton.click();noteButton.click();document.activeElement===field()",@"its button gives the note the keyboard");
    see(@"const ev=new MouseEvent('mousedown',{bubbles:true,cancelable:true,button:0});$('aa').dispatchEvent(ev);const held=ev.defaultPrevented;const c=new MouseEvent('mousedown',{bubbles:true,cancelable:true,button:0});nav.hidden;document.querySelector('#lead button:not(#back)').dispatchEvent(c);held&&c.defaultPrevented",@"a press on the toolbar takes no focus");
    // One thing at a time.
    see(@"fresh();open(A);toggleType();$('launch').click();const one=$('type').hidden&&!ask.hidden;$('launch').click();one&&ask.hidden",@"the margin's button uncovers it first");
    see(@"openNav('Marks');toggleNav('Contents');nav.hidden",@"the Contents button closes Marks");
    see(@"fresh();open(A);view.focus();selectedRange({a:B.a,b:B.b});travel(B.a,{a:B.a,b:B.b});press('Escape');const one=getSelection().isCollapsed&&!ask.hidden;press('Escape');one&&ask.hidden",@"Escape clears the selection before the margin");
    see(@"fresh();const w=(at,n)=>{const t={id:newID(),a:at.a,b:at.b,word:true,draft:'',turns:[{...A.turns[0],id:newID(),question:'?'}]};state.threads.push(t);return t};window.W=w({a:A.a,b:point(A.a.i,offsetOf(A.a)+6)});showWord(W);toggleType();press('Escape');const first=$('type').hidden&&!wordCard.hidden;press('Escape');first&&wordCard.hidden",@"and what has the keyboard before a word's card");
    see(@"fresh();open(A);showWord(W);const on=!wordCard.hidden;$('askPage').click();const off=wordCard.hidden;closePanels();on&&off",@"a word's card leaves when its page is covered");
    // The menu of models belongs to its button.
    see(@"fresh();open(A);$('modelChoice').click();const on=modelsOpen();openNav('Find');const off=!modelsOpen();press('Escape');on&&off&&askView==='compose'&&thread===A",@"Find closes the menu and gives the question back");
    see(@"fresh();open(A);$('modelChoice').click();question.focus();!modelsOpen()",@"so does writing");
    see(@"fresh();open(A);const p=page;$('modelChoice').click();for(const k of ['ArrowRight','PageDown',' '])press(k);const ok=page===p&&modelsOpen();press('Escape');ok&&!modelsOpen()&&!ask.hidden",@"its keys never turn the page");
    js(r,@"fresh();window.had={...bookModel};useModel(null);window.V={id:newID(),a:B.a,b:point(B.a.i,offsetOf(B.a)+6),word:true,draft:'',turns:[]};travel(V.a);state.threads.push(V);showWord(V);wordCard.querySelector('.foot button').click();true");
    see(@"const on=modelsOpen()&&word===V;openNav('Find');const off=!modelsOpen();closePanels();closeWord();useModel(had);on&&off&&!state.threads.includes(V)",@"a word's menu leaves nothing behind");
    // F6 finds what can be seen.
    see(@"fresh();showIndex();view.focus();ops=[];press('F6');const first=askBody.contains(document.activeElement)&&!ops.length;press('F6');first&&ops.join()==='switch'",@"F6 goes into the list of questions and on");
    // Deleting from a search.
    see(@"fresh();open(A);showIndex(true);const i=askBody.querySelector('input');i.value='Question 2 of 60';i.oninput();askBody.querySelector('[data-turn]').click();const d=[...askBar.querySelectorAll('.more button')].find(b=>b.textContent==='Delete question');d.click();const line=askBody.querySelector('.gone');const ok=!!line&&line.contains(document.activeElement)&&!state.threads.includes(A)&&/No matches/.test(askBody.innerText);document.activeElement.click();ok&&state.threads.includes(A)&&document.activeElement.parentElement?.dataset.of===A.id||document.activeElement.dataset.of===A.id",@"a question deleted from a search leaves Undo there");
    see(@"fresh();window.more=Array.from({length:10},(_,k)=>talk(300+k,1));indexGroups.clear();travel(more[0].a);thread=A;showIndex(true);indexGroups.clear();thread=A;compose();[...askBar.querySelectorAll('.more button')].find(b=>b.textContent==='Delete question').click();document.activeElement.click();const row=document.activeElement;const ok=askBody.contains(row)&&row.closest('[data-thread]')?.dataset.thread===A.id&&row.getClientRects().length>0;state.threads=state.threads.filter(t=>!more.includes(t));ok",@"its chapter stays open when it returns");
    see(@"fresh();open(A);travel(B.a);openNav('Find');press('j',{metaKey:true});thread===A&&!ask.hidden&&nav.hidden&&document.activeElement===question",@"Command J finds the question under Find");
    // Notes that are gone, or never were.
    see(@"fresh();notebook();closePanels();editNote(ms[0]);closePanels();editNote(ms[1]);[...list.querySelectorAll('button')].find(b=>b.textContent==='Delete').click();press('Escape');noteButton.click();const all=!writing&&!list.hidden;undoRemoval();all",@"the Notebook follows a deleted note");
    see(@"fresh();notebook([ms[0]]);list.querySelector('[aria-label=\"Delete note\"]').click();closePanels();noteButton.click();const whole=list.querySelectorAll('.entry').length===2;undoRemoval();whole",@"and a count with no notes left");
    see(@"fresh();state.notes=state.notes.concat(Array.from({length:30},(_,k)=>({...ms[0],id:newID(),a:point(P[k*6].i,P[k*6].start),body:'more '+k})));const x=P[190];travel(point(x.i,x.start));selectedRange({a:point(x.i,x.start),b:point(x.i,x.start+20)});editNote();list.querySelector('.up').click();const e=document.activeElement.closest('.entry');const ok=!!e&&list.scrollTop>0;state.notes=[...ms];ok",@"All notes opens at this chapter after a note not begun");
    see(@"const t=talk(80,1);fresh();notebook();list.querySelector('.fill').click();list.querySelector('.entry .row').click();editNote(ms[0]);[...list.querySelectorAll('button')].find(b=>b.textContent==='Delete').click();backOne();undoRemoval();state.threads=state.threads.filter(y=>y!==t);same(active,A.a)",@"Back over a deleted note");
    // Lists scroll clear of their bar, and page keys read them.
    see(@"fresh();state.marks=Array.from({length:60},(_,k)=>{const x=P[k*4];return{id:newID(),kind:'Highlight',label:'m '+k,a:point(x.i,x.start),b:point(x.i,x.start+40)}});openNav('Marks');const rows=[...nav.querySelectorAll('.row')];nav.scrollTop=800;rows.find(x=>box(x).top>box(nav.firstChild).bottom).focus();press('ArrowUp');const a=box(document.activeElement).top,c=box(nav.firstChild).bottom;a>=c-1||a+' under '+c",@"no row hides under the bar");
    js(r,@"fresh();window.more=Array.from({length:30},(_,k)=>talk(k*9,1));indexOrder='recent';showIndex();window.from0=page;true");
    see(@"press('PageDown');const ok=page===from0&&askBody.scrollTop>200&&document.activeElement.type==='search';indexOrder='chapter';state.threads=[A,B];ok",@"Page Down reads the list of questions");
    see(@"fresh();open(A);$('askPage').click();askBody.scrollTop=0;view.focus();press('ArrowDown');askBody.scrollTop>20",@"on a full page the arrows read too");
    // The menu of a full page opens under its button.
    see(@"fresh();open(A);$('askPage').click();const d=askBar.querySelector('.more');d.open=true;const ok=box(d.lastChild).top>=box(d.firstChild).bottom;d.open=false;closePanels();ok",@"the menu clears its button");
    see(@"fresh();track(.75);const look=active;backOne();turn(1);turn(1);const mine=active;forwardOne();same(active,look)&&same(snapshot().anchor,mine)&&same(originPoint,mine)&&(backOne(),same(active,mine)&&!originPoint)",@"forward to a look keeps the pages read since");
    see(@"fresh();for(let k=1;k<=32;k++)track(.1+k/50);turn(1);track(.05);const n=historyStack.length;for(let k=0;k<32;k++)backOne();n===32&&!historyStack.length&&!originPoint&&same(active,A.a)&&same(snapshot().anchor,A.a)",@"no number of steps strands a look");
    see(@"fresh();showLater=false;state.coverage=[];travel(point(0,0));historyStack=[];track(.28);const c=[...outline].at(-1);visit(c.p,null,{stay:true});openNav('Find');const i=nav.querySelector('input');i.value='the';i.oninput();const limit=hitLimit;backOne();const ok=hitLimit<limit&&!hits.some(h=>chapters[h.i].start+h.b>hitLimit)&&[...nav.querySelectorAll('.row')].some(b=>/later in the book/.test(b.textContent))&&nav.querySelectorAll('.row').length===hits.length+1;showLater=true;ok||[hitLimit,limit,hits.length].join()",@"Back takes later matches out of the list");
    see(@"fresh();showLater=false;state.coverage=[0,1,2].map(i=>[i,0,chapters[i].text.length]);travel(point(0,0));historyStack=[];track(.28);visit([...outline].at(-1).p,null,{stay:true});openNav('Find');const i=nav.querySelector('input');i.value='reach';i.oninput();const all=hits.length;press('ArrowDown');const row=document.activeElement,name=row.textContent;backOne();const held=document.activeElement!==row&&document.activeElement.matches('.row')&&document.activeElement.textContent===name,less=hits.length;forwardOne();const more=hits.length;showLater=true;held&&less<all&&more===all||[held,less,more,all].join()",@"the row in hand stays in hand, and Forward brings the matches back");
    see(@"fresh();const c=k=>visit(outline[k].p,null,{stay:true}),look=k=>visit(outline[k].p);for(let k=0;k<14;k++){c(1);c(2)}look(1);c(1);look(2);c(outline.length-3);turn(1);const mine=active;c(outline.length-2);c(outline.length-1);backOne();backOne();same(active,mine)&&same(snapshot().anchor,mine)",@"a long wander keeps the latest place read");
    see(@"fresh();selectedRange({a:B.a,b:B.b});travel(B.a,{a:B.a,b:B.b});editNote();const m=writing;openNav('Find');noteButton.click();const ok=!!m&&writing===m&&nav.hidden&&!list.hidden&&document.activeElement===field();leaveNote();ok",@"and the Notebook's, for a note not begun");
    see(@"fresh();open(A);midway();$('askPage').click();showInBook(B.a,B.b);leaveAsk();$('launch').click();askBody.scrollTop=0;backOne();same(active,A.a)&&!ask.classList.contains('full')&&askBody.scrollTop===0",@"Back leaves a discussion opened again as it is");
    see(@"fresh();open(A);A.draft='zebra crossing';showIndex(true);const i=askBody.querySelector('input');i.value='zebra';i.oninput();askBody.querySelector('[data-turn]').click();[...askBar.querySelectorAll('.more button')].find(b=>b.textContent==='Delete question').click();const ok=!!askBody.querySelector('.gone')&&!state.threads.includes(A);askBody.querySelector('.gone button')?.click();A.draft='';ok&&state.threads.includes(A)",@"a question found by its draft leaves Undo too");
    see(@"const out=[];for(const open of [()=>editNote(ms[1]),()=>notebook(),()=>showIndex(),()=>{thread=A;compose();$('modelChoice').focus()}]){fresh();open();const was=nameOf(document.activeElement);openNav('Find');toggleType();press('Escape');if(!openMargin()?.contains(document.activeElement)||nameOf(document.activeElement)!==was)out.push(was+' became '+nameOf(document.activeElement).slice(0,20))}!out.length||out.join()",@"Aa in the place of Find still gives the keyboard back");
    see(@"fresh();editNote(ms[1]);field().select();openNav('Find');toggleType();const f=field(),whole=f.selectionStart===f.value.length&&f.value.length>0;f.focus();f.setSelectionRange(2,2);press('Escape');const own=document.activeElement===f&&f.selectionStart===2&&f.selectionEnd===2;toggleType();f.setSelectionRange(1,1);press('Escape');whole&&own&&document.activeElement===f&&f.selectionEnd===1||[whole,own,f.selectionStart,f.selectionEnd].join()",@"what is written beside Aa keeps its caret");
    see(@"fresh();editNote(ms[1],true);field().select();window.was=field().value;track(.6);const beside=!onFullPage()&&field().value===was;field().setSelectionRange(2,2);view.focus();backOne();const f=field();beside&&onFullPage()&&document.activeElement===f&&f.selectionStart===2&&f.selectionEnd===2||[beside,onFullPage(),f.selectionStart,f.selectionEnd].join()",@"Back to a full page keeps the newer caret");
    see(@"fresh();editNote(ms[1],true);list.querySelector('.danger').focus();track(.6);field().focus();backOne();const own=onFullPage()&&document.activeElement===field();closePanels();editNote(ms[1],true);list.querySelector('.danger').focus();track(.6);view.focus();backOne();own&&onFullPage()&&document.activeElement===field()",@"Back never puts the keyboard on Delete");
    see(@"fresh();A.draft='A draft kept';open(A);$('askPage').click();question.focus();track(.6);$('askPage').focus();backOne();const own=onFullPage()&&document.activeElement.id==='askPage';closePanels();open(A);$('askPage').click();view.focus();track(.6);question.focus();backOne();own&&onFullPage()&&document.activeElement===question||[own,document.activeElement.id].join()",@"what has the keyboard keeps it through Back");
    see(@"const out=[];for(const last of ['.shut','Aa']){fresh();A.draft='abcdefg hij';open(A);$('askPage').click();$('modelChoice').focus();track(.6);question.focus();question.setSelectionRange(0,11);if(last==='Aa'){$('modelChoice').focus();toggleType()}else ask.querySelector(last).focus();backOne();const el=document.activeElement;if(!onFullPage()||el===question&&el.selectionStart!==el.selectionEnd)out.push(last)}A.draft='';!out.length||out.join()",@"Back never leaves a draft selected under the next key");
    see(@"fresh();editNote(ms[1]);list.querySelector('.danger').focus();toggleType();field().focus();view.focus();press('Escape');document.activeElement===field()&&state.notes.includes(ms[1])||label()",@"closing Aa never puts the keyboard on Delete");
    // The look of the page and its margin.
    see(@"fresh();const lines=()=>[...book.querySelectorAll('p')].slice(0,40).map(p=>{const b=box(p);return b.left+','+b.top+','+b.width}).join(),was=lines(),out=[];for(const [n,go] of Object.entries({note:()=>editNote(ms[1]),notebook:()=>notebook(),question:()=>open(A),list:()=>showIndex(),contents:()=>openNav('Contents'),find:()=>openNav('Find'),marks:()=>openNav('Marks'),text:()=>toggleType()})){closePanels();travel(A.a);const at=lines();go();if(lines()!==at)out.push(n);const p=openGlance()||openMargin();if(n==='contents'){if(!p.matches('.spread')||box(p).right>innerWidth)out.push(n+' outside');continue}if(!p.matches('.docked')||box(p).left<box($('page')).right-1||box(p).right>innerWidth)out.push(n+' outside')}closePanels();!!was&&!out.length||out.join()",@"the text never moves, and every panel stays in the margin");
    // Contents and Find.
    see(@"fresh();openNav('Contents');const said=parts.map(x=>[x.item,x.count.textContent,pageOf(x.item.p)]),out=[];closePanels();for(const [item,,p] of said){travel(item.p);if(p!==page)out.push(item.title+' '+p+' '+page)}travel(A.a);openNav('Contents');const now=parts.filter(x=>x.row.matches('[aria-current]')),left=parseInt(now[0]?.count.textContent)||0,i=parts.indexOf(now[0]),end=parts.find(x=>x.from===now[0].to);if(now.length!==1)out.push('now '+now.length);if(left!==Math.max(0,(end?pageOf(end.item.p):lastPage+1)-1-page))out.push('left '+left);for(const x of parts)if(x!==now[0]&&x.count.textContent&&!(+x.count.textContent>0))out.push('count '+x.count.textContent);!out.length||out.join()",@"Contents counts pages as the book lays them out");
    js(r,@"{fresh();openNav('Contents');window.was=parts.map(x=>x.count.textContent).join();change({...prefs,size:prefs.size+3})};true");
    until(^{return [js(r,@"!sketch&&parts.map(x=>x.count.textContent).join()!==was") boolValue];},@"Contents follows a new text size");
    see(@"const shown=parts.map(x=>x.count.textContent).join();freshContents();const same=shown===parts.map(x=>x.count.textContent).join();change({...prefs,size:prefs.size-3});finishLayout();same&&parts.map(x=>x.count.textContent).join()===was",@"and counts its pages again");
    see(@"fresh();openNav('Contents');const w=x=>box(x.reach).width/(x.to-x.from),big=parts.filter(x=>!x.reach.hidden&&x.to-x.from>1000),even=big.every(x=>Math.abs(w(x)/w(big[0])-1)<.03),line=new Set(big.map(x=>Math.round(box(x.reach).left))).size===1;const t=big.at(-1);closePanels();const c=chapters[t.item.p.i],a=offsetOf(t.item.p);state.coverage=[[t.item.p.i,a,Math.min(c.text.length,a+(t.to-t.from)/2)]];openNav('Contents');const u=parts.find(x=>x.from===t.from),read=[...u.reach.querySelectorAll('.read')],part=box(read[0]).width/box(u.reach).width;const none=parts.filter(x=>x!==u&&x.reach.querySelector('.read')).length;state.coverage=[];closePanels();big.length>1&&even&&line&&read.length===1&&Math.abs(part-.5)<.05&&read[0].matches('.short')&&!none&&/5\\d% read/.test(u.row.getAttribute('aria-label'))||[big.length,even,line,read.length,part,none,u.row.getAttribute('aria-label')].join()",@"its bars have one scale and show what was read");
    see(@"fresh();travel(point(chapters.length-1,0));change({...prefs,pages:false});openNav('Contents');const bare=parts.every(x=>!x.count.textContent&&!/page/.test(x.row.getAttribute('aria-label')));closePanels();change({...prefs,pages:true});finishLayout();bare",@"Scroll counts no pages, even in the last chapter");
    see(@"fresh();const was=[...outline],own=chapters.slice(0,3).map(c=>[c.start,c.text]);outline.length=0;outline.push(...[0,1,2].map(i=>({title:'Plate '+i,level:0,p:point(i,0)})));spans=headings=null;const starts=chapters.map(c=>c.start);for(const c of chapters)c.start=0;openNav('Contents');const out=[0,1,2].filter(i=>{active=point(i,0);freshContents();const on=nav.querySelector('[aria-current] .words')?.textContent;return on!=='Plate '+i||chapterAt(i,0)!=='Plate '+i});closePanels();chapters.forEach((c,i)=>c.start=starts[i]);outline.length=0;outline.push(...was);spans=headings=null;travel(A.a);!out.length||out.join()",@"files without text keep their own entry");
    see(@"fresh();openNav('Contents');const all=state.notes.length+state.threads.filter(t=>t.turns.length&&!t.about&&!lookedUp(t)).length;let n=0;for(;;){const b=nav.querySelector('.more-left');if(!b)break;b.click();if(!nav.contains(document.activeElement)||document.activeElement===nav)n=-999}n+=nav.querySelectorAll('.leavings button').length;const own=parts.every(x=>[...x.left.children].every(b=>{const y=box(b),z=box(x.row);return y.left>=box($('page')).right&&y.top>=z.top-4}));n===all&&own||[n,all,own].join()",@"everything left in the book is in Contents, beside its chapter");
    see(@"const out=[];for(const [words,ok] of [['body 40',()=>writing===ms[1]&&!list.hidden&&same(active,ms[1].a)],[A.turns[0].question,()=>thread===A&&!ask.hidden]]){fresh();openNav('Contents');for(let b;b=nav.querySelector('.more-left');)b.click();const b=[...nav.querySelectorAll('.leavings button')].find(b=>b.textContent===words.replace(/\\s+/g,' ').slice(0,200));if(!b){out.push('no '+words);continue}b.click();if(!nav.hidden||!ok())out.push(words+' '+[nav.hidden,ask.hidden,list.hidden]);backOne()}!out.length||out.join()",@"what was left opens at its passage");
    see(@"fresh();openNav('Contents');const own=parts.find(x=>x.left.children.length>1),on=()=>document.activeElement,key=k=>press(k,{},on());own.row.focus();key('ArrowRight');const a=on()===own.left.firstChild;key('ArrowDown');const b=on()===own.left.children[1];key('ArrowLeft');const c=on()===own.row;key('ArrowDown');const d=on()===(parts[parts.indexOf(own)+1]||own).row;press('Escape');a&&b&&c&&d&&nav.hidden||[a,b,c,d,nav.hidden].join()",@"arrows go down the chapters and across to what was left");
    see(@"fresh();const had=state.notes;state.notes=[...had,...[0,1,2,3,4,5].map(k=>({...ms[1],id:newID(),body:'One of many '+k}))];openNav('Contents');const more=()=>nav.querySelector('.more-left'),out=[];more().focus();const own=parts.find(x=>x.left.contains(more()));state.notes=state.notes.slice(0,-1);paintNotes();if(document.activeElement!==own.left.querySelector('.more-left'))out.push('more');const b=[...own.left.children].find(b=>state.notes.includes(b.about));b.focus();state.notes=state.notes.filter(m=>m!==b.about);paintNotes();if(!own.left.contains(document.activeElement))out.push('gone');state.notes=had;paintNotes();closePanels();!out.length||out.join()",@"what was left keeps the keyboard when it changes");
    see(@"fresh();openNav('Contents');const row=nav.querySelector('.row[aria-current]');const own=parts.find(x=>x.row===row);closePanels();const mid=point(own.item.p.i,offsetOf(own.item.p)+Math.min(900,(own.to-own.from)>>1));travel(mid);openNav('Contents');nav.querySelector('.row[aria-current]').click();const start=same(active,own.item.p),saved=same(snapshot().anchor,mid);backOne();start&&saved&&same(active,mid)||[start,saved].join()",@"the chapter being read opens at its start and keeps the place in it");
    see(@"fresh();openNav('Contents');const right=new Set(parts.filter(x=>x.count.textContent).map(x=>Math.round(box(x.count).right)));right.size===1||[...right].join()",@"page counts line up");
    see(@"fresh();const was=[...outline];outline.length=0;outline.push(...was.slice(1));spans=null;travel(point(0,0));openNav('Contents');const row=nav.querySelectorAll('.row[aria-current]'),on=row.length,wrong=!!row[0].querySelector('.here')||/left/.test(row[0].textContent)||/left/.test(row[0].getAttribute('aria-label'));closePanels();outline.length=0;outline.push(...was);spans=null;travel(A.a);on===1&&!wrong||[on,wrong].join()",@"a place before the first entry has one too");
    see(@"fresh();const had=state.notes;openNav('Contents');const row=parts[0].row;row.focus();state.notes=[...had,{...ms[1],id:newID(),body:'Came from Scratch'}];paintNotes();const kept=document.activeElement===row&&[...nav.querySelectorAll('.leavings button')].length>0;state.notes=had;paintNotes();closePanels();kept",@"an open Contents follows the notes and keeps the keyboard");
    see(@"fresh();const was=[...outline],notes=state.notes;outline.length=0;for(let k=0;k<1200;k++)outline.push({...was[k%was.length],title:'Entry '+k});spans=null;state.notes=Array.from({length:1000},(_,k)=>({...ms[k%3],id:newID()}));const t=performance.now();openNav('Contents');box(nav);const ms1=performance.now()-t;closePanels();outline.length=0;outline.push(...was);spans=null;state.notes=notes;paintNotes();ms1<1500||ms1",@"a huge outline with a thousand notes opens without a wait");
    see(@"fresh();find('the');const rows=hits.slice(0,40).map(h=>h.row),x=rows.map(r=>box(r.querySelector('b')).left),one=rows.every(r=>box(r).height<36),fits=rows.every(r=>box(r).right<=box(nav).right);nav.scrollTop=9999;const q=box(nav.querySelector('input')),bar=box(nav.querySelector('.bar'));const seen=q.top>=bar.bottom-8&&q.bottom<box(nav).top+140;hits.length>3&&Math.max(...x)-Math.min(...x)<1&&one&&fits&&seen||[hits.length,Math.min(...x),Math.max(...x),one,fits,q.top,bar.bottom].join()",@"the word found stands in one column under its field");
    see(@"fresh();find('the');nav.scrollTop=9999;const i=nav.querySelector('input');i.value='a';i.oninput();nav.scrollTop===0",@"a new search starts at its first match");
    see(@"fresh();find('the');closePanels();const h=hits[0],p=at(point(h.i,h.a))[0].parentElement;p.style.direction='rtl';openNav('Find');const row=hits[0].row,turned=row.dir,[a,z]=row.querySelectorAll('span');a.textContent='كان في البيت عدد كبير من الناس وكانوا جميعا ينتظرون الليلة تسعة ';z.textContent=' أحد فقط';const part=(s,from,to)=>{const r=new Range();r.setStart(s.firstChild,from);r.setEnd(s.firstChild,to);return box(r)},near=part(a,a.textContent.length-5,a.textContent.length-1),next=part(z,1,4),b=box(row.querySelector('b')),ok=near.left>=b.right-3&&near.right<=box(a).right&&next.right<=b.left+3&&next.left>=box(z).left&&next.right>b.left-14,said=[near.left,b.left,b.right,next.right,box(a).right,box(z).left].join();p.style.direction='';drawHits();ok&&turned==='rtl'&&hits[0].row.dir==='ltr'||said",@"a match in a right-to-left passage keeps its neighbors");
    see(@"fresh();const own=window.visibleText,c=chapters[active.i],at=c.text.search(/\\S+ \\S+ \\S+ \\S+/),w=c.text.slice(at).match(/^(\\S+ )(\\S+ )(\\S+)/);visibleText=()=>[[active.i,at,at+w[1].length],[active.i,at+w[1].length+w[2].length,at+w[0].length]];const said=firstWords();visibleText=own;said===w[1].trim()||said",@"nor words that were out of sight beside it");
    see(@"fresh();const had=state.marks;state.marks=[{id:newID(),kind:'Bookmark',a:A.a}];change({...prefs,pages:false});openNav('Contents');openNav('Marks');const shown=[...nav.querySelectorAll('.row small')].every(x=>box(x).width>0)&&!!nav.querySelector('.row small');closePanels();state.marks=had;change({...prefs,pages:true});finishLayout();shown",@"Marks keep their labels after Contents in Scroll");
    see(@"const out=[];for(let k=0;k<6;k++){fresh();goPage(k+1);active=capture();const seen=visibleText(),last=seen.at(-1),words=seen.map(([i,a,b])=>chapters[i].text.slice(a,b)).join('').replace(/\\s+/g,'');active=point(last[0],Math.max(last[1],last[2]-9));visit([...outline].at(-1).p);const said=$('jumpBack').querySelector('em')?.textContent.replace('…','').replace(/\\s+/g,'')||'';if(!said||!words.includes(said))out.push(said)}!out.length||out.join('|')",@"Back never shows words below the page that was left");
    see(@"fresh();turn(1);const [n,first]=visibleText()[0],c=chapters[n],words=c.text.slice(first).trim().replace(/\\s+/g,' ');visit([...outline].at(-1).p);const b=$('jumpBack'),said=b.querySelector('em').textContent.replace('…',''),title=chapterAt(historyStack.at(-1).p.i,offsetOf(historyStack.at(-1).p));const fits=box(b).right<=box($('track')).left&&box($('track')).width>150;!b.hidden&&words.startsWith(said)&&said.length>20&&b.firstChild.textContent==='← Back to '+title&&b.firstChild.scrollWidth<=b.firstChild.clientWidth&&fits||[said,words.slice(0,60),b.textContent,box($('track')).width].join(' | ')",@"Back says where it goes in the words of the page");
    see(@"fresh();const n=k=>CSS.highlights.get(k)?.size||0,out=[];travel(A.a);if(n('asking')||n('resting'))out.push('idle');open(A);if(n('asking')!==1||n('resting'))out.push('asked');visit(B.a,B.b,{stay:true});if(n('asking')||n('resting')!==1||n('shown')!==1||!ask.matches('.resting'))out.push('shown '+[n('asking'),n('resting'),n('shown')]);closePanels();editNote(ms[1]);if(n('asking')+n('resting')!==1)out.push('note');closePanels();if(n('asking')||n('resting'))out.push('closed');!out.length||out.join()",@"one passage at a time is solid");
    see(@"fresh();travel(ms[1].a);const rows=[...document.querySelectorAll('#margins .beside')].map(box).sort((a,b)=>a.top-b.top),line=firstLine(ms[1]),own=[...document.querySelectorAll('#margins .beside')].find(x=>x.textContent===ms[1].body.replace(/\\s+/g,' ').trim());const apart=rows.every((b,k)=>!k||b.top>=rows[k-1].bottom),inside=rows.every(b=>b.left>=box($('page')).right&&b.right<=innerWidth&&b.bottom<=innerHeight);rows.length>0&&apart&&inside&&!!own||[rows.length,apart,inside,!!own,!!line].join()",@"notes and questions sit beside their lines without touching");
    see(@"fresh();const all=state.notes,at=ms[1];state.notes=Array.from({length:40},(_,k)=>({...at,id:newID(),body:'Crowded note '+k}));travel(at.a);renderMargins();const asked=state.threads.filter(t=>t.b&&t.turns.length&&!lookedUp(t)&&firstLine(t)).length,rows=[...document.querySelectorAll('#margins .beside')].map(box),more=document.querySelector('#margins .others');const ok=rows.length>3&&rows.length<40&&rows.every((b,k)=>!k||b.top>=rows[k-1].bottom)&&[...more.querySelectorAll('button')].reduce((n,b)=>n+parseInt(b.textContent),0)===40+asked-rows.length&&box(more).top>=rows.at(-1).bottom-1&&box(more).bottom<=box($('askLine')).top;const said=more.textContent;state.notes=all;renderMargins();ok||[rows.length,said].join()",@"a crowded page keeps a line each and counts the rest");
    see(@"fresh();const notes=state.notes,threads=state.threads,at=ms[1],out=[],go=word=>[...document.querySelectorAll('#margins .others button')].find(b=>b.textContent.endsWith(word));travel(at.a);state.notes=Array.from({length:30},(_,k)=>({...at,id:newID(),body:'Crowded note '+k}));state.threads=Array.from({length:30},(_,k)=>({...A,id:newID(),a:at.a,b:at.b,turns:[{...A.turns[0],id:newID(),question:'Crowded question '+k}]}));renderMargins();const wide=box(document.querySelector('#margins .others')).right<=innerWidth,n=parseInt(go('notes')?.textContent);go('notes')?.click();if(list.hidden||list.querySelectorAll('.item').length!==n)out.push('notes '+[n,list.querySelectorAll('.item').length]);closePanels();renderMargins();go('questions')?.click();if(ask.hidden||askView!=='index')out.push('questions '+askView);closePanels();state.notes=notes;state.threads=threads;paintNotes();syncSolid();wide&&!out.length||[wide,...out].join()",@"what has no room opens in its own list");
    see(@"fresh();const m=ms[1],was=m.body,out=[];m.body=Array.from({length:60},(_,k)=>'Line '+k).join('\\n');editNote(m);const f=()=>field(),shown=()=>[...list.querySelectorAll('button')].filter(b=>b.offsetWidth).every(b=>box(b).bottom<=innerHeight)&&box(list).bottom<=innerHeight&&f().scrollHeight>f().clientHeight&&f().clientHeight>200;if(!shown())out.push('opened '+[box(list).top,box(list).bottom,f().clientHeight,f().scrollHeight,...[...list.querySelectorAll('button')].filter(b=>b.offsetWidth&&box(b).bottom>innerHeight).map(b=>nameOf(b)+box(b).top+'/'+box(b).left)]);f().scrollTop=300;fitNote();if(f().scrollTop!==300)out.push('scrolled '+f().scrollTop);m.body=was;closePanels();!out.length||out.join()",@"a long note beside the page keeps its buttons in the window");
    see(@"fresh();travel(ms[1].a);const parts=()=>[list,...list.querySelectorAll('textarea, button, blockquote, .quote')].map(x=>{const b=box(x);return [b.left,b.top,b.width,b.height].map(Math.round).join(' ')}).join();editNote(ms[1],true);const asOpened=parts();closePanels();travel(ms[1].a);editNote(ms[1]);list.querySelector('.fill').click();const filled=parts(),p=box(list),l=box($('leaf'));p.top===l.top+1&&p.bottom===l.bottom-1&&filled===asOpened&&box(field()).height>500&&box(list.querySelector('.danger')).bottom<l.bottom||[asOpened,filled].join(' | ')",@"a note beside the page fills it as if it had opened there");
    see(@"fresh();travel(ms[1].a);const more=Array.from({length:6},()=>({...ms[1],id:newID(),body:'A neighbor'})),all=state.notes;state.notes=[...all,...more];editNote(ms[1]);const clear=()=>{const c=box(list);return [...document.querySelectorAll('#margins .beside')].map(box).every(b=>b.bottom<=c.top||b.top>=c.bottom)},a=clear()&&document.querySelectorAll('#margins .beside').length>3;turn(1);turn(-1);const b=clear();closePanels();state.notes=all;paintNotes();a&&b||[a,b].join()",@"turning back to an open note leaves its neighbors clear of it");
    see(@"fresh();travel(A.a);const seen=()=>[document.querySelectorAll('#margins .beside b').length,CSS.highlights.get('asked')?.size||0,document.querySelectorAll('#track .left').length],was=seen();setDisabled(true);const off=seen();setDisabled(false);const now=seen();was[0]>0&&was[1]>0&&!off[0]&&!off[1]&&off[2]<=was[2]&&was.join()===now.join()||[was,off,now].join(' / ')",@"Ask off hides what was asked, and on brings it back");
    see(@"fresh();const own=CSS.highlights.set,names=[];CSS.highlights.set=function(k,v){names.push(k);return own.call(this,k,v)};turn(1);turn(1);delete CSS.highlights.set;const again=names.filter(k=>['asked','annotated','marked'].includes(k));!again.length||again.join()",@"turning a page paints no passage again");
    see(@"fresh();const was=looks;receive('looks',{...looks,auto:{...looks.auto,accent:'#254fad',select:'#254fad',on_select:'#ffffff',select_accent:'#f0f4ff'}});const d=document.createElement('i');d.style.color='var(--tail-accent)';tail.append(d);const ink=getComputedStyle(d).color;d.remove();receive('looks',was);ink==='rgb(240, 244, 255)'||ink",@"the selection's tools use colors made for its background");
    see(@"fresh();travel(A.a);const row=[...document.querySelectorAll('#margins .beside')].find(x=>x.querySelector('b')?.textContent===A.turns[0].question),said=row?.lastChild.textContent;const ok=A.turns.length>1?said===(A.turns.length-1)+' follow-up'+(A.turns.length>2?'s':'')+' · '+A.turns.at(-1).question:said===gist(A.turns[0]);ok||[A.turns.length,said].join()",@"a question in the margin is followed by its own answer, or by what was asked since");
    see(@"fresh();travel(A.a);const q=firstLine(A);view.dispatchEvent(new MouseEvent('click',{clientX:q.left+4,clientY:q.top+q.height/2,bubbles:true,detail:1}));const ok=!ask.hidden&&thread===A;closePanels();ok",@"a click on a passage asked about opens its question");
    see(@"const out=[];for(const open of [()=>{thread=A;compose()},()=>{thread=A;compose();$('askPage').click()}]){fresh();open();const words=document.querySelector('#askBody section:last-of-type > .asked'),pad=parseFloat(getComputedStyle(words).paddingLeft),text=box(words).left+pad,answer=box(document.querySelector('#askBody section:last-of-type > .answer')),inner=answer.left+parseFloat(getComputedStyle(document.querySelector('#askBody section:last-of-type > .answer')).paddingLeft),field=box(question).left;if(Math.abs(text-inner)>1||Math.abs(field-inner)>1.5)out.push([text,inner,field])}closePanels();!out.length||out.join(' / ')",@"question, answer and field start on one line");
    see(@"fresh();const x=P[9],s={a:point(x.i,x.start+50),b:point(x.i,x.start+90)};travel(s.a);selectedRange(s);askHere();const d=askBar.querySelector('.more'),menu=d.lastChild,dots=d.querySelector('summary');ask.style.top=innerHeight-ask.offsetHeight-12+'px';d.open=true;d.ontoggle();const b=box(menu),ok=menu.className==='above'&&b.bottom<=box(dots).top+1&&b.top>=0&&getComputedStyle(ask).overflowY==='visible';d.open=false;closePanels();ok||[menu.className,b.top,b.bottom,box(dots).top,ask.className].join()",@"near the foot of the window a menu opens upward, whole");
    see(@"fresh();travel(A.a);const has=()=>painted.asked.ranges.has(A),beside=()=>[...document.querySelectorAll('#margins .beside')].some(x=>x.about===A),was=has()&&beside();showIndex();dropQuestion(A);drawIndex();const gone=!has()&&!beside();const q=firstLine(A);view.dispatchEvent(new MouseEvent('click',{clientX:q.left+4,clientY:q.top+q.height/2,bubbles:true,detail:1}));const shut=askView==='index'||ask.hidden;removals.pop()();const marked=has();closePanels();const back=marked&&beside();was&&gone&&shut&&back||[was,gone,shut,back].join()",@"a deleted question leaves its passage at once, and Undo marks it again");
    see(@"fresh();travel(A.a);const t={...A,id:newID(),turns:[]},u={...A.turns[0],id:newID(),thread:t.id,status:'sending',answer:'',generation:state.generation};t.turns.push(u);state.threads.push(t);showAsked();const row=()=>[...document.querySelectorAll('#margins .beside')].find(x=>x.about===t);const first=row()?.lastChild.textContent;row()?.focus();busy=u;finishQuestion({id:u.id,error:'setup'});const then=row()?.lastChild.textContent,held=document.activeElement===row();$('askLine').focus();u.status='sending';busy=u;finishQuestion({id:u.id,error:'setup'});const line=document.activeElement===$('askLine');state.threads=state.threads.filter(x=>x!==t);showAsked();first==='Answering…'&&!!then&&then!==first&&held&&line||[first,then,held,line].join()",@"a question beside the page stops saying Answering once it is over, and keeps the keyboard");
    see(@"fresh();const all=state.notes,at=ms[1],d=Object.getOwnPropertyDescriptor(HTMLElement.prototype,'offsetHeight'),reads=n=>{state.notes=Array.from({length:n},(_,k)=>({...at,id:newID(),body:'Crowded note '+k}));let c=0;Object.defineProperty(HTMLElement.prototype,'offsetHeight',{configurable:true,get(){c++;return d.get.call(this)}});renderMargins();Object.defineProperty(HTMLElement.prototype,'offsetHeight',d);return c};travel(at.a);const few=reads(50),many=reads(200);state.notes=all;paintNotes();many<few*5||[few,many].join()",@"a crowded page measures each row a fixed number of times");
    see(@"fresh();change({...prefs,pages:false});const out=[];for(let k=0;k<6;k++){const p=P[2+k*3];if(!p)continue;travel(point(p.i,p.start+40));const first=capture();travel(first);view.scrollTop+=1;const next=capture();if(!same(first,next))out.push([offsetOf(first),offsetOf(next)].join('>'));if(box(view).top<box($('section')).bottom)out.push('covered');const b=box(book),v=box(view);if(Math.abs(b.left+b.right-v.left-v.right)>1)out.push('off center')}change({...prefs,pages:true});!out.length||out.join()",@"scrolling a pixel keeps the place, and the chapter's name covers no line");
    see(@"fresh();const foot=getComputedStyle($('heading'),'::before');const tab=box($('heading')),leaf=box($('leaf'));const joined=foot.width==='10px'&&foot.boxSizing==='border-box'&&tab.bottom===leaf.top+1&&tab.left>=leaf.left+10;const out=[];for(const go of [()=>{open(A);$('askPage').click()},()=>editNote(ms[1],true),()=>notebook(null,null,null,true)]){closePanels();go();const p=box(openMargin()),l=box($('leaf'));if(p.left!==l.left+1||p.right!==l.right-1||p.top!==l.top+1||p.bottom!==l.bottom-1)out.push([p.left,p.right,p.top,p.bottom,l.left,l.right,l.top,l.bottom])}closePanels();joined&&!out.length||[joined,...out].join(' ')",@"the tab joins its page, and a full page lies inside the same line");
    see(@"fresh();const was=looks,paper=()=>getComputedStyle(document.documentElement).getPropertyValue('--paper').trim(),first=paper();receive('looks',{...looks,auto:{...looks.auto,page:'#fafaf0',line:true}});const now=paper(),ink=document.documentElement.classList.contains('line');receive('looks',was);now==='#fafaf0'&&ink&&paper()===first&&!document.documentElement.classList.contains('line')||[first,now,ink,paper()].join()",@"a theme changed in Scratch reaches an open book");
    see(@"fresh();notebook();list.style.top='300px';closePanels();editNote(ms[1]);closePanels();notebook();list.style.top===''",@"the Notebook opens at the top of the margin");
    see(@"fresh();const out=[],f=()=>field();editNote(ms[1]);f().select();leaveNote();noteButton.click();if(document.activeElement!==f()||f().selectionStart!==f().selectionEnd)out.push('reopened');closePanels();editNote(ms[1],true);track(.6);f().select();list.querySelector('.shut').focus();backOne();if(document.activeElement===f()&&f().selectionStart!==f().selectionEnd)out.push('back');!out.length||out.join()",@"a note never comes back selected");
    see(@"const out=[];for(const open of [()=>notebook(),()=>showIndex()])for(const way of [()=>openNav('Find'),()=>toggleType()]){fresh();open();const p=openMargin(),b=p.querySelector('.item > button:last-child');b.focus();way();press('Escape');const el=document.activeElement;if(!el.matches('.row')||!p.contains(el))out.push(p.id+' '+nameOf(el).slice(0,20))}!out.length||out.join()",@"and no list comes back on Delete");
    see(@"const out=[];for(const way of [()=>openNav('Find'),()=>toggleType()]){fresh();A.draft='kept';open(A);const d=askBar.querySelector('.more');d.open=true;const b=[...d.querySelectorAll('button')].find(x=>/^Delete/.test(nameOf(x)));b.focus();const had=document.activeElement===b;way();press('Escape');if(!had||document.activeElement!==question)out.push('menu '+nameOf(document.activeElement).slice(0,20));showIndex();const r=button('Delete summaries',()=>{});askBody.append(r);r.focus();way();press('Escape');if(/^Delete/.test(nameOf(document.activeElement)))out.push('summaries');closePanels();bookmark.setAttribute('aria-label','Remove bookmark');bookmark.focus();way();press('Escape');if(document.activeElement===bookmark)out.push('bookmark');bookmark.setAttribute('aria-label','Bookmark this page')}A.draft='';!out.length||out.join()",@"nor does any other button that deletes");
    see(@"fresh();showLater=false;state.coverage=[0,1,2].map(i=>[i,0,chapters[i].text.length]);travel(point(0,0));openNav('Find');const i=nav.querySelector('input');i.value='reach';i.oninput();press('ArrowDown');const h=hits[0],far=hitLimit;h.row.firstChild.textContent+=' cut';const held=document.activeElement===h.row;state.coverage=[];hitLimit=far+1e6;trimHits(true);const on=hits.find(x=>x.i===h.i&&x.a===h.a)?.row;showLater=true;held&&!!on&&on!==h.row&&document.activeElement===on||[held,!!on,document.activeElement.tagName].join()",@"a match whose words were cut elsewhere stays in hand");
    see(@"fresh();open(A);view.focus();travel(B.a,{a:B.a,b:B.b});placeTail();document.querySelector('#selection button').focus();press('Escape');getSelection().isCollapsed&&!ask.hidden||[getSelection().isCollapsed,ask.hidden,document.activeElement.id,tail.hidden,tail.innerHTML.slice(0,80)].join()",@"Escape clears a selection from its own menu first");
    see(@"fresh();open(A);zoom(book.querySelector('img')||Object.assign(new Image(),{alt:'x'}));ops=[];press('F6');const ok=ops.join()==='switch'&&$('zoom').open;unzoom(false);ok",@"F6 leaves a figure for the note");
    see(@"fresh();open(A);$('askPage').click();$('askPage').focus();askBody.scrollTop=0;const at=page;press('PageDown');const a=askBody.scrollTop;press('ArrowDown');const b=askBody.scrollTop;$('back').focus();press('ArrowDown');const c=askBody.scrollTop;press('ArrowRight');a>200&&b>a&&c>b&&page===at||[a,b,c,page-at].join()",@"on a full page its buttons read on too");
    see(@"fresh();open(A);const d=askBar.querySelector('.more');d.open=true;const ok=box(d.lastChild).top>=Math.max(...[...askBar.querySelectorAll(':scope > button, summary')].map(x=>box(x).bottom));d.open=false;ok",@"beside the page the menu clears its bar");
    size(r,760,860);
    see(@"fresh();const call=[...book.querySelectorAll('a[data-ref]')].find(isCall);travel(toPoint(call,0));thread=A;compose();midway();hitPage(call);const over=!$('peek').hidden&&!ask.hidden;hitPage(view);over&&$('peek').hidden?still():[over,$('peek').hidden,ask.hidden].join()",@"a click on the page closes the footnote and not the discussion");
    see(@"toggleNav('Contents');const away=ask.hidden;hitPage(view);away&&nav.hidden&&still()&&(hitPage(view),ask.hidden)",@"and uncovers what was under Contents");
    see(@"fresh();const call=[...book.querySelectorAll('a[data-ref]')].find(isCall);travel(toPoint(call,0));const x=runs.find(q=>q.t.length>60&&onPage(point(q.i,q.start)));selectedRange({a:point(x.i,x.start),b:point(x.i,x.start+20)});editNote();const m=writing;hitPage(call);press('Escape');const ok=!!m&&writing===m&&!list.hidden;leaveNote();ok",@"a note not begun waits under a footnote");
    see(@"fresh();editNote(ms[1]);track(.7);const shut=list.hidden;noteButton.click();const on=writing===ms[1];press('Enter',{metaKey:true});backOne();shut&&on&&list.hidden",@"Back leaves a finished note closed");
    see(@"fresh();editNote(ms[1]);track(.7);noteButton.click();leaveNote();backOne();list.hidden",@"and one closed by hand");
    see(@"fresh();editNote(ms[1]);field().setSelectionRange(2,2);openNav('Find');toggleNav('Contents');nav.querySelectorAll('.row')[1].click();const shut=list.hidden;backOne();shut&&document.activeElement===field()&&field().selectionStart===2",@"the caret survives a chapter and Back");
    see(@"fresh();track(.6);open(A);travel(active);track(.6);open(A);question.focus();const at=historyStack.at(-1).p;backOne();same(active,at)&&!ask.hidden&&document.activeElement===question",@"Back while writing moves only the book");
    see(@"fresh();openNav('Marks');const row=nav.querySelectorAll('.item')[12].firstChild,name=row.textContent;row.click();const shut=nav.hidden;backOne();shut&&!nav.hidden&&document.activeElement.textContent===name",@"Marks comes back with its row in hand");
    see(@"fresh();openNav('Find');const i=nav.querySelector('input');i.value='the';i.oninput();press('Enter');nav.classList.contains('slim')",@"Find is slim");
    size(r,1280,860);
    see(@"!nav.classList.contains('slim')&&nav.classList.contains('docked')&&seen('#nav .row')",@"and a list again when there is room");
    size(r,900,860);
    see(@"fresh();editNote(ms[1]);openNav('Marks');nav.querySelectorAll('.item')[12].firstChild.click();noteButton.click();press('Enter',{metaKey:true});backOne();const on=navMode==='Marks'&&!nav.hidden;press('Escape');on&&nav.hidden&&list.hidden",@"Marks brings no finished note back");
    see(@"fresh();openNav('Marks');nav.querySelectorAll('.item')[12].firstChild.click();notebook();backOne();const kept=nav.hidden&&!list.hidden;fresh();openNav('Marks');nav.querySelectorAll('.item')[12].firstChild.click();openNav('Marks');closeGlance();backOne();kept&&nav.hidden",@"Marks stays away once something else is open, or it was closed");
    // Whatever was opened since, the newest caret is the one that comes back.
    for(NSString *kind in @[@"note",@"draft"]) for(NSString *way in @[@"mark",@"track"]){
        js(r,[NSString stringWithFormat:@"fresh();window.T=()=>%@;%@;T().focus();T().select();window.was=T().value;%@;%@.click();window.back0=T();T().focus();T().setSelectionRange(T().value.length,T().value.length);openNav('Find');backOne();%@true",
            [kind isEqual:@"note"]?@"field()":@"question",[kind isEqual:@"note"]?@"editNote(ms[1])":@"A.draft='A draft kept';open(A)",
            [way isEqual:@"mark"]?@"openNav('Marks');nav.querySelectorAll('.item')[12].firstChild.click();openNav('Find');press('Escape')":@"track(.6)",
            [kind isEqual:@"note"]?@"noteButton":@"$('launch')",[way isEqual:@"mark"]?@"press('Escape');":@""]);
        see(@"const f=T(),n=was.length;n>3&&f.value===was&&!openMargin()?.hidden&&document.activeElement===f&&f.selectionStart===n&&f.selectionEnd===n||[openMargin()?.id,document.activeElement.id,f?.selectionStart,f?.selectionEnd,n].join()",[NSString stringWithFormat:@"a %@ keeps its newest caret through Back from a %@",kind,way]);
    }
    js(r,@"A.draft='';true");
    see(@"fresh();openNav('Marks');nav.querySelectorAll('.item')[12].firstChild.click();turn(1);openNav('Marks');nav.querySelectorAll('.item')[30].firstChild.click();backOne();const second=!nav.hidden;press('Escape');const shut=nav.hidden;backOne();second&&shut&&!nav.hidden&&navMode==='Marks'",@"closing one list on the way back leaves the one before");
    see(@"fresh();const row=k=>nav.querySelectorAll('.item')[k].firstChild;openNav('Marks');const name=row(12).textContent;row(12).click();openNav('Find');press('Escape');backOne();!nav.hidden&&navMode==='Marks'&&document.activeElement.textContent===name",@"closing Find leaves the way back to Marks");
    see(@"fresh();track(.6);editNote(ms[1]);openNav('Find');backOne();const moved=same(active,A.a)&&nav.classList.contains('slim');press('Escape');moved&&nav.hidden&&!list.hidden&&writing===ms[1]",@"Back under Find keeps the note it is over");
    see(@"fresh();track(.6);editNote(ms[1]);openNav('Find');const i=nav.querySelector('input');i.value='the';i.oninput();backOne();press('Enter');const at=active;press('Escape');const clear=nav.hidden&&list.hidden&&same(active,at);backOne();clear&&!list.hidden&&writing===ms[1]",@"a match found after that is not covered, and Back has the note");
    see(@"fresh();track(.6);backOne();toggleNav('Contents');forwardOne();backOne();navMode==='Contents'",@"Forward through Contents comes back to Contents");
    see(@"fresh();const go=k=>{openNav('Marks');const row=nav.querySelectorAll('.item')[k].firstChild;row.click();return row.textContent};const a=go(12);track(.9);go(30);backOne();press('Escape');backOne();backOne();!nav.hidden&&document.activeElement.textContent===a||document.activeElement.textContent",@"each visit to a mark has its own row");
    size(r,1280,860);
    js(r,@"fresh();open(A);showWord(W);window.both=!ask.hidden&&!wordCard.hidden;true");
    size(r,900,860);
    see(@"const on=both&&!ask.hidden&&!wordCard.hidden;hitPage(view);const one=!ask.hidden&&wordCard.hidden;hitPage(view);on&&one&&ask.hidden||[both,on,one].join()",@"a click closes the word's card before the discussion");
    // A low window, and the largest text.
    size(r,480,360);
    see(@"fresh();const out=[];for(const full of [false,true]){closePanels();askHere(true);if(full&&!ask.matches('.full'))$('askPage').click();const d=askBar.querySelector('.more'),menu=d.lastChild;for(let k=0;k<12;k++)menu.append(button('Item '+k,()=>{}));d.open=true;d.ontoggle();const b=box(menu);if(b.top<0||b.bottom>innerHeight||menu.scrollHeight<=menu.clientHeight)out.push([full,b.top,b.bottom].join(' '));d.open=false}closePanels();!out.length||out.join()",@"a menu with more than fits stays in the window and scrolls");
    see(@"fresh();const was=prefs,notes=state.notes,threads=state.threads,out=[];change({...prefs,size:14,lead:1.25});travel(ms[1].a);const c=chapters[active.i],[from,to]=shownSpan(),at=k=>({a:point(active.i,Math.floor(from-c.start+(to-from)*k/12)),b:point(active.i,Math.floor(from-c.start+(to-from)*k/12)+20)});for(const n of [4,12]){const spots=Array.from({length:n},(_,k)=>at(n===4?8+k:k));state.notes=spots.map(x=>({...ms[1],...x,id:newID()}));state.threads=spots.map(x=>({...A,...x,id:newID()}));renderMargins();const pins=[...document.querySelectorAll('#margins .pin')].map(box),m=box($('margins'));if(!pins.length||pins.some((b,k)=>b.top<m.top||b.bottom>m.bottom||k&&b.top<pins[k-1].bottom))out.push(n+': '+pins.map(b=>b.top)+' in '+m.top+'-'+m.bottom)}state.notes=notes;state.threads=threads;change(was);showAsked();paintNotes();!out.length||out.join()",@"every pin has room in a low window");
    size(r,480,860);
    js(r,@"fresh();askHere(true);window.dots=askBar.querySelector('.more');dots.open=true;dots.ontoggle();true");
    size(r,1280,860);pump(.2);
    see(@"const b=box(dots.lastChild),ok=dots.isConnected&&dots.open&&b.height>0&&b.top>=0&&b.bottom<=innerHeight;closePanels();ok||[dots.isConnected,dots.open,b.top,b.bottom].join()",@"a menu left open stays in the window when it is resized");
    size(r,1280,600);
    see(@"fresh();const was=prefs,m=ms[1],body=m.body,out=[];m.body=Array.from({length:40},(_,k)=>'Line '+k).join('\\n');for(const [s,lead] of [[42,2],[14,1.25],[42,1.25]]){closePanels();change({...prefs,size:s,lead});travel(m.a);editNote(m);const low=Math.max(...[...list.querySelectorAll('button')].filter(b=>b.offsetWidth).map(b=>box(b).bottom));if(low>box(list).bottom||box(list).bottom>innerHeight)out.push([s,lead,low,box(list).bottom]);if(box(field()).top-box(list).top>6)out.push('gap '+(box(field()).top-box(list).top))}m.body=body;closePanels();change(was);!out.length||out.join(' / ')",@"a long note keeps its buttons at every text size");
    see(@"fresh();const notes=state.notes,m={...ms[1],body:Array.from({length:40},(_,k)=>'Line '+k).join('\\n')},out=[];for(const lines of [40,14,1]){m.body=Array.from({length:lines},(_,k)=>'Line '+k).join('\\n');state.notes=[m,...Array.from({length:30},(_,k)=>({...m,id:newID(),body:'Near '+k}))];closePanels();travel(m.a);editNote(m);fitNote();renderMargins();const c=box(list);for(const x of document.querySelectorAll('#margins > :not(#askLine)')){const b=box(x);if(b.top<c.bottom&&b.bottom>c.top||b.bottom>innerHeight)out.push(lines+' '+x.className+' '+b.top+'-'+b.bottom+' under '+c.top+'-'+c.bottom)}}closePanels();state.notes=notes;paintNotes();!out.length||out.slice(0,3).join()",@"nothing beside the page lies under an open note");
    js(r,@"fresh();state.threads=[A,B];state.notes=[];state.marks=[];delete state.map;persist();true");
    [r.window performClose:nil];pump(.3);
    r=start(base,path);
    check(r,@"(()=>{const due=askedPassages().length,on=painted.asked?.ranges.size||0;return !readOnly&&due>0&&due===on&&!!CSS.highlights.get('asked')||[readOnly,due,on].join()})()",@"passages asked about are marked when the book opens");
    [r.window performClose:nil];pump(.3);
}
// Everything asked, by chapter or by date, and long discussions that fold.
static void indexFlow(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    size(r,1280,860);
    js(r,passages);
    js(r,@"change({...original});travel(point(1,0));state.coverage=chapters.map((c,i)=>[i,0,c.text.length]);window.made=(i,w,asked,more={})=>{const c=chapters[i],k=w?c.text.indexOf(w):0,t={id:newID(),a:point(i,k),...(w&&{b:point(i,k+w.length)}),draft:'',turns:[],...more};for(const [q,a,days=0] of asked)t.turns.push({id:newID(),thread:t.id,question:q,answer:a,status:'verified',mode:'here',route:modelKey(),generation:state.generation,provider:'Offline',date:Date.now()-days*864e5,history:[],excerpts:[excerpt([i,0,200])],sources:[],limit:30});state.threads.push(t);return t};window.titles=()=>[...askBody.querySelectorAll('.group summary b')].map(x=>x.textContent);window.counts=()=>[...askBody.querySelectorAll('.group summary small')].map(x=>x.textContent);window.hunt=q=>{const i=askBody.querySelector('input');i.value=q;i.dispatchEvent(new Event('input'));return askBody.querySelectorAll('[data-turn]')};true");
    // The button is labelled. With nothing to list, it goes straight to a question.
    check(r,@"$('launch').textContent==='Questions'&&($('launch').click(),askView==='compose'&&document.activeElement===question&&!$('allQuestions'))&&($('launch').click(),ask.hidden)",@"Questions starts with a question");
    js(r,@"state.threads=[];thread=null;made(0,'river',[['Is the landscape a witness?','Both readings hold.',4]]);made(0,'record',[['?','A mark left behind.',3]],{word:true});made(0,'pasture',[['?','Grassland.',3]],{word:true});made(0,'pasture',[['?','Grassland for animals.',2]],{word:true});window.big=made(1,'willows',[['Why straighten it?','## First\\n\\nFewer floods, and *more* land.',9],...Array.from({length:9},(_,k)=>['Follow-up '+(k+1)+'?',k===4?'Une crème brûlée à Œuilly.\\n\\n'+'The slow river turned. '.repeat(200)+'\\n\\nThen came **malaria** and the fever.':'Short answer '+(k+1)+'. And more.',8]),['Did anyone stop it?','Yes.',3],['Did it matter?','It did.',2],['Are the bends back?','## Denmark\\n\\nSome are. '+'The ditch was filled in. '.repeat(80)+'\\n\\n## Florida\\n\\nOthers too.',1]]);made(2,'',[['Was the flood real?','Not by that name.']],{saved:true});made(2,'',[],{draft:'Half a thought'});made(1,'',[['Who wrote this?','Lena Moss.']],{about:true});$('launch').click();true");
    check(r,@"titles().join('|')==='About the book itself|Part 3|Part 2|Part 1'&&counts().join('|')==='1 discussion|2 discussions|1 discussion|1 discussion · 2 words'",@"chapters count discussions and words apart, the book itself first");
    check(r,@"document.activeElement===askBody.querySelector('input')&&!CSS.highlights.has('asking')&&[...askBody.querySelectorAll('.terms button')].map(b=>b.textContent).sort().join()==='pasture,record'&&/12 follow-ups · Are the bends back/.test(askBody.innerText)&&/Draft/.test(askBody.innerText)",@"words are listed once, and a discussion says where it stopped");
    key(r,@"\uF701",125,0);
    check(r,@"document.activeElement===askBody.querySelector('.group summary')||document.activeElement.closest('.tools,.group')",@"the arrows leave the field for the list");
    js(r,@"[...askBody.querySelectorAll('.choices button')][1].click();true");
    check(r,@"titles().slice(0,3).join('|')==='Drafts|Today|Yesterday'&&titles().length===6&&/About the book itself/.test(askBody.innerText)&&/Part 2/.test(askBody.innerText)",@"the latest come first in Recent");
    js(r,@"[...askBody.querySelectorAll('.choices button')][0].click();[...askBody.querySelectorAll('button')].find(b=>b.textContent==='Saved').click();true");
    check(r,@"titles().join()==='Part 3'&&counts().join()==='1 discussion'&&([...askBody.querySelectorAll('button')].find(b=>b.textContent==='Saved').click(),titles().length===4)",@"Saved narrows the list");
    // Only a long list folds, and it opens where the reader is.
    js(r,@"window.extra=Array.from({length:9},(_,k)=>made(0,'',[['Extra '+k+'?','Yes.',5]]));showIndex();true");
    check(r,@"[...askBody.querySelectorAll('.group')].map(g=>g.open).join()==='false,false,true,false'&&/Extra 8|landscape/.test(askBody.querySelectorAll('.group')[3].querySelector('summary .gist').textContent)",@"a long index opens at this chapter");
    js(r,@"askBody.querySelectorAll('.group summary')[3].click();true");pump(.05);
    check(r,@"(()=>{const open=askBody.querySelectorAll('.group')[3].open;drawIndex();const kept=askBody.querySelectorAll('.group')[3].open;closePanels();showIndex();return open&&kept&&askBody.querySelectorAll('.group')[3].open})()",@"a chapter stays as it was left");
    check(r,@"(()=>{const first=()=>askBody.querySelectorAll('.group')[3].open;thread=extra[0];indexGroups.clear();showIndex(true);const found=first()&&document.activeElement.parentElement.dataset.thread===thread.id;drawIndex();thread=null;return found&&first()})()",@"going back opens its chapter for good");
    js(r,@"state.threads=state.threads.filter(t=>!extra.includes(t));showIndex();true");
    // A search reads the answers, whatever the accents, and opens the exchange it found.
    check(r,@"hunt('CREME brulee œuilly').length===1&&hunt('oeuilly').length===1&&askBody.querySelector('.gist b').textContent==='Œuilly'&&hunt('zyzzyva').length===0&&/No matches/.test(askBody.innerText)&&hunt('mark left').length===1&&/record/.test(askBody.querySelector('[data-turn]').textContent)&&hunt('half a th').length===1",@"a search finds answers, words and drafts");
    check(r,@"(()=>{const found=hunt('fever');return found.length===1&&/Follow-up 5/.test(found[0].textContent)&&/12 follow-ups/.test(found[0].textContent)&&!/\\*/.test(found[0].textContent)&&(hunt('malaria fever'),found[0]&&askBody.querySelectorAll('[data-turn]').length===1)})()",@"one exchange of a long discussion is found");
    js(r,@"askBody.querySelector('[data-turn]').click();true");
    check(r,@"(()=>{const s=$(big.turns[5].id),h=[...CSS.highlights.get('sought')][0],b=h.getBoundingClientRect(),v=askBody.getBoundingClientRect();return thread===big&&!!s.querySelector('.answer')&&h.toString()==='malaria'&&b.top>=v.top&&b.bottom<=v.bottom&&!following})()",@"the words found are on screen in their exchange");
    check(r,@"(()=>{closePanels();thread=big;compose();$('allQuestions').click();const forgot=askBody.querySelector('input').value==='';unfolded.clear();unhidden.clear();const i=hunt('the malaria');const longest=askBody.querySelector('.gist b').textContent;hunt('malaria fever')[0].click();return forgot&&longest==='malaria'})()",@"a search is forgotten with its card, and its longest word is marked");
    check(r,@"plainAnswer('| A | B |\\n|---|:-:|\\n| 1 | 2 |\\n\\n---\\n\\n**End** it.')==='A, B 1, 2 End it.'",@"tables and rules read as text");
    check(r,@"(()=>{const size=state.threads.length;showIndex();hunt('fever')[0].click();askHere(true);const t=thread;$('allQuestions')?.click();const forgot=askView==='index'&&askBody.querySelector('input').value==='';state.threads=state.threads.filter(x=>x!==t);thread=null;showIndex();return forgot&&state.threads.length===size&&hunt('fever´').length===1&&askBody.querySelector('.gist b').textContent==='fever'})()",@"a question begun in the book leaves the search behind");
    js(r,@"closePanels();showIndex();hunt('malaria fever')[0].click();true");
    check(r,@"[...askBody.querySelectorAll('.run')].map(b=>b.textContent).join()==='4 follow-ups,4 follow-ups'&&($('allQuestions').click(),askBody.querySelector('input').value==='malaria fever'&&document.activeElement===askBody.querySelector('[data-turn]'))",@"going back finds the same search");
    check(r,@"(()=>{hunt('');[...askBody.querySelectorAll('.terms button')].find(b=>b.textContent==='record').click();const at=/Define “record”/.test(askBody.innerText);$('allQuestions').click();return at&&document.activeElement.textContent==='record'})()",@"a word opens its answer, and back");
    // A long discussion keeps the latest whole.
    js(r,@"unfolded.clear();unhidden.clear();openQuestion(big);true");
    check(r,@"askBody.querySelectorAll('.answer').length===1&&askBody.querySelectorAll('.folded').length===3&&askBody.querySelector('.run').textContent==='9 follow-ups'&&/Fewer floods, and more land/.test(askBody.querySelector('.folded .gist').textContent)&&document.activeElement===question",@"earlier exchanges keep a line");
    check(r,@"(()=>{const v=askBody.getBoundingClientRect().top,f=$(big.turns[11].id).getBoundingClientRect();return Math.abs(f.top-v)<12&&$(big.turns[12].id).getBoundingClientRect().top>f.top})()",@"one of them shows above the latest");
    js(r,@"askBody.querySelector('.run').click();true");
    check(r,@"askBody.querySelectorAll('.folded').length===12&&!askBody.querySelector('.run')&&document.activeElement.closest('section').id===big.turns[1].id",@"a run opens in place");
    js(r,@"document.activeElement.click();true");
    check(r,@"document.activeElement.className==='fold'&&!!$(big.turns[1].id).querySelector('.answer')&&(document.activeElement.click(),document.activeElement.getAttribute('aria-expanded')==='false'&&!$(big.turns[1].id).querySelector('.answer'))",@"an exchange unfolds and folds under the focus");
    js(r,@"big.draft='And now?';compose();sendQuestion();true");pump(.1);
    check(r,@"!!busy&&!$(big.turns[11].id).querySelector('.answer')&&!!$(big.turns[12].id).querySelector('.answer')&&askBody.querySelector('.run').textContent==='10 follow-ups'",@"asking again folds the rest, not the answer it may be about");
    // The index follows an answer still being written.
    js(r,@"showIndex();true");
    check(r,@"/13 follow-ups/.test(askBody.innerText)&&hunt('and now').length===1&&/Answering|And now/.test(askBody.innerText)",@"a question still being answered is listed");
    [r answer:r.request result:@{@"answer":@"The bank gave way at once.",@"sources":@[]}];
    check(r,@"askView==='index'&&/bank gave way/.test((hunt('gave way'),askBody.innerText))&&document.activeElement===askBody.querySelector('input')",@"its answer joins the list and never takes the focus");
    // A full page has room for an outline, and the book comes back with a quotation.
    js(r,@"hunt('');big.turns.pop();big.turns[12].sources=[{quote:'x',a:point(0,0),b:point(0,20)}];big.draft='Still here';openQuestion(big);question.setSelectionRange(3,3);$('askPage').click();true");
    check(r,@"ask.classList.contains('wide')&&$('askPage').textContent==='Show the page'&&!$('askOutline').hidden&&$('askOutline').querySelectorAll('button').length===15&&$('askOutline').getBoundingClientRect().right<askBody.querySelector('.answer').getBoundingClientRect().left&&document.activeElement===question&&question.value==='Still here'",@"a full page outlines the discussion");
    check(r,@"(()=>{const s=$(big.turns[12].id),q=s.querySelector('.sources').getBoundingClientRect(),a=s.querySelector('.answer').getBoundingClientRect();return q.left>a.right&&q.right<innerWidth&&Math.abs(q.top-a.top)<20&&askBody.scrollLeft===0})()",@"quotations sit in the margin");
    js(r,@"(b=>{b.focus();b.click()})($('askOutline').querySelectorAll('button')[6]);true");
    check(r,@"!!$(big.turns[6].id).querySelector('.answer')&&Math.abs($(big.turns[6].id).firstChild.getBoundingClientRect().top-askBody.getBoundingClientRect().top-4)<2&&!$('askOutline').hidden&&thread.draft==='Still here'&&$('askOutline').querySelector('[aria-current]').textContent===big.turns[6].question",@"the outline opens an exchange");
    check(r,@"$('askOutline').contains(document.activeElement)&&document.activeElement.textContent===big.turns[6].question",@"the outline keeps the focus");
    js(r,@"askBody.querySelector('.sources .row').click();true");
    check(r,@"!ask.hidden&&ask.classList.contains('docked')&&!ask.classList.contains('full')&&$('askPage').textContent==='Full page'&&active.i===0",@"a quotation brings the book back beside it");
    js(r,@"backOne();$('askPage').click();closePanels();askHere();true");
    check(r,@"!ask.classList.contains('full')",@"the next question starts beside its page");
    for (NSArray *s in @[@[@1060,@800],@[@900,@700],@[@480,@720]]) {
        size(r,[s[0] doubleValue],[s[1] doubleValue]);
        check(r,@"(()=>{const fits=e=>{const b=e.getBoundingClientRect();return b.left>=0&&b.right<=innerWidth&&e.scrollWidth<=e.clientWidth+1};const all=[];for(const full of [false,true]){ask.classList.remove('full');thread=big;compose();if(full)$('askPage').click();all.push(fits($('askBar')),fits(askBody),$('submitQuestion').getBoundingClientRect().bottom<=innerHeight);showIndex();all.push(fits($('askBar')),fits(askBody),fits(askBody.querySelector('.tools')))}closePanels();return all.every(Boolean)||JSON.stringify(all)})()",[NSString stringWithFormat:@"everything fits at %@",s]);
    }
    size(r,1280,860);
    // Asking from the index is about the book. Asking on a page stays with its chapter.
    js(r,@"showIndex();[...askBody.querySelectorAll('button')].find(b=>b.textContent==='New question').click();true");
    check(r,@"thread.about&&!thread.b&&question.placeholder==='Ask about the book…'&&(thread.draft='What is it all about?',compose(),closePanels(),travel(point(0,0)),askHere(),!thread.about&&/this page/.test(question.placeholder))&&(showIndex(),counts()[0]==='2 discussions')",@"a question for the book goes with the book");
    check(r,@"(()=>{const before=state.threads.length;askAbout();const t=thread,fresh=t.about&&!t.draft&&!t.turns.length&&state.threads.length===before+1;state.threads=state.threads.filter(x=>x!==t);thread=null;showIndex();return fresh})()",@"a new question never takes over an unsent one");
    check(r,@"(()=>{closePanels();travel(point(2,0));originPoint=null;askHere(true);const mine=thread;mine.draft='Mine';closePanels();askAbout();const other=thread;closePanels();askHere();const ok=other.about&&thread===mine;state.threads=state.threads.filter(x=>x!==mine&&x!==other);thread=null;closePanels();travel(point(0,0));showIndex();return ok})()",@"the card comes back to this page's question, not an empty one about the book");
    check(r,@"(()=>{const items=[...askBody.querySelectorAll('.item')],stops=indexStops(),go=(el,key)=>{el.focus();el.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true,cancelable:true}));return document.activeElement},row=items[1].firstChild,k=stops.indexOf(row);return go(items[1].lastChild,'ArrowDown')===stops[k+1]&&go(items[1].lastChild,'ArrowUp')===stops[k-1]&&go(askBody.querySelector('.fresh'),'ArrowUp')===askBody.querySelector('input')})()",@"the arrows start from a row's own button too");
    check(r,@"(()=>{const had=state.threads;state.threads=[];closePanels();state.coverage=[];travel(point(2,0));originPoint=null;askAbout();const t=thread;closePanels();travel(point(0,0));originPoint=null;askAbout();const f=freeze(thread,'Why?'),ok=t===thread&&f.limit===pageEnd()&&f.limit<=chapters[1].start&&f.excerpts.every(x=>endOf(x.range)<=f.limit)&&f.chapter===chapterAt(0,0,f.limit);state.threads=had;thread=null;closePanels();state.coverage=chapters.map((c,i)=>[i,0,c.text.length]);return ok})()",@"a question about the book never reaches past the reader");
    // A letter can fold into two or none, and bold can split a word.
    check(r,@"(()=>{const at=(t,q)=>{const f=findWords(t,[q]);return f&&t.slice(...f)};const box=node('div');drawAnswer(box,'In 北京**大学** and\\nthere.\\n\\nNext one.');return at('ßabc e\u0301','abc')==='abc'&&at('Œuf… cafe\u0301 noir','cafe')==='cafe\u0301'&&at('a… b… cœur vif','coeur')==='cœur'&&at('a ｶﾞ b','ガ')==='ｶﾞ'&&at('\u1112\u1161\u11ab\u1100\u1173\u11af.','한글')==='\u1112\u1161\u11ab\u1100\u1173\u11af'&&at('x','y')===null&&findIn(box,['北京大学']).toString()==='北京大学'&&findIn(box,['and there']).toString()==='and\\nthere'&&/^there\\.\\s*Next$/.test(findIn(box,['there. next']).toString())&&(showIndex(),hunt('\u0301').length===0)&&/No matches/.test(askBody.innerText)})()",@"found words are marked exactly");
    js(r,@"window.wordy=made(0,'',[['One\\ntwo\\nthree\\nfour\\nfive\\nsix\\nseven\\nquokka?','No.'],['More?','Yes.'],['Still?','Yes.']]);showIndex();hunt('quokka')[0].click();true");
    check(r,@"(()=>{const b=[...CSS.highlights.get('sought')][0].getBoundingClientRect(),v=askBody.getBoundingClientRect();return !askBody.querySelector('.asked.long')&&!!$(wordy.turns[0].id).querySelector('.answer')&&b.height>0&&b.bottom<=v.bottom&&(state.threads=state.threads.filter(t=>t!==wordy),thread=null,true)})()",@"words far down a long question are shown");
    check(r,@"(()=>{showIndex();hunt('fewer floods')[0].focus();drawIndex();const kept=document.activeElement===askBody.querySelector('[data-turn]');thread=big;closePanels();travel(point(0,0));showIndex();askHere();const here=thread!==big;thread=big;closePanels();showIndex();visit(point(2,0),null,{keep:true});backOne();const back=askView==='index'&&!ask.hidden;closePanels();thread=null;return kept&&here&&back})()",@"the list keeps its place, and never brings back another discussion");
    check(r,@"(()=>{thread=big;compose();$('askPage').click();const shown=()=>$('askOutline').getClientRects().length>0,wide=shown();showInBook(point(0,0),point(0,9));return wide&&!shown()&&!ask.hidden})()",@"the outline leaves with the full page");
    js(r,@"compose();$('askPage').click();window.outlined=()=>$('askOutline').getClientRects().length>0;true");
    BOOL wide=[js(r,@"outlined()") boolValue];size(r,900,860);
    BOOL narrow=[js(r,@"outlined()") boolValue];size(r,1280,860);
    require(wide && !narrow && [js(r,@"outlined()") boolValue],@"the outline follows the window's width");
    // An answer that ends leaves the question and the outline as the reader has them.
    js(r,@"closePanels();thread=null;window.slow=made(0,'',Array.from({length:40},(_,k)=>['Step '+k+'?','Yes.']));slow.draft='One\\ntwo\\nthree\\nfour\\nfive\\nsix\\nseven\\nwombat?';thread=slow;compose();sendQuestion();true");pump(.1);
    js(r,@"showIndex();hunt('wombat')[0].click();$('askPage').click();$('askOutline').scrollTop=0;$('askOutline').firstChild.focus({preventScroll:true});receivePart({id:busy.id,text:'Some of it.'});true");
    NSString *still=@"[...CSS.highlights.get('sought')][0].toString()==='wombat'&&!askBody.querySelector('.asked.long')&&/Show less/.test(askBody.innerText)&&$('askOutline').scrollTop===0&&document.activeElement===$('askOutline').firstChild";
    check(r,still,@"a part of an answer moves nothing else");
    [r answer:r.request result:@{@"answer":@"Some of it. And the rest.",@"sources":@[]}];
    check(r,[still stringByAppendingString:@"&&/And the rest/.test(askBody.lastChild.textContent)&&/What was shared/.test(askBody.lastChild.textContent)&&askBody.lastChild.querySelectorAll('.asked').length===1"],@"nor does its end");
    js(r,@"state.threads=state.threads.filter(x=>x!==slow);thread=null;closePanels();true");
    // Deleting can be undone from the list and from the discussion.
    js(r,@"openQuestion(big);[...ask.querySelectorAll('.more button')].find(b=>b.textContent==='Delete question').click();true");
    check(r,@"(()=>{const row=askBody.querySelector('.gone');return askView==='index'&&!state.threads.includes(big)&&!thread&&row.textContent==='Question deletedUndo'&&row.contains(document.activeElement)&&!row.closest('.group').querySelector('small').textContent})()",@"a discussion deletes itself and its row offers it back");
    key(r,@"z",6,NSEventModifierFlagCommand);
    check(r,@"state.threads.includes(big)&&/Part 2/.test(titles().join())&&!askBody.querySelector('.gone')",@"Command Z brings it back");
    js(r,@"[...askBody.querySelectorAll('.item')].find(x=>x.dataset.thread===big.id).lastChild.click();true");
    check(r,@"!state.threads.includes(big)&&document.activeElement.textContent==='Undo'&&(document.activeElement.click(),state.threads.includes(big))&&!removals.length&&document.activeElement.closest('.item').dataset.thread===big.id",@"deleting a row keeps the keyboard in the list");
    check(r,@"(()=>{const t=made(0,'river',[['ΚΟΣΜΟΣ?','Ο ΚΟΣΜΟΣ.']]);showIndex();const a=hunt('κοσμος').length,w=findWords('ΚΟΣΜΟΣ',['κοσ']);openQuestion(t);made(0,'river',[['Later?','No.']]);thread=state.threads.at(-1);compose();[...ask.querySelectorAll('.more button')].find(b=>b.textContent==='Delete question').click();const fresh=!askBody.querySelector('input').value;state.threads.splice(state.threads.indexOf(t),1);removals.length=0;showIndex();return a===1&&w.join()==='0,3'&&fresh})()",@"Greek is found in any case, and a deleted discussion returns to its own search");
    key(r,@"\033",53,0);
    until(^{return [js(r,@"ask.hidden&&document.activeElement===view") boolValue];},@"Escape closes the index");
    pump(.5);
    [r.window performClose:nil];pump(.4);
    r=start(base,path);
    check(r,@"!readOnly&&state.threads.filter(t=>t.about).length===2&&state.threads.some(t=>t.turns.length===13)",@"the index survives closing the book");
    [r.window performClose:nil];pump(.3);
}
// Preparing a book: an agent reads all of it in parts, and answers use the summaries.
static void mapFlow(NSString *base,NSString *path) {
    SBReader *r=start(base,path);
    size(r,1280,860);
    js(r,@"change({...original});travel(point(20,0));state.coverage=chapters.slice(0,20).map((c,i)=>[i,0,c.text.length]);window.asked=(q,more={})=>{thread={id:newID(),a:point(20,0),draft:q,turns:[],...more};state.threads.push(thread);compose();sendQuestion();return !!busy};window.said=()=>askBody.innerText.replace(/\\s+/g,' ');true");
    check(r,@"(()=>{const p=mapParts(),said=p.map(partText);return canPrepare()&&p.length>40&&p.length<=130&&p[0][0]===0&&p.at(-1)[1]===doc.total&&p.every((x,k)=>x[0]<x[1]&&(!k||x[0]===p[k-1][1]))&&said.every(t=>t.trim()&&t.length<25000)&&said.join('').replace(/\\s/g,'')===chapters.map(c=>c.text).join('').replace(/\\s/g,'')&&p.every(x=>partPlace(x))})()",@"the parts hold all of the book once");
    // From the index, or from a discussion's menu.
    js(r,@"showIndex();$('mapRow').click();true");
    check(r,@"askView==='map'&&document.activeElement.textContent==='Prepare'&&said().includes('about '+mapParts().length+' requests')&&/only use the summaries of what you’ve read/.test(said())",@"what preparing means comes first");
    js(r,@"askBody.querySelector('[data-act=model]').click();true");
    check(r,@"askView==='map'&&modelsOpen()",@"another model can do it");
    key(r,@"\033",53,0);
    check(r,@"(!modelsOpen()&&askView==='map'&&document.activeElement.dataset.act==='model')||askView",@"Escape returns from the models");
    key(r,@"\033",53,0);
    check(r,@"(askView==='index'&&document.activeElement.id==='mapRow')||askView",@"and from there to the list");
    require(!r.parts,@"nothing left yet");
    js(r,@"thread={id:newID(),a:point(20,0),draft:'',turns:[]};compose();$('mapItem').click();askBody.querySelector('.primary').click();true");pump(.1);
    require(r.parts.count==[js(r,@"mapParts().length") unsignedIntegerValue],@"every part leaves");
    require([r.record[@"state"][@"map"][@"date"] doubleValue]>0,@"the record comes first");
    check(r,@"preparing.left.size===mapParts().length&&document.activeElement.textContent==='Stop'&&/^Preparing this book/.test(said())",@"it says so, and can be stopped");
    // They come in any order, and the last ones are ahead of the reader.
    NSUInteger all=r.parts.count;
    NSString *run=js(r,@"window.stop=askBody.querySelector('[data-act=go]');stop.focus();preparing.id");
    for (NSUInteger k=all;k-->0;) if (k%2==0) [r emit:@"summary" value:@{@"id":run,@"part":[NSString stringWithFormat:@"p%lu",k],@"text":k==2 ? @"" : [NSString stringWithFormat:@"SUMMARY %lu.",k]}];
    pump(.1);
    check(r,@"document.activeElement.textContent==='Stop'&&askBody.querySelector('progress').value===Math.ceil(mapParts().length/2)&&stop.isConnected&&said().includes(partsReady())&&(leaveMap(),askView==='compose'&&$('mapItem').textContent==='Preparing this book'&&$('mapItem').title==='Preparing this book')",@"progress keeps the keyboard where it is");
    check(r,@"asked('What happened so far?')",@"questions go on meanwhile");
    NSDictionary *(^sent)(void)=^{return (NSDictionary *)[NSJSONSerialization JSONObjectWithData:[r.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];};
    NSArray *rows=sent()[@"map"];
    NSString *want=js(r,@"summaries().filter(x=>x[2]&&x[1]<=chapters[20].start).sort((x,y)=>x[0]-y[0]).map(x=>x[2]).join()");
    require(rows.count>5 && [[[rows valueForKey:@"text"] componentsJoinedByString:@","] isEqual:want],@"only the summaries of what was read, in order");
    require([rows[0][@"where"] length] && [rows[0] count]==2,@"each says where it is");
    [r answer:r.request result:@{@"answer":@"Much.",@"sources":@[]}];
    js(r,@"ask.querySelector('.shared').open=true;true");pump(.05);
    check(r,@"thread.turns[0].map>5&&ask.textContent.includes('Summaries of '+thread.turns[0].map+' parts of the book')||thread.turns[0].map+' '+ask.textContent",@"what was shared counts them");
    check(r,@"(()=>{const k=chapters[20].text.search(/\\w/);return asked('?',{b:point(20,k+6),a:point(20,k),word:true})})()",@"look a word up");
    require([sent()[@"map"] count]==0,@"a word needs no summaries");
    js(r,@"stopQuestion();state.whole=true;asked('And the end?');true");
    require([sent()[@"map"] count]>rows.count && [r.captured containsString:[NSString stringWithFormat:@"SUMMARY %lu.",(all-1)/2*2]],@"all of them without the spoiler limit");
    js(r,@"stopQuestion();state.whole=false;showMap('index');askBody.querySelector('[data-act=go]').click();true");
    check(r,@"!preparing&&document.activeElement.textContent==='Continue'&&summaries().length===Math.ceil(mapParts().length/2)",@"stopping keeps what was done");
    [r emit:@"summary" value:@{@"id":run,@"part":@"p1",@"text":@"LATE"}];
    check(r,@"!summaries().some(x=>x[2]==='LATE')",@"nothing arrives after that");
    js(r,@"askBody.querySelector('.primary').click();true");pump(.1);
    require(r.parts.count==all/2,@"only the rest is read");
    // The names of the parts start again. What the stopped run still had to say isn't about them.
    [r emit:@"summary" value:@{@"id":run,@"part":@"p1",@"text":@"LATE"}];
    [r emit:@"prepared" value:@{@"id":run,@"error":@""}];
    check(r,@"!!preparing&&!summaries().some(x=>x[2]==='LATE')",@"nor after starting again");
    [r emit:@"prepared" value:@{@"id":js(r,@"preparing.id"),@"error":@"unavailable"}];
    check(r,@"!preparing&&/offline or out of quota/.test(said())&&/Continue/.test(said())",@"a failure says what to do");
    // Closing the book keeps them. The agent's own helper does the rest.
    js(r,@"persist();true");pump(.5);
    [r.window performClose:nil];until(^{return r.closed;},@"close");
    r=start(base,path);
    js(r,@"window.said=()=>askBody.innerText.replace(/\\s+/g,' ');showIndex();true");
    check(r,@"!readOnly&&/^Stopped at/.test($('mapRow').querySelector('small').textContent)&&$('mapRow')===askBody.querySelector('#mapRow')",@"they survive closing the book");
    r.model=@{@"provider":@"codex",@"label":@"Codex · One",@"model":@"studio/one",@"name":@"One"};
    js(r,@"useModel({provider:'codex',label:'Codex · One',model:'studio/one',name:'One'});showMap('index');askBody.querySelector('.primary').click();true");pump(.1);
    require(r.parts.count==all/2,@"and the rest can still be read");
    [r bridge:@{@"op":@"prepare",@"provider":@"codex",@"model":@"studio/one",@"book":@"Bend",@"parts":@(r.parts.count)} then:r.parts];
    for (int i=0;r.helpers[@"prepare"] && i<800;i++) pump(.025);
    check(r,@"(!preparing&&!unread().length&&summaries().some(x=>/^Mara is in /.test(x[2]))&&/^Book summaries/.test(said())&&state.map.provider.split(', ').length===2&&said().includes('Codex · One'))||said()",@"summaries through the native bridge");
    check(r,@"(leaveMap(),$('mapRow')===$('mapRow').parentElement.lastChild)",@"a prepared book keeps its line out of the way");
    // Too many words for one question: each gives up its end, at a sentence.
    check(r,@"(()=>{const old=state.map;state.map={...old,parts:old.parts.map(([a,b])=>[a,b,'She went to the river — again. '.repeat(36)])};const rows=summariesUpTo(doc.total),n=rows.reduce((n,x)=>n+length8(x.where)+length8(x.text),0);state.map=old;return n<=mapLimit&&n>mapLimit/2&&rows.length===mapParts().length&&rows.every(x=>x.text.endsWith('again.'))})()",@"long summaries fit");
    check(r,@"(()=>{const keep=chapters.slice(),keepDoc=doc,h=headings,old=state.map,out=[];const book=(cs,hs=[])=>{let at=0;chapters.splice(0,chapters.length,...cs.map(([text,breaks=[]])=>{const c={...keep[0],text,breaks,start:at,links:[],passages:null};at+=text.length;return c}));doc={...keepDoc,total:at};headings=hs;bookParts=null;return mapParts()};try{const giant=book([['word '.repeat(220000),[1000000]]]);out.push(giant.length>60&&giant.every(p=>partText(p).length<30000));const zh=book([['大字😀'.repeat(50000)]]);out.push(zh.every(p=>partText(p).isWellFormed()&&partBefore(p).isWellFormed()));const many=book(Array.from({length:180},()=>['a '.repeat(2250)]),Array.from({length:180},(_,k)=>({i:k,at:k*4500,end:k*4500,title:'章'.repeat(90),full:'章'.repeat(90)})));state.map={provider:'x',date:1,parts:many.map(([a,b])=>[a,b,'She went. '.repeat(45)])};const rows=summariesUpTo(doc.total);out.push(many.length<=200&&rows.length===many.length&&rows.reduce((n,x)=>n+length8(x.where)+length8(x.text),0)<=mapLimit&&rows.every(x=>/%\\)$/.test(x.where)));const late=book([['b '.repeat(40000)]],[{i:0,at:0,end:13000,title:'Mara Dies',full:'Mara Dies'}]);out.push(!partPlace(late[0],10000).includes('Mara')&&!partPlace(late[0]).includes('Mara')===late[0][1]<13000);state.map={provider:'x',date:1,parts:[[0,late[0][1],'A'],[0,late[0][1],'B'],[5,9000,'C']]};const toc=['Contents','Mara dies','It was a quiet morning. '.repeat(900)];book([[toc.join(''),[8,17]]]);chapters[0].links=[[8,9]];bookParts=null;const first=partText(mapParts()[0]);out.push(!first.includes('Mara dies')&&first.startsWith('Contents')&&/quiet/.test(first));book([['b '.repeat(40000)]]);out.push(summaries().length===1&&unread().length===late.length-1&&mapEnd(doc.total)===late[0][1])}finally{chapters.splice(0,chapters.length,...keep);doc=keepDoc;headings=h;state.map=old;bookParts=null}return out.every(Boolean)||out.join()})()",@"odd books split well, and what is sent stays small and behind the limit");
    check(r,@"(()=>{const t={id:'t',a:point(21,0),draft:'',turns:[]},bad=[];for(const at of [2600,4200,6100])for(const back of [0,1500,5000]){travel(point(21,at));t.a=point(21,Math.min(chapters[21].text.length-1,Math.max(0,at-back)));const limit=chapters[21].start+Math.min(chapters[21].text.length,at+900),keep=state.map;state.map={...keep,parts:keep.parts.filter(x=>x[1]<=chapters[21].start)};const {ranges}=nearby(t,limit),told=mapEnd(limit);state.map=keep;const list=ranges.map(([i,x,y])=>[chapters[i].start+x,chapters[i].start+y]).sort((x,y)=>x[0]-y[0]);if(list.some((x,k)=>k&&x[0]<list[k-1][1]))bad.push('twice '+at+' '+back);let end=told;for(const [x,y] of list){if(x>end&&partText([end,x]).trim())bad.push('gap '+at+' '+back);end=Math.max(end,y)}if(limit>end&&partText([end,limit]).trim())bad.push('end '+at+' '+back)}return !bad.length||bad.join()})()",@"what was read since the last summary goes once and whole");
    js(r,@"showMap('index');for(const b of [askBody.querySelector('[data-act=delete]')]){b.focus();b.click()}true");
    check(r,@"!state.map&&document.activeElement.id==='leaveMap'&&!summariesUpTo(doc.total).length&&/⌘Z brings them back/.test(askBody.innerText)",@"summaries can be deleted");
    key(r,@"z",6,NSEventModifierFlagCommand);
    check(r,@"!unread().length&&/^Book summaries/.test(said())",@"Command Z brings them back");
    // A word waiting for its first model keeps its card, and nothing was sent.
    js(r,@"window.r0=false;closePanels();dropWord();useModel(null);(()=>{const k=301+chapters[21].text.slice(300).search(/ [a-z]{5}/);travel(point(21,k));selectedRange({a:point(21,k),b:point(21,k+5)});define()})();r0=!!word&&!busy;[...wordCard.querySelectorAll('button')].find(b=>b.textContent==='Choose a model').click();r0=r0&&modelsOpen();true");
    key(r,@"\033",53,0);
    check(r,@"(!modelsOpen()&&r0&&!!word&&wordCard.contains(document.activeElement)&&!wordCard.hidden&&ask.hidden&&!busy&&!word.turns.length)||[modelsOpen(),r0,!!word,wordCard.hidden,ask.hidden,askView,!!busy].join()",@"giving up on a first model goes back to the word");
    js(r,@"dropWord();thread=null;showMap('index');window.was=state.map;dropMap();askBody.querySelector('[data-act=go]').click();true");
    js(r,@"window.on=modelsOpen();receiveModel({provider:'codex',label:'Codex · One',model:'studio/one',name:'One'});drawMap();window.held=modelsOpen()&&askBody.querySelector('[data-act=go]').textContent==='Choose a model';askBody.querySelector('[data-act=go]').click();askBody.querySelector('[data-act=go]').focus();true");
    // The menu says it closed in an event of its own, later on a busy Mac.
    until(^{return [js(r,@"askBody.querySelector('[data-act=go]')?.textContent==='Prepare'") boolValue];},@"the menu hands over the model it held");
    check(r,@"on&&held&&!modelsOpen()&&!preparing&&askBody.querySelector('[data-act=go]').textContent==='Prepare'&&document.activeElement===askBody||[on,held,modelsOpen(),!!preparing,document.activeElement.id].join()",@"a model from another window never prepares the book");
    js(r,@"useModel(null);drawMap();askBody.querySelector('[data-act=go]').focus();receiveModel({provider:'codex',label:'Codex · One',model:'studio/one',name:'One'});true");
    check(r,@"!preparing&&document.activeElement===askBody",@"not even when the menu had closed before");
    check(r,@"(()=>{const b=askBody.querySelector('[data-act=model]');b.click();const on=modelsOpen(),pad=node('div');pad.style.height='3000px';askBody.append(pad);askBody.scrollTop=2500;askBody.dispatchEvent(new Event('scroll'));const off=!modelsOpen();pad.remove();return on&&off||[on,off].join()})()",@"the menu leaves with its button");
    js(r,@"undoRemoval();showMap('index');dropMap();prepareBook();true");pump(.1);
    check(r,@"(undoRemoval(),!!preparing&&!summaries().length)",@"but not over new ones");
    js(r,@"setDisabled(true);true");
    check(r,@"!preparing&&!canPrepare()",@"turning questions off stops it");
    js(r,@"setDisabled(false);true");
    check(r,@"(()=>{const old=state,ok=(map)=>{readOnly=false;state={threads:[],map};validateState();const open=!readOnly;readOnly=true;state=old;return open},m=(...parts)=>({provider:'One',date:1,parts}),good=ok(undefined)&&ok(m())&&ok(m([0,5,'']))&&!ok(null)&&!ok([])&&!ok(m([0,5]))&&!ok(m([5,5,'x']))&&!ok(m([0,1e9,'x']))&&!ok(m([-1,5,'x']))&&!ok(m([0,5,3]))&&!ok({...m(),provider:3});readOnly=false;return good})()",@"malformed summaries lock recovery");
    [r.window performClose:nil];pump(.3);
}
int main(int argc,char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        stayBehind();
        [NSApp finishLaunching];
        readers=[NSMutableSet set];
        looks=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@"tools/book-looks.json"] options:0 error:nil];
        recentModels=@[@{@"provider":@"fixture",@"label":@"Offline",@"model":@"fixture",@"name":@"Fixture"}];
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
        // tools/test-reader runs each part in its own process and directory.
        NSString *part=NSProcessInfo.processInfo.environment[@"READER_PART"],*bend=[dir stringByAppendingPathComponent:@"bend.epub"];
        BOOL (^runs)(NSString *)=^BOOL(NSString *name){return !part || [part isEqual:name];};
        if (runs(@"book")) {
        SBReader *r=start(base,file);
        require([js(r,@"chapters.length") intValue]==40,@"spine order");
        size(r,1024,720);
        check(r,@"change({...original});travel(point(0,0));prefs.pages&&page===0",@"start at the first page");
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
        NSLog(@"Checking %@",js(r,@"JSON.stringify({pages:lastPage+1,stride,width:book.clientWidth,height:book.clientHeight,scrollWidth:book.scrollWidth,scrollHeight:book.scrollHeight})"));
        check(r,@"lastPage+1>=chapters.length && stride>0",@"120,000 words must span at least 40 pages");
        check(r,@"book.clientHeight===view.clientHeight-parseFloat(getComputedStyle(view).paddingTop)-parseFloat(getComputedStyle(view).paddingBottom)&&book.scrollWidth>book.clientWidth&&book.scrollHeight<=book.clientHeight+1",@"long book overflows horizontally within the page");
        require([js(r,@"(()=>{let last=-1;for(let i=0;i<=lastPage;i++){goPage(i);const p=capture(),x=chapters[p.i].start+offsetOf(p);if(x<=last)return [i,last,x];last=x}return true})()") isEqual:@YES],@"every page advances");
        require([js(r,@"(()=>{const range=new Range();range.selectNodeContents(runs.at(-1).t);const end=Array.from(range.getClientRects()).at(-1),v=view.getBoundingClientRect();return end.left>=v.left&&end.right<=v.right&&end.top>=v.top&&end.bottom<=v.bottom})()") boolValue],@"last line reachable");
        require([js(r,@"(()=>{let last=Infinity;for(let i=lastPage;i>=0;i--){goPage(i);const p=capture(),x=chapters[p.i].start+offsetOf(p);if(x>=last)return false;last=x}return true})()") boolValue],@"every reverse turn retreats");
        check(r,@"(()=>{const last=lastPage;change({...prefs,pages:false});if(book.scrollHeight<=view.clientHeight)return false;change({...prefs,pages:true});goPage(lastPage);return lastPage===last&&capture().i===chapters.length-1})()",@"last page remains reachable after switching back from scroll");
        js(r,@"startup=false;change({...prefs,pages:false});restore(point(2,520));state.notes.push({id:newID(),a:point(2,520),b:point(2,540),text:'kept'});settle();true");
        until(^{return (BOOL)([r.record[@"state"][@"anchor"][@"i"] intValue]==2 && [r.record[@"state"][@"anchor"][@"byte"] intValue]>390);},@"resume inside a sentence in another chapter");
        [r.window performClose:nil];
        until(^{return r.closed;},@"close");
        require([NSFileManager.defaultManager moveItemAtPath:file toPath:moved error:nil],@"move");
        SBReader *again=start(base,moved);
        require([again.record[@"state"][@"anchor"][@"i"] intValue]==2,@"resume");
        check(again,@"(()=>{const m=state.notes.at(-1);notebook();closePanels();editNote(m);const ok=m.text==='kept'&&m.body===''&&document.querySelector('#notes textarea').value==='';closePanels();return ok})()",@"a note saved without its words opens empty");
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
        }
        for (NSString *name in @[@"demo.epub",@"two.epub"]) {
            if (!runs(name)) continue;
            SBReader *demo=start(base,[dir stringByAppendingPathComponent:name]);
            require([js(demo,@"outline[0].title") isEqual:@"Part 1"],@"EPUB 2/3 table of contents");
            require([js(demo,@"book.querySelector('a').click();$('preview').textContent") containsString:@"meander"],@"nonlinear note");
            require([js(demo,@"closePanels();openNav('Find');window.seek=q=>{const f=nav.querySelector('input');f.value=q;f.oninput()};seek('Mara');!nav.textContent.includes('Mara')&&!hits.length&&/^Show \\d+ later in the book$/.test(nav.querySelector('.row').textContent)") boolValue],@"later matches are counted, not shown");
            require([js(demo,@"nav.querySelector('.row').click();nextHit(1);hits.length>0&&active.i>0&&snapshot().anchor.i===0&&!state.coverage.length&&!nav.hidden&&nav.matches('.docked, .slim')") boolValue],@"visiting never earns progress");
            require([js(demo,@"showLater=false;backOne();window.returned=!originPoint&&!historyStack.length;selectedRange({a:point(0,2),b:point(0,7)});mark('Highlight');returned&&state.marks.length===1&&active.i===0") boolValue],@"select and highlight");
            require([js(demo,@"book.querySelector('img').src.startsWith('scratch-art://book/')") boolValue],@"safe local figure");
            require([js(demo,@"(()=>{const a=point(0,20);active=a;restore(a);selectedRange({a,b:point(0,31)});const text=getSelection().toString();for(let i=0;i<200;i++)change({...prefs,pages:i%2===0,size:i%3?21:42});return !!text&&getSelection().toString()===text&&same(active,a)})()") boolValue],@"200 reflows preserve selection");
            require([js(demo,@"change({...prefs,pages:false});travel(point(0,0));visibleText().length>0") boolValue],@"scroll coverage");
            js(demo,@"window.touches=b=>tailPage.selected.some(r=>overlaps({left:b.left,right:b.right,top:b.top+1,bottom:b.bottom-1},r));change({...prefs,pages:true,size:21});true");
            js(demo,@"book.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));selectedRange({a:point(0,0),b:point(0,8)});true");
            pump(.12);
            require([js(demo,@"!getSelection().isCollapsed&&$('selection').hidden") boolValue],@"no selection menu during drag");
            js(demo,@"book.dispatchEvent(new PointerEvent('pointerup',{bubbles:true}));true");
            pump(.12);
            require([js(demo,@"(()=>{const m=tail.getBoundingClientRect(),r=getSelection().getRangeAt(0).getClientRects()[0];return tail.dataset.place==='line'&&m.width===210&&m.height===32&&Math.abs(m.left-r.right-4)<1&&m.right<=innerWidth-8&&m.top<r.bottom&&m.bottom>r.top})()") boolValue],@"tail continues a finished line on release");
            require([js(demo,@"(()=>{const text=chapters[0].text;for(let i=0;i+4<text.length;i+=4){const r=interval(point(0,i),point(0,i+4));if(!r)continue;const line=r.getBoundingClientRect();if(line.top<160||line.bottom>innerHeight-100)continue;book.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));getSelection().setBaseAndExtent(r.endContainer,r.endOffset,r.startContainer,r.startOffset);book.dispatchEvent(new PointerEvent('pointerup',{bubbles:true}));const m=tail.getBoundingClientRect();return m.width>0&&tail.dataset.place!=='line'&&!touches(m)&&(tail.dataset.place!=='above'||m.bottom<=tailPage.first.top)}return false})()") boolValue],@"reverse drag stays clear of the selection");
            require([js(demo,@"visit(point(2,0));turn(1);turn(-1);const adopted=!originPoint;visit(point(4,0));backOne();adopted&&!originPoint&&snapshot().anchor.i===2") boolValue],@"turning a page adopts the place, and back returns to it");
            require([js(demo,@"selectedRange({a:point(0,0),b:point(0,8)});editNote();let field=$('notes').querySelector('textarea');field.value='PRIVATE_NOTE';field.oninput();leaveNote();notebook();state.notes.length===1") boolValue],@"one annotation");
            NSSize original=demo.web.bounds.size;
            for (int width=0;width<2;width++) {
                if (width) size(demo,480,original.height);
                js(demo,@"closePanels();getSelection().removeAllRanges();travel(point(0,0));true");
                pump(.15);
                require([js(demo,@"(()=>{renderMargins();const p=document.querySelector('.pin'),r=p.getBoundingClientRect();return p.getAttribute('aria-label')==='Open margin note'&&!p.textContent&&p.querySelector('svg')&&r.width>0&&r.left>=book.getBoundingClientRect().right+4&&r.right<=innerWidth})()") boolValue],@"margin note stays in gutter");
            }
            require([js(demo,@"(()=>{state.notes.push(state.notes[0]);renderMargins();state.notes.pop();const p=document.querySelector('.pin');return p.textContent==='2'&&p.getBoundingClientRect().left>book.getBoundingClientRect().right})()") boolValue],@"stacked notes use a gutter count");
            size(demo,original.width,original.height);
            require([js(demo,@"closePanels();getSelection().removeAllRanges();travel(point(0,0));askHere();thread.draft='Who planted the willows?';true") boolValue],@"draft");
            require(!demo.request && !demo.captured,@"writing never sends");
            require([js(demo,@"compose();sendQuestion();!!busy") boolValue],@"first ask");
            require(demo.captured.length && ![demo.captured containsString:@"Mara"] && ![demo.captured containsString:@"PRIVATE_NOTE"],@"bounded request");
            js(demo,@"searchBook({id:busy.id,query:'Mara planted willows'});true");pump(.15);
            require([demo.captured containsString:@"passages"] && ![demo.captured containsString:@"Mara"],@"a search stops at the limit");
            [demo answer:demo.request result:@{@"answer":@"Not supported",@"sources":@[]}];
            require([js(demo,@"thread.turns[0].status==='verified'&&!thread.turns[0].sources.length&&ask.textContent.includes('Not supported')") boolValue],@"an answer needs no quote");
            require([js(demo,@"state.whole=true;thread.draft='Who planted the willows?';sendQuestion();!!busy") boolValue],@"ask the whole book");
            require([demo.captured containsString:@"Mara"],@"whole-book evidence");
            NSString *old=demo.request;
            js(demo,@"stopQuestion();state.whole=false;true");
            [demo answer:old result:@{@"answer":@"stale"}];
            require([js(demo,@"!busy&&thread.turns.at(-1).status==='interrupted'") boolValue],@"late response discarded");
            require([js(demo,@"(()=>{const u=thread.turns.at(-1);u.status='verified';u.answer='Mara did.';const here=!eligible(u)&&!outgoing(freeze(thread,'Who?')).includes('Mara');state.whole=true;const whole=eligible(u);state.whole=false;u.status='interrupted';return here&&whole})()") boolValue],@"a whole-book answer stays out of later context");
            if ([name isEqual:@"demo.epub"]) {
                for (int i=0;i<40;i++) {
                    require([js(demo,@"thread.draft='Where are the trees?';sendQuestion();!!busy") boolValue],@"direct send");
                    NSDictionary *outgoing=[NSJSONSerialization JSONObjectWithData:[demo.captured dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
                    NSDictionary *ex=[outgoing[@"excerpts"] firstObject];
                    require(ex && ![demo.captured containsString:@"Mara"],@"no broad history");
                    [demo answer:demo.request result:@{@"answer":@"See the passage.",@"sources":@[@{@"id":ex[@"id"],@"quote":i==0?@"invented":ex[@"text"]}]}];
                    require([js(demo,i==0?@"thread.turns.at(-1).status==='verified'&&!thread.turns.at(-1).sources.length":@"thread.turns.at(-1).status==='verified'&&thread.turns.at(-1).sources.length===1") boolValue],@"only verbatim evidence");
                }
            }
            demo.model=@{};
            require([js(demo,@"thread.draft='Unsent';useModel(null);compose();askView==='compose'&&$('submitQuestion').textContent==='Choose a model'") boolValue],@"write before choosing a model");
            require(!demo.catalogs,@"opening Ask never looks for agents");
            js(demo,@"$('submitQuestion').click();modelMenu.querySelector('.foot .model')?.click();true");
            for(int i=0;!demo.catalogs && i<200;i++)pump(.025);
            require(demo.catalogs.count==1 && [demo.catalogs[0][@"provider"] isEqual:@"codex"],@"isolated mock catalog");
            require([js(demo,@"$('modelSearch').value='studio/one';$('modelSearch').oninput();modelMenu.querySelector('.list .model').click();true") boolValue],@"first use model picker");
            pump(.12);
            require([js(demo,@"provider==='Codex · One'&&ask.querySelector('textarea').value==='Unsent'&&!thread.turns.some(t=>eligible(t))") boolValue],@"model switch keeps draft and excludes prior history");
            require([js(demo,@"thread.draft='Where are the trees?';sendQuestion();!!busy") boolValue],@"send via chosen model");
            [demo bridge:@{@"op":@"ask",@"provider":demo.model[@"provider"],@"model":demo.model[@"model"],@"wire":demo.captured} then:nil];
            for(int i=0;demo.request && i<200;i++)pump(.025);
            require([js(demo,@"thread.turns.at(-1).status==='verified'&&thread.turns.at(-1).answer==='By the bank.'") boolValue],@"mock answer through native bridge");
            // The agent asks for more of the book, and the reader answers it.
            BOOL webbed=NO;
            require([js(demo,@"state.whole=true;thread.draft='look it up';sendQuestion();!!busy") boolValue],@"send a question that needs a search");
            [demo bridge:@{@"op":@"ask",@"provider":demo.model[@"provider"],@"model":demo.model[@"model"],@"wire":demo.captured} then:nil];
            for(int i=0;demo.request && i<200;i++)pump(.025);
            require([js(demo,@"(()=>{state.whole=false;const u=thread.turns.at(-1);return u.status==='verified'&&u.answer==='Mara planted them.'&&u.searches.join()==='Mara willows'})()") boolValue],@"search through native bridge");
            // Only with spoilers allowed can the web be searched, in words the record shows.
            require([js(demo,@"(()=>{const here=JSON.parse(outgoing(freeze(thread,'web it'))).web;state.whole=true;const word={id:'w',word:true,a:thread.a,b:thread.b,turns:[]};state.threads.push(word);const looked=freeze(word,'?').web;state.threads.pop();thread.draft='web it';sendQuestion();return !here&&!looked&&!!busy})()") boolValue],@"send a question that needs the web");
            [demo bridge:@{@"op":@"ask",@"provider":demo.model[@"provider"],@"model":demo.model[@"model"],@"wire":demo.captured} then:nil];
            for(int i=0;demo.request && !webbed && i<200;i++) {
                pump(.01);
                webbed=[js(demo,@"/^Searching the web|^Reading what it found on the web/.test(reading)&&!!busy?.web") boolValue];
            }
            require(webbed && [[demo.store load:demo.edition][@"state"][@"threads"] description].length && [[[demo.store load:demo.edition][@"state"][@"threads"] description] containsString:@"critics web it"],@"what it looks for is saved first");
            for(int i=0;demo.request && i<1200;i++)pump(.025);
            check(demo,@"(()=>{state.whole=false;const u=thread.turns.at(-1),row=$(u.id).querySelector('.sources .row');const saw=JSON.stringify([u.status,u.answer,u.web,u.pages,u.sources,row&&[...row.children].map(x=>x.textContent),row?.title]);return saw===JSON.stringify(['verified','A critic did.',['critics web it'],[{title:'A review',url:'https://example.com/a'}],[],['A review','example.com'],'https://example.com/a'])||saw})()",@"the page an answer cites");
            check(demo,@"(()=>{const u=thread.turns.at(-1),was=u.pages;u.pages=[{title:'example.com',url:'https://www.example.com/a'}];const x=showTurn(u).querySelector('.sources .row');u.pages=was;return x.textContent==='example.com'&&x.getAttribute('aria-label')==='Open in your browser: example.com'})()",@"a site's name shows once");
            js(demo,@"$(thread.turns.at(-1).id).querySelector('.shared summary').click();true");pump(.1);
            check(demo,@"$(thread.turns.at(-1).id).querySelector('.shared').innerText.includes('Searched the web for critics web it')",@"the words that left are shown");
            js(demo,@"$(thread.turns.at(-1).id).querySelector('.sources .row').click();true");pump(.1);
            require([demo.captured isEqual:@"https://example.com/a"],@"a cited page opens in the browser");
            js(demo,@"for(const x of ['file:///etc/hosts','javascript:1','scratch-art://book/1','https://','https://a:b@example.com/','https://a@example.com/',3])send('browse',x);true");pump(.1);
            require([demo.captured isEqual:@"https://example.com/a"],@"nothing else opens");
            // Stopped half-way, it keeps the record of what left. Later pages change nothing.
            require([js(demo,@"state.whole=true;thread.draft='web it';sendQuestion();!!busy") boolValue],@"ask the web again");
            check(demo,@"(()=>{const {id}=busy,turn=busy;searchWeb({id:'old',query:'x'});const wrong=!!turn.web;searchWeb({id,query:'some words'});const waiting=$(id).querySelector('.error').textContent;receivePages({id,pages:null});const without=$(id).querySelector('.error').textContent;receivePages({id,pages:[]});const none=$(id).querySelector('.error').textContent;stopQuestion();receivePages({id,pages:[{id:'w1',title:'A',url:'https://example.com/',text:'x'}]});state.whole=false;const saw=[wrong,waiting,without,none,turn.status,turn.web.join(),webPages.length].join();return saw==='false,Searching the web…,Thinking…,Thinking…,interrupted,some words,0'||saw})()",@"stopping while it searches the web");
            check(demo,@"(()=>{state.whole=false;thread.draft='web it';sendQuestion();const {id}=busy,turn=busy;searchWeb({id,query:'x'});stopQuestion();return !turn.web})()",@"the web stays closed while spoilers are avoided");
            js(demo,@"thread.saved=true;thread.draft='Unsent';persist();true");
            [demo.window performClose:nil];pump(.4);
            SBReader *reopened=start(base,[dir stringByAppendingPathComponent:name]);
            require([js(reopened,@"state.threads.some(t=>t.saved&&t.draft==='Unsent')&&!busy&&state.notes[0].body==='PRIVATE_NOTE'") boolValue],@"draft and margin survived");
            require([js(reopened,@"(()=>{const old=state;state={threads:[{}]};validateState();const locked=readOnly&&flush()===null;state=old;return locked})()") boolValue],@"malformed thread locks recovery");
            require([js(reopened,@"(()=>{const old=state,ok=(recalled,asked)=>{const a=point(0,0);readOnly=false;state={threads:[{id:'t',a,draft:'',turns:[{thread:'t',question:'?',excerpts:[],history:[],recalled,asked}]}]};validateState();const open=!readOnly;readOnly=true;state=old;return open};return ok(undefined)&&ok([{turn:'x'}])&&ok([],2)&&!ok([],{rows:[]})&&!ok(null)&&!ok([null])})()") boolValue],@"a malformed recall locks recovery");
            check(reopened,@"(()=>{const old=state,ok=(web,pages)=>{const a=point(0,0);readOnly=false;state={threads:[{id:'t',a,draft:'',turns:[{thread:'t',question:'?',excerpts:[],history:[],web,pages}]}]};validateState();const open=!readOnly;readOnly=true;state=old;return open},page={title:'A',url:'https://example.com/'};return ok()&&ok(['x'],[page])&&!ok('x')&&!ok([3])&&!ok([],[{...page,url:'javascript:1'}])&&!ok([],[{...page,url:'https://a:b@example.com/'}])&&!ok([],[{...page,url:[page.url]}])&&!ok([],[{url:page.url}])&&!ok([],[null])&&!ok([],page)})()",@"malformed web pages lock recovery");
            [reopened.window close];pump(.15);
            reopened=start(base,[dir stringByAppendingPathComponent:name]);
            js(reopened,@"send('forget');true");pump(.15);
            require(reopened.closed&&![reopened.store load:reopened.edition].count,@"forget stays deleted");
        }
        void (^reset)(void)=^{[NSFileManager.defaultManager removeItemAtPath:[base stringByAppendingString:@".books"] error:nil];};
        if (runs(@"tail")) {reset();selectionTail(start(base,bend));}
        if (runs(@"recovery")) {reset();recovery(base,bend);}
        if (runs(@"shelf")) {reset();bookshelf(base,[dir stringByAppendingPathComponent:@"cover.epub"],bend);}
        if (runs(@"panels")) {reset();panels(base,bend);}
        if (runs(@"ask")) {reset();questionFlow(base,bend);}
        if (runs(@"words")) {reset();wordFlow(base,bend);}
        if (runs(@"around")) {reset();gettingAround(base,[dir stringByAppendingPathComponent:@"notes.epub"]);}
        if (runs(@"back")) {reset();wayBack(base,[dir stringByAppendingPathComponent:@"notes.epub"]);}
        if (runs(@"index")) {reset();indexFlow(base,bend);}
        if (runs(@"map")) {reset();mapFlow(base,file);}
        if (runs(@"model")) {reset();modelDefault(base,bend,[dir stringByAppendingPathComponent:@"two.epub"]);}
        NSLog(@"Reader OK");
    }
}
