#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <sys/mman.h>
#import <sys/stat.h>
#import <dirent.h>
#import <ImageIO/ImageIO.h>
#import <fcntl.h>
#import <unistd.h>

static BOOL transfer(int fd, void *bytes, size_t size, BOOL writing) {
    while (size) {
        ssize_t n=writing ? write(fd,bytes,size) : read(fd,bytes,size);
        if (n<0 && errno==EINTR) continue;
        if (n<=0) return NO;
        bytes=(char *)bytes+n;
        size-=n;
    }
    return YES;
}

static NSData *drainPipe(NSPipe *pipe, NSUInteger limit) {
    NSMutableData *bytes=[NSMutableData data];
    int fd=pipe.fileHandleForReading.fileDescriptor;
    char buffer[32768];
    for (;;) {
        ssize_t n=read(fd,buffer,sizeof buffer);
        if (!n) return bytes;
        if (n<0 && errno==EINTR) continue;
        if (n<0 || bytes.length+n>limit) { [pipe.fileHandleForReading closeFile];return nil; }
        [bytes appendBytes:buffer length:n];
    }
}

// The helper writes one JSON object per line. Pass on each as it arrives.
static void readLines(NSPipe *pipe, void (^found)(NSDictionary *)) {
    NSMutableData *line=[NSMutableData data];
    NSUInteger total=0;
    int fd=pipe.fileHandleForReading.fileDescriptor;
    char buffer[32768];
    for (;;) @autoreleasepool {
        ssize_t n=read(fd,buffer,sizeof buffer);
        if (!n) return;
        if (n<0 && errno==EINTR) continue;
        if (n<0 || (total+=n)>4*1024*1024) { [pipe.fileHandleForReading closeFile];return; }
        for (char *at=buffer,*end=buffer+n;at<end;) {
            char *stop=memchr(at,'\n',end-at);
            [line appendBytes:at length:(stop ?: end)-at];
            if (!stop) break;
            NSDictionary *reply=[NSJSONSerialization JSONObjectWithData:line options:0 error:nil];
            if ([reply isKindOfClass:NSDictionary.class]) found(reply);
            line.length=0;
            at=stop+1;
        }
    }
}

// Signals when a task has exited. waitUntilExit polls its run loop, which adds
// about 60 ms to every book and catalog.
static dispatch_semaphore_t exitSignal(NSTask *task) {
    dispatch_semaphore_t gone=dispatch_semaphore_create(0);
    task.terminationHandler=^(NSTask *done){dispatch_semaphore_signal(gone);};
    return gone;
}

// A book can hold 64 MiB. Map it, so closing the reader returns every page.
static NSData *mapPipe(NSPipe *pipe, size_t limit) {
    int fd=pipe.fileHandleForReading.fileDescriptor;
    char *bytes=mmap(NULL,limit+1,PROT_READ|PROT_WRITE,MAP_ANON|MAP_PRIVATE,-1,0);
    if (bytes==MAP_FAILED) { [pipe.fileHandleForReading closeFile];return nil; }
    size_t length=0;
    for (;;) {
        ssize_t n=read(fd,bytes+length,limit+1-length);
        if (n<0 && errno==EINTR) continue;
        if (n>0) length+=n;
        if (n<0 || length>limit) {
            [pipe.fileHandleForReading closeFile];
            munmap(bytes,limit+1);
            return nil;
        }
        if (!n) break;
    }
    return [[NSData alloc] initWithBytesNoCopy:bytes length:length deallocator:^(void *at,NSUInteger size){munmap(at,limit+1);}];
}

// Serves only the figures already checked below, by position. Nothing else resolves.
static NSString *const artScheme=@"scratch-art";
@interface SBArt : NSObject <WKURLSchemeHandler>
@property(copy) NSArray<NSData *> *images;
@property(copy) NSArray<NSString *> *types;
@property(copy) NSData *(^cover)(NSString *edition);
@end
@implementation SBArt
- (void)webView:(WKWebView *)web startURLSchemeTask:(id<WKURLSchemeTask>)task {
    if ([task.request.URL.host isEqual:@"cover"]) {
        NSData *data=_cover ? _cover(task.request.URL.lastPathComponent) : nil;
        if (!data) {[task didFailWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorFileDoesNotExist userInfo:nil]];return;}
        [task didReceiveResponse:[[NSURLResponse alloc] initWithURL:task.request.URL MIMEType:@"image/jpeg"
            expectedContentLength:data.length textEncodingName:nil]];
        [task didReceiveData:data];
        [task didFinish];
        return;
    }
    NSString *name=task.request.URL.lastPathComponent;
    NSInteger i=name.integerValue;
    if (i<0 || i>=(NSInteger)_images.count ||
        ![task.request.URL.absoluteString isEqual:[NSString stringWithFormat:@"%@://book/%ld",artScheme,(long)i]]) {
        [task didFailWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorFileDoesNotExist userInfo:nil]];
        return;
    }
    [task didReceiveResponse:[[NSURLResponse alloc] initWithURL:task.request.URL MIMEType:_types[i]
        expectedContentLength:_images[i].length textEncodingName:nil]];
    [task didReceiveData:_images[i]];
    [task didFinish];
}
- (void)webView:(WKWebView *)web stopURLSchemeTask:(id<WKURLSchemeTask>)task {}
@end

// Decode dimensions before WebKit sees an image. Never expose a publisher MIME type.
static NSArray *safeArt(NSArray *items, NSData *wire, NSUInteger at, SBArt *art) {
    NSMutableArray *out=[NSMutableArray array],*images=[NSMutableArray array],*types=[NSMutableArray array];
    NSInteger budget=48000000;
    for (NSDictionary *item in items) @autoreleasepool {
        NSUInteger size=[item[@"size"] unsignedIntegerValue];
        if (size>wire.length-at) break;
        // A view of the mapped book. The block keeps that mapping for as long as it is used.
        NSData *data=[[NSData alloc] initWithBytesNoCopy:(char *)wire.bytes+at length:size
            deallocator:^(void *bytes,NSUInteger length){(void)wire;}];
        at+=size;
        if (!size) continue;
        CGImageSourceRef src=CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);
        if (!src) continue;
        NSString *type=(__bridge NSString *)CGImageSourceGetType(src);
        BOOL png=[type isEqual:@"public.png"];
        BOOL supported=(png || [type isEqual:@"public.jpeg"]) && CGImageSourceGetCount(src)==1;
        NSDictionary *props=supported ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src,0,NULL)) : nil;
        CFRelease(src);
        NSInteger w=[props[(__bridge NSString *)kCGImagePropertyPixelWidth] integerValue];
        NSInteger h=[props[(__bridge NSString *)kCGImagePropertyPixelHeight] integerValue];
        if (w<=0 || h<=0 || w>8192 || h>8192 || w*h>16000000 || w*h>budget) continue;
        budget-=w*h;
        [out addObject:@{@"path":item[@"path"],@"src":[NSString stringWithFormat:@"%@://book/%lu",artScheme,images.count],
            @"width":@(w),@"height":@(h)}];
        [images addObject:data];
        [types addObject:png ? @"image/png" : @"image/jpeg"];
    }
    art.types=types;
    art.images=images;
    return out;
}

// A small copy of the cover for the shelf, with its size and its strongest color.
static NSDictionary *shelfCover(NSData *data, NSData **jpeg) {
    CGImageSourceRef src=CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);
    if (!src) return nil;
    CGImageRef image=CGImageSourceCreateThumbnailAtIndex(src,0,(__bridge CFDictionaryRef)@{
        (__bridge id)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (__bridge id)kCGImageSourceCreateThumbnailWithTransform:@YES,
        (__bridge id)kCGImageSourceThumbnailMaxPixelSize:@640});
    CFRelease(src);
    if (!image) return nil;
    size_t w=CGImageGetWidth(image),h=CGImageGetHeight(image);
    NSMutableData *file=[NSMutableData data];
    CGImageDestinationRef to=CGImageDestinationCreateWithData((__bridge CFMutableDataRef)file,CFSTR("public.jpeg"),1,NULL);
    BOOL ok=to!=NULL;
    if (ok) {
        CGImageDestinationAddImage(to,image,(__bridge CFDictionaryRef)@{(__bridge id)kCGImageDestinationLossyCompressionQuality:@.84});
        ok=CGImageDestinationFinalize(to);
        CFRelease(to);
    }
    // Vivid pixels count for more, so paper and black type do not wash it out.
    unsigned char px[24*24*4]={0};
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef small=CGBitmapContextCreate(px,24,24,8,24*4,space,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    double sum[3]={0},all=0;
    if (small) {
        CGContextDrawImage(small,CGRectMake(0,0,24,24),image);
        CGContextRelease(small);
        for (int i=0;i<24*24;i++) {
            double hi=MAX(MAX(px[i*4],px[i*4+1]),px[i*4+2]),lo=MIN(MIN(px[i*4],px[i*4+1]),px[i*4+2]),weight=hi-lo+2;
            for (int k=0;k<3;k++) sum[k]+=px[i*4+k]*weight;
            all+=weight;
        }
    }
    CGImageRelease(image);
    if (!ok || !w || !h || !all) return nil;
    *jpeg=file;
    return @{@"width":@(w),@"height":@(h),@"tint":[NSString stringWithFormat:@"#%02x%02x%02x",
        (int)(sum[0]/all),(int)(sum[1]/all),(int)(sum[2]/all)]};
}

extern int scratch_book_command(const char *,char *,char *,char **);

// Books share their recent models, newest first. Tests never touch preferences.
#ifdef SCRATCH_BOOK_TEST
static NSArray *recentModels;
static NSDictionary *savedChoice;
#endif
static NSArray *loadRecentModels(void) {
#ifdef SCRATCH_BOOK_TEST
    NSArray *rows=recentModels;
    NSDictionary *choice=savedChoice;
#else
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    NSArray *rows=[defaults arrayForKey:@"ScratchReaderRecentModels"];
    NSDictionary *choice=[defaults dictionaryForKey:@"ScratchReaderModelChoice"];
#endif
    // Earlier builds kept one choice. It stays the recipient after an update.
    return rows.count ? rows : choice ? @[choice] : @[];
}
static NSDictionary *modelRoute(id row) {
    if (![row isKindOfClass:NSDictionary.class]) return nil;
    NSMutableDictionary *m=[NSMutableDictionary dictionary];
    for (NSString *key in @[@"provider",@"label",@"model",@"name"]) {
        NSString *value=row[key];
        if (![value isKindOfClass:NSString.class] || !value.length || value.length>256) return nil;
        m[key]=value;
    }
    return m;
}
static void addModel(NSMutableArray *rows,NSDictionary *m) {
    for (NSDictionary *row in rows)
        if ([row[@"provider"] isEqual:m[@"provider"]] && [row[@"model"] isEqual:m[@"model"]]) return;
    if (m) [rows addObject:m];
}
static void rememberModel(NSDictionary *model) {
    NSMutableArray *rows=[NSMutableArray array];
    addModel(rows,modelRoute(model));
    for (id row in loadRecentModels()) if (rows.count<4) addModel(rows,modelRoute(row));
#ifdef SCRATCH_BOOK_TEST
    recentModels=rows;
#else
    [NSUserDefaults.standardUserDefaults setObject:rows forKey:@"ScratchReaderRecentModels"];
#endif
}
// Recent models, then the favorites starred in Agents. The first one is the
// default, so most readers never have to choose. No agent runs to build this.
static NSArray *quickModels(NSString *base) {
    NSMutableArray *rows=[NSMutableArray array];
    for (id row in loadRecentModels()) addModel(rows,modelRoute(row));
    NSString *path=[base stringByAppendingString:@".model-favorites"];
    NSDictionary *info=[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    if (![info.fileType isEqual:NSFileTypeRegular] || info.fileSize>262144) return rows;
    NSData *data=[NSData dataWithContentsOfFile:path];
    id favorites=data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![favorites isKindOfClass:NSArray.class]) return rows;
    NSDictionary *providers=@{@"Codex":@"codex",@"Claude":@"claude",@"OpenCode":@"opencode",@"Gemini":@"gemini"};
    for (id row in favorites) {
        if (rows.count>=10) break;
        if (![row isKindOfClass:NSDictionary.class] || ![row[@"provider"] isKindOfClass:NSString.class]) continue;
        NSMutableDictionary *m=[modelRoute(@{@"provider":providers[row[@"provider"]] ?: @"",@"label":row[@"provider"],
            @"model":row[@"id"] ?: @"",@"name":row[@"name"] ?: @""}) mutableCopy];
        m[@"favorite"]=@YES;
        // One used lately keeps its place, and its star.
        for (NSMutableDictionary *known in rows)
            if ([known[@"provider"] isEqual:m[@"provider"]] && [known[@"model"] isEqual:m[@"model"]]) known[@"favorite"]=@YES;
        addModel(rows,m);
    }
    return rows;
}
extern void *blood_mac_nswindow(uint64_t host);

#pragma clang diagnostic ignored "-Wc23-extensions"
static const unsigned char shell[] = {
#embed "reader.html"
};

static const unsigned char navigationScript[] = {
#embed "navigation.js"
};

static const unsigned char marginScript[] = {
#embed "margin.js"
};

static const unsigned char selectionScript[] = {
#embed "selection.js"
};

static const unsigned char writingScript[] = {
#embed "writing.js"
};

static const unsigned char questionsScript[] = {
#embed "questions.js"
};

static const unsigned char modelsScript[] = {
#embed "models.js"
};

static const unsigned char wordsScript[] = {
#embed "words.js"
};

static const unsigned char indexScript[] = {
#embed "index.js"
};

static const unsigned char contentsScript[] = {
#embed "contents.js"
};

static const unsigned char mapScript[] = {
#embed "map.js"
};

static NSString *workerPath(void) {
#ifdef SCRATCH_BOOK_TEST
    return NSProcessInfo.processInfo.arguments[1];
#else
    return NSBundle.mainBundle.executablePath;
#endif
}

// One request to a model, and one set of passages it asked for.
static const NSUInteger wireLimit=229376;

static BOOL editionID(NSString *s) {
    return [s isKindOfClass:NSString.class] && s.length==64 &&
        [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet].location==NSNotFound;
}

// Per-edition atomic records form the catalog. Keep the directory descriptor
// pinned so a replacing link cannot redirect a save or recovery.
@interface SBStore : NSObject
@property int fd;
@property(copy) NSString *path;
@end

@implementation SBStore
- (instancetype)initWithBase:(NSString *)base {
    if ((self=[super init])) {
        _fd=-1;
        _path=[base stringByAppendingString:@".books"];
        const char *dir=_path.fileSystemRepresentation;
        if (mkdir(dir,0700) && errno!=EEXIST) return nil;
        _fd=open(dir,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
        if (_fd<0) return nil;
    }
    return self;
}
- (void)dealloc { if (_fd>=0) close(_fd); }
- (NSDictionary *)load:(NSString *)key {
    if (!editionID(key)) return nil;
    int f=openat(_fd,key.UTF8String,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK);
    if (f<0) return errno==ENOENT ? @{} : nil;
    struct stat st;
    BOOL valid=!fstat(f,&st) && S_ISREG(st.st_mode) && st.st_size>0 && st.st_size<=8388608;
    NSMutableData *bytes=valid ? [NSMutableData dataWithLength:st.st_size] : nil;
    if (valid) valid=transfer(f,bytes.mutableBytes,bytes.length,NO);
    close(f);
    if (!valid) return nil;
    NSDictionary *row=[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
    if (![row isKindOfClass:NSDictionary.class] || ![row[@"version"] isEqual:@1] ||
        ![row[@"edition"] isEqual:key] || ![row[@"path"] isKindOfClass:NSString.class] ||
        ![row[@"title"] isKindOfClass:NSString.class] || ![row[@"author"] isKindOfClass:NSString.class] ||
        ![row[@"updated"] isKindOfClass:NSNumber.class] || ![row[@"state"] isKindOfClass:NSDictionary.class]) return nil;
    return row;
}
- (BOOL)save:(NSDictionary *)row {
    NSString *key=row[@"edition"];
    if (!editionID(key) || ![NSJSONSerialization isValidJSONObject:row]) return NO;
    NSData *data=[NSJSONSerialization dataWithJSONObject:row options:0 error:nil];
    if (!data.length || data.length>8388608) return NO;
    return [self write:data name:key];
}
// A cover sits beside its record under a name the catalog skips.
- (NSString *)coverName:(NSString *)key { return [key stringByAppendingString:@".cover"]; }
- (BOOL)saveCover:(NSData *)data edition:(NSString *)key {
    return editionID(key) && data.length && data.length<=1048576 && [self write:data name:[self coverName:key]];
}
- (NSData *)cover:(NSString *)key {
    if (!editionID(key)) return nil;
    int f=openat(_fd,[self coverName:key].UTF8String,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK);
    if (f<0) return nil;
    struct stat st;
    BOOL valid=!fstat(f,&st) && S_ISREG(st.st_mode) && st.st_size>0 && st.st_size<=1048576;
    NSMutableData *bytes=valid ? [NSMutableData dataWithLength:st.st_size] : nil;
    if (valid) valid=transfer(f,bytes.mutableBytes,bytes.length,NO);
    close(f);
    return valid ? bytes : nil;
}
- (BOOL)write:(NSData *)data name:(NSString *)key {
    // One writer per edition. A deterministic staging name also lets Forget
    // remove any interrupted write without touching another edition.
    NSString *tmp=[@"." stringByAppendingString:key];
    unlinkat(_fd,tmp.UTF8String,0);
    int f=openat(_fd,tmp.UTF8String,O_CREAT|O_EXCL|O_WRONLY|O_NOFOLLOW|O_CLOEXEC,0600);
    if (f<0) return NO;
    BOOL ok=transfer(f,(void *)data.bytes,data.length,YES) && !fsync(f);
    if (close(f)) ok=NO;
    if (!ok || renameat(_fd,tmp.UTF8String,_fd,key.UTF8String)) {
        unlinkat(_fd,tmp.UTF8String,0);
        return NO;
    }
    return !fsync(_fd);
}
- (NSArray *)recent {
    NSMutableArray *rows=[NSMutableArray array];
    int fd=openat(_fd,".",O_RDONLY|O_DIRECTORY|O_CLOEXEC);
    if (fd<0) return rows;
    DIR *dir=fdopendir(fd);
    if (!dir) {close(fd);return rows;}
    struct dirent *entry;
    while ((entry=readdir(dir))) @autoreleasepool {
        NSString *key=[NSString stringWithUTF8String:entry->d_name];
        if (!editionID(key)) continue;
        NSDictionary *r=[self load:key];
        if (!r.count) {
            [rows addObject:@{@"title":@"Unreadable book record", @"edition":key, @"updated":@0, @"damaged":@YES}];
            continue;
        }
        if ([r[@"hidden"] isEqual:@YES]) continue;
        [rows addObject:@{@"edition":key,@"title":r[@"title"],@"author":r[@"author"],@"updated":r[@"updated"],
            @"progress":r[@"state"][@"progress"] ?: @0, @"chapter":r[@"state"][@"chapter"] ?: @"",
            @"words":[r[@"state"][@"words"] isKindOfClass:NSString.class] ? r[@"state"][@"words"] : @"",
            @"cover":[r[@"cover"] isKindOfClass:NSDictionary.class] ? r[@"cover"] : @{}}];
    }
    closedir(dir);
    [rows sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"updated" ascending:NO]]];
    return rows;
}
@end

extern BOOL scratch_book_event(NSWindow *,int64_t,int64_t);
static NSInteger nextTicket;
@class SBReader;
static NSMutableSet<SBReader *> *readers;
// The app's theme as finished colors, and the ones a book can keep. See epub_look.blood.
static NSDictionary *looks;
@interface SBReader : NSObject <NSWindowDelegate, WKNavigationDelegate, WKScriptMessageHandler>
@property(strong) NSWindow *window;
@property(weak) NSWindow *origin;
@property(strong) WKWebView *web;
@property(strong) SBArt *art;
@property(strong) NSTask *job;
// The helpers at work for this book, by what they were asked: “models”, “ask” or “prepare”.
@property(strong) NSMutableDictionary<NSString *,NSTask *> *helpers;
@property(copy) NSDictionary *model;
@property(copy) NSArray *catalogs;
// The models this book's menu shows. Another window may have pushed one out of the recent ones.
@property(copy) NSArray *offered;
@property(copy) NSString *request,*preparation;
@property(strong) NSFileHandle *answerInput;
#ifdef SCRATCH_BOOK_TEST
@property(copy) NSString *captured;
@property(copy) NSArray *parts;
#endif
@property(strong) SBStore *store;
@property(copy) NSString *base, *file, *edition, *wanted;
@property(copy) NSDictionary *record;
@property(strong) dispatch_queue_t io;
@property BOOL returning, paired;
@property NSRect formerOrigin,formerReader;
@property(strong) id keyMonitor;
@property NSInteger ticket;
@property(copy) NSString *quote, *citation;
@property(copy) NSDictionary *target;
@property BOOL closed, ready, closing, locked;
@property NSUInteger generation;
- (void)open:(NSString *)path expected:(NSString *)expected;
- (void)show:(NSString *)path picker:(BOOL)picker;
@end

@implementation SBReader
- (void)emit:(NSString *)event value:(id)value {
    if (_closed) return;
    [_web callAsyncJavaScript:@"return receive(eventName, payload)" arguments:@{@"eventName":event,@"payload":value ?: NSNull.null}
        inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id result,NSError *error){
            if (error && [event isEqual:@"read"] && !self.closed) [self presentationFailed];
        }];
}
- (void)presentationFailed {
    if (_closed) return;
    _locked=YES;
    [self cancel];
    [self stopQuestion];
    [self stopHelper:@"models"];
    [self stopHelper:@"prepare"];
    if (_window.attachedSheet) return;
    NSAlert *alert=[NSAlert new];
    alert.messageText=@"The reading view stopped.";
    alert.informativeText=@"Reopen the book from Books to return to your last saved place.";
    [alert addButtonWithTitle:@"Close"];
    [alert beginSheetModalForWindow:_window completionHandler:^(NSModalResponse response){[self.window close];}];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)web { [self presentationFailed]; }
- (void)problem:(NSString *)message {
#ifndef SCRATCH_BOOK_TEST
    [_window makeKeyAndOrderFront:nil];
#endif
    [self emit:@"problem" value:@{@"message":message,@"locate":@(editionID(_wanted)),@"canOpen":@(_store!=nil)}];
}
- (void)unpair {
    if (!_paired) return;
    _paired=NO;
    if (_keyMonitor) [NSEvent removeMonitor:_keyMonitor];
    _keyMonitor=nil;
    if (_origin.isVisible) [_origin setFrame:_formerOrigin display:YES];
    if (!_closed) [_window setFrame:_formerReader display:YES];
    [self emit:@"paired" value:@NO];
}
- (void)pair {
    if (_paired) {[self unpair];return;}
    NSRect screen=_window.screen.visibleFrame;
    CGFloat left=MAX(_origin.minSize.width,floor(screen.size.width*.49));
    if (!_origin.isVisible || screen.size.width-left<490 ||
        ((_window.styleMask|_origin.styleMask)&NSWindowStyleMaskFullScreen)) {
        [self emit:@"warning" value:@"Leave full screen and open the note in a wider workspace to read alongside it."];
        return;
    }
    _formerOrigin=_origin.frame;_formerReader=_window.frame;
    [_origin setFrame:NSMakeRect(screen.origin.x,screen.origin.y,left,screen.size.height) display:YES];
    [_window setFrame:NSMakeRect(screen.origin.x+left+8,screen.origin.y,screen.size.width-left-8,screen.size.height) display:YES];
    [_origin orderFront:nil];[_window makeKeyAndOrderFront:nil];
    _paired=YES;
    __weak SBReader *weakSelf=self;
    _keyMonitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *ev){
        SBReader *reader=weakSelf;
        if (reader && ev.keyCode==97 && ev.window==reader.origin && !reader.origin.attachedSheet) {
            [reader.window makeKeyAndOrderFront:nil];
            return nil;
        }
        return ev;
    }];
    [self emit:@"paired" value:@YES];
}
- (void)stopTask:(NSTask *)task {
    if (!task.running) return;
    [task terminate];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        if (task.running) kill(task.processIdentifier,SIGKILL);
    });
}
- (void)cancel {
    ++_generation;
    [self stopTask:_job];
    _job=nil;
}
- (void)choose:(NSString *)expected {
    NSOpenPanel *picker=NSOpenPanel.openPanel;
    picker.allowedContentTypes=@[[UTType typeWithFilenameExtension:@"epub"]];
    picker.prompt=expected.length ? @"Locate" : @"Open";
    [picker beginSheetModalForWindow:_window completionHandler:^(NSModalResponse result) {
        if (result==NSModalResponseOK && !self.closed) [self open:picker.URL.path expected:expected];
    }];
}
- (void)show:(NSString *)path picker:(BOOL)picker {
    _ticket=++nextTicket;
    self.helpers=[NSMutableDictionary dictionary];
    self.io=dispatch_queue_create("scratch.books.io",DISPATCH_QUEUE_SERIAL);
    self.store=[[SBStore alloc] initWithBase:_base];
    NSWindowStyleMask style=NSWindowStyleMaskTitled|NSWindowStyleMaskResizable|NSWindowStyleMaskClosable|
        NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskFullSizeContentView;
    self.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1060,800) styleMask:style backing:NSBackingStoreBuffered defer:NO];
    _window.releasedWhenClosed=NO;
    _window.delegate=self;
    _window.title=@"Books";
    _window.titleVisibility=NSWindowTitleHidden;
    _window.titlebarAppearsTransparent=YES;
    _window.minSize=NSMakeSize(480,360);
    [_window center];
    WKWebViewConfiguration *config=[WKWebViewConfiguration new];
    config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
    self.art=[SBArt new];
    __weak SBStore *shelf=_store;
    _art.cover=^NSData *(NSString *edition){return [shelf cover:edition];};
    [config setURLSchemeHandler:_art forURLScheme:artScheme];
    [config.userContentController addScriptMessageHandler:self name:@"reader"];
    self.web=[[WKWebView alloc] initWithFrame:_window.contentView.bounds configuration:config];
    _web.navigationDelegate=self;
    _web.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    _window.contentView=_web;
    _file=path;
    _wanted=picker ? @"pick" : @"";
    NSString *html=[[NSString alloc] initWithBytes:shell length:sizeof(shell) encoding:NSUTF8StringEncoding];
    html=[html stringByReplacingOccurrencesOfString:@"/* navigation */" withString:[[NSString alloc] initWithBytes:navigationScript length:sizeof(navigationScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* margin */" withString:[[NSString alloc] initWithBytes:marginScript length:sizeof(marginScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* selection */" withString:[[NSString alloc] initWithBytes:selectionScript length:sizeof(selectionScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* writing */" withString:[[NSString alloc] initWithBytes:writingScript length:sizeof(writingScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* questions */" withString:[[NSString alloc] initWithBytes:questionsScript length:sizeof(questionsScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* models */" withString:[[NSString alloc] initWithBytes:modelsScript length:sizeof(modelsScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* words */" withString:[[NSString alloc] initWithBytes:wordsScript length:sizeof(wordsScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* index */" withString:[[NSString alloc] initWithBytes:indexScript length:sizeof(indexScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* contents */" withString:[[NSString alloc] initWithBytes:contentsScript length:sizeof(contentsScript) encoding:NSUTF8StringEncoding]];
    html=[html stringByReplacingOccurrencesOfString:@"/* map */" withString:[[NSString alloc] initWithBytes:mapScript length:sizeof(mapScript) encoding:NSUTF8StringEncoding]];
    [_web loadHTMLString:html baseURL:nil];
#ifndef SCRATCH_BOOK_TEST
    [_window makeKeyAndOrderFront:nil];
#endif
}
- (void)webView:(WKWebView *)web decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))done {
    done(!_ready && [action.request.URL.absoluteString isEqual:@"about:blank"] ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
- (void)home {
    NSUInteger ticket=_generation;
    dispatch_async(_io,^{
        NSArray *items=self.store.recent ?: @[];
        dispatch_async(dispatch_get_main_queue(),^{
            if (ticket==self.generation && !self.edition)
                [self emit:@"home" value:@{@"looks":looks ?: @{},@"items":items}];
        });
    });
}
- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)navigation {
    _ready=YES;
    [self home];
    if (!_store) {[self problem:@"Cannot open the reading library. Check its permissions."];return;}
    if (_citation.length) {
        _wanted=[_citation componentsSeparatedByString:@"/"][1];
        NSDictionary *row=[_store load:_wanted];
        if (row.count) [self open:row[@"path"] expected:_wanted];
        else [self problem:@"Locate the original book to open this citation."];
    } else if ([_wanted isEqual:@"pick"]) {_wanted=nil;[self choose:nil];}
    else if (_file.length) [self open:_file expected:nil];
}
- (void)open:(NSString *)path expected:(NSString *)expected {
    if (_closed || !_store || _edition.length) return;
    [self cancel];
    _wanted=expected;
    NSUInteger ticket=_generation;
    _file=path;
    [self emit:@"loading" value:path.lastPathComponent];
    NSTask *task=[NSTask new];
    task.executableURL=[NSURL fileURLWithPath:workerPath()];
    task.arguments=@[@"--epub-read",path];
    task.environment=@{};
    task.standardInput=NSFileHandle.fileHandleWithNullDevice;
    NSPipe *out=NSPipe.pipe, *err=NSPipe.pipe;
    task.standardOutput=out;
    task.standardError=err;
    dispatch_semaphore_t gone=exitSignal(task);
    if (![task launchAndReturnError:nil]) {[self problem:@"The book worker could not start."];return;}
    _job=task;
    // A deadline must not keep a closed reader and its book alive.
    __weak SBReader *weakSelf=self;
    __weak NSTask *weakTask=task;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        SBReader *reader=weakSelf;
        NSTask *late=weakTask;
        if (late.running && reader.job==late) {[reader cancel];[reader problem:@"Opening timed out. Try again with a smaller book."];}
    });
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            __block NSData *failure;
            dispatch_group_t group=dispatch_group_create();
            dispatch_group_async(group,dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{failure=drainPipe(err,65536);});
            NSData *data=mapPipe(out,67108864);
            dispatch_group_wait(group,DISPATCH_TIME_FOREVER);
            dispatch_semaphore_wait(gone,DISPATCH_TIME_FOREVER);
            // One line of JSON, then the bytes of every image it lists.
            const char *end=task.terminationStatus==0 && data.length ? memchr(data.bytes,'\n',data.length) : NULL;
            NSUInteger text=end ? end-(const char *)data.bytes : 0;
            NSMutableDictionary *doc=end ? [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytesNoCopy:(void *)data.bytes
                length:text freeWhenDone:NO] options:NSJSONReadingMutableContainers error:nil] : nil;
            if (![doc isKindOfClass:NSMutableDictionary.class]) doc=nil;
            // A cancelled load can still finish decoding. Publish its figures
            // only after the main thread accepts this generation and edition.
            SBArt *art=[SBArt new];
            if (doc) doc[@"art"]=safeArt(doc[@"art"],data,text+1,art);
            NSData *jpeg;
            NSDictionary *cover;
            NSUInteger front=doc ? [doc[@"art"] indexOfObjectPassingTest:^BOOL(NSDictionary *a,NSUInteger i,BOOL *stop){
                return [a[@"path"] isEqual:doc[@"cover"]];}] : NSNotFound;
            if (front!=NSNotFound) cover=shelfCover(art.images[front],&jpeg);
            NSString *code=[[[NSString alloc] initWithData:failure encoding:NSUTF8StringEncoding] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            dispatch_async(dispatch_get_main_queue(),^{
                if (self.closed || self.generation!=ticket) return;
                self.job=nil;
                if (!doc) {
                    NSDictionary *errors=@{@"unreadable":@"File unavailable. Locate the original EPUB to continue.",
                        @"protected":@"This book has protected content.",@"fixed-layout":@"Fixed-layout books aren’t supported yet.",
                        @"enhanced-deflate":@"This book uses an unsupported ZIP compression flag.",
                        @"archive-limit":@"Choose an EPUB of 64 MiB or less.",
                        @"document-limit":@"The expanded book is too large to display safely.",
                        @"markup-limit":@"One section is too large to display safely.",
                        @"spine-bytes-limit":@"The expanded book text exceeds the 32 MiB limit.",@"incomplete-text":@"Some sections have no readable content.",
                        @"empty-text":@"This book has no readable text."};
                    [self problem:errors[code ?: @""] ?: @"This book is damaged or uses an unsupported format."];
                    return;
                }
                NSString *key=doc[@"edition"];
                if (!editionID(key)) {[self problem:@"Could not identify this edition."];return;}
                if (expected.length && ![key isEqual:expected]) {
                    [self problem:@"This is a different edition. Open it separately or locate the original file."];return;
                }
                for (SBReader *other in readers.allObjects) {
                    if (other!=self && [other.edition isEqual:key] && [other.base isEqual:self.base]) {
                        if (!other.quote) {
                            [other unpair];
                            other.origin=self.origin;other.ticket=++nextTicket;other.target=nil;
                            scratch_book_event(other.origin,322,other.ticket);
                        }
                        if (self.citation) [other emit:@"citation" value:self.citation];
                        [other.window makeKeyAndOrderFront:nil];[self.window close];return;
                    }
                }
                NSDictionary *prior=[self.store load:key];
                self.locked=!prior;
                self.edition=key;
                self.art.types=art.types;
                self.art.images=art.images;
                NSArray *models=self.offered=quickModels(self.base);
                self.model=modelRoute(models.firstObject) ?: @{};
                NSString *title=[doc[@"title"] length] ? doc[@"title"] : path.lastPathComponent.stringByDeletingPathExtension;
                self.window.title=title;
                self.record=@{@"version":@1,@"title":title,@"author":doc[@"author"],@"edition":key,@"path":path,
                    @"cover":cover ?: @{},@"state":prior[@"state"] ?: @{},@"updated":@(NSDate.date.timeIntervalSince1970)};
                if (jpeg && !self.locked) dispatch_async(self.io,^{[self.store saveCover:jpeg edition:key];});
                [self emit:@"read" value:@{@"doc":doc,@"model":self.model,@"models":models,@"disabled":@([NSUserDefaults.standardUserDefaults boolForKey:@"ScratchReaderAskDisabled"]),@"looks":looks ?: @{},@"citation":self.citation ?: @"",@"defaults":[NSUserDefaults.standardUserDefaults dictionaryForKey:@"ScratchReaderDefaults"] ?: @{},@"title":title,@"state":self.record[@"state"],@"locked":@(self.locked)}];
            });
        }
    });
}
- (BOOL)save:(NSDictionary *)state {
    if (!_edition || _locked || ![state isKindOfClass:NSDictionary.class] || !state[@"anchor"]) return NO;
    NSMutableDictionary *record=[_record mutableCopy];
    record[@"state"]=state;
    record[@"updated"]=@(NSDate.date.timeIntervalSince1970);
    __block BOOL ok;
    dispatch_sync(_io,^{ok=[self.store save:record];});
    if (!ok) { [self emit:@"warning" value:@"Couldn’t save your place. Check available space and try again."];return NO; }
    _record=record;
    return YES;
}

// Catalog requests have no book data. A send has only the chosen route and
// the exact question, history and excerpts already frozen in the reader. Its
// helper can then ask for passages, which the reader finds and sends back, or for leave
// to look up a few words on the web. Preparing
// a book sends its parts after the request, each on its own line, as they are read.
- (void)bridge:(NSDictionary *)request then:(NSArray<NSString *> *)parts {
    NSString *op=request[@"op"];
    BOOL catalog=[op isEqual:@"models"],preparing=[op isEqual:@"prepare"];
    char helper[PATH_MAX],python[PATH_MAX],*search=NULL;
    NSTask *task=[NSTask new];
    NSString *ticket=preparing ? _preparation : _request;
    // A reply or a deadline must not keep a closed reader and its book alive.
    __weak SBReader *weakSelf=self;
    __weak NSTask *weakTask=task;
    __block BOOL replied=NO;
    void (^offer)(NSDictionary *)=^(NSDictionary *group){
        SBReader *reader=weakSelf;
        NSTask *current=weakTask;
        if (!current || !reader || reader.closed || reader.helpers[op]!=current) return;
        reader.catalogs=replied ? [reader.catalogs ?: @[] arrayByAddingObject:group] : @[group];
        replied=YES;
        [reader emit:@"models" value:@{@"group":group}];
    };
    __block NSDictionary *last=nil;
    void (^heard)(NSDictionary *)=^(NSDictionary *reply){
        SBReader *reader=weakSelf;
        NSTask *current=weakTask;
        if (catalog) {if ([reply[@"catalog"] isKindOfClass:NSDictionary.class]) offer(reply[@"catalog"]);return;}
        if (!current || !reader || reader.closed || reader.helpers[op]!=current) return;
        if (preparing) {
            if ([reply[@"summary"] isKindOfClass:NSString.class] && [reply[@"part"] isKindOfClass:NSString.class])
                [reader emit:@"summary" value:@{@"id":ticket,@"part":reply[@"part"],@"text":reply[@"summary"]}];
            else last=reply;
            return;
        }
        if (![ticket isEqual:reader.request]) return;
        if ([reply[@"text"] isKindOfClass:NSString.class])
            [reader emit:@"part" value:@{@"id":ticket,@"text":reply[@"text"],@"reset":@([reply[@"reset"] isEqual:@YES])}];
        else if ([reply[@"search"] isKindOfClass:NSString.class])
            [reader emit:@"search" value:@{@"id":ticket,@"query":reply[@"search"]}];
        else if ([reply[@"recall"] isKindOfClass:NSString.class])
            [reader emit:@"recall" value:@{@"id":ticket,@"query":reply[@"recall"]}];
        else if ([reply[@"web"] isKindOfClass:NSString.class])
            [reader emit:@"web" value:@{@"id":ticket,@"query":reply[@"web"]}];
        else if (reply[@"pages"])
            [reader emit:@"pages" value:@{@"id":ticket,@"pages":reply[@"pages"]}];
        else last=reply;
    };
    void (^finish)(NSDictionary *)=^(NSDictionary *reply){
        SBReader *reader=weakSelf;
        NSTask *current=weakTask;
        if (!current || !reader || reader.closed || reader.helpers[op]!=current) return;
        if (preparing) {
            reader.helpers[op]=nil;
            [reader emit:@"prepared" value:@{@"id":ticket,@"error":reply[@"response"] ? @"" : reply[@"error"] ?: @"unavailable"}];
        } else if (catalog) {
            reader.helpers[op]=nil;
            if (!replied) reader.catalogs=@[];
            [reader emit:@"models" value:@{@"done":@YES}];
        } else {
            if (![ticket isEqual:reader.request]) return;
            if (reply[@"error"]) {
                [reader stopQuestion];
                [reader emit:@"answer" value:@{@"id":ticket,@"error":reply[@"error"]}];
            } else [reader answer:ticket result:reply[@"response"]];
        }
    };
    _helpers[op]=task;
    if (!scratch_book_command(workerPath().fileSystemRepresentation,helper,python,&search)) {finish(nil);return;}
    NSString *path=[NSString stringWithUTF8String:helper];
    task.executableURL=[NSURL fileURLWithPath:*python ? [NSString stringWithUTF8String:python] : path];
    task.arguments=*python ? @[@"-I",@"-B",path,@"--book"] : @[@"--book"];
    NSMutableDictionary *env=[NSProcessInfo.processInfo.environment mutableCopy];
    for (NSString *key in env.allKeys)
        if ([key hasPrefix:@"SCRATCH_"] || [key hasPrefix:@"PYTHON"] || [key hasPrefix:@"DYLD_"]) [env removeObjectForKey:key];
    env[@"PATH"]=[NSString stringWithUTF8String:search];
    free(search);
#ifdef SCRATCH_BOOK_TEST
    NSString *fixtures=NSProcessInfo.processInfo.arguments[2];
    env=[@{@"HOME":fixtures,@"PATH":[fixtures stringByAppendingPathComponent:@"bin"]} mutableCopy];
#endif
    task.environment=env;
    task.currentDirectoryURL=[NSURL fileURLWithPath:@"/"];
    NSPipe *in=NSPipe.pipe,*out=NSPipe.pipe;
    task.standardInput=in; task.standardOutput=out; task.standardError=NSFileHandle.fileHandleWithNullDevice;
    fcntl(in.fileHandleForWriting.fileDescriptor,F_SETNOSIGPIPE,1);
    NSData *input=[NSJSONSerialization dataWithJSONObject:request options:0 error:nil];
    dispatch_semaphore_t gone=exitSignal(task);
    if (!input || ![task launchAndReturnError:nil]) {finish(nil);return;}
    if (!catalog && !preparing) _answerInput=in.fileHandleForWriting;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSMutableData *line=[input mutableCopy];
        [line appendBytes:"\n" length:1];
        [in.fileHandleForWriting writeData:line error:nil];
        if (catalog) [in.fileHandleForWriting closeFile];
        // The pipe holds little, so this waits for the helper. It must not hold up what comes back.
        if (preparing) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            for (NSString *part in parts)
                if (![in.fileHandleForWriting writeData:[[part stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding] error:nil]) break;
        });
        readLines(out,^(NSDictionary *reply){dispatch_async(dispatch_get_main_queue(),^{heard(reply);});});
        dispatch_semaphore_wait(gone,DISPATCH_TIME_FOREVER);
        BOOL clean=!task.terminationStatus;
        dispatch_async(dispatch_get_main_queue(),^{finish(clean ? last : nil);});
    });
    // The helper ends a silent or endless answer itself. This catches a stuck helper.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(catalog ? 25 : preparing ? 7200 : 630)*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        SBReader *reader=weakSelf;
        NSTask *late=weakTask;
        if (late && reader.helpers[op]==late) {[reader stopTask:late];finish(nil);}
    });
}
- (void)loadModels {
    if (_helpers[@"models"] || _locked || !_edition || [NSUserDefaults.standardUserDefaults boolForKey:@"ScratchReaderAskDisabled"]) return;
    [self bridge:@{@"op":@"models"} then:nil];
}
- (void)stopHelper:(NSString *)op {
    [self stopTask:_helpers[op]];
    _helpers[op]=nil;
}
// The whole book leaves, in parts, only once the record that it was sent is saved.
- (void)prepare:(NSDictionary *)value {
    if (![value isKindOfClass:NSDictionary.class] || _helpers[@"prepare"]) return;
    NSString *run=value[@"id"],*book=value[@"book"];
    if (![run isKindOfClass:NSString.class]) return;
    NSArray *parts=value[@"parts"];
    NSUInteger good=0;
    for (NSString *part in [parts isKindOfClass:NSArray.class] ? parts : @[])
        good+=[part isKindOfClass:NSString.class] && [part lengthOfBytesUsingEncoding:NSUTF8StringEncoding]<=4*wireLimit;
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"ScratchReaderAskDisabled"] || !_model.count ||
        ![value[@"model"] isEqual:_model] || _locked || !_edition || ![book isKindOfClass:NSString.class] ||
        !good || good!=parts.count) {
        [self emit:@"prepared" value:@{@"id":run,@"error":@"unavailable"}];return;
    }
    if (![self save:value[@"state"]]) {[self emit:@"prepared" value:@{@"id":run,@"error":@"save"}];return;}
    _preparation=run;
    rememberModel(_model);
#ifdef SCRATCH_BOOK_TEST
    self.parts=parts;
#else
    [self bridge:@{@"op":@"prepare",@"provider":_model[@"provider"],@"model":_model[@"model"],@"book":book,@"parts":@(good)} then:parts];
#endif
}
- (void)selectModel:(NSDictionary *)choice {
    if (![choice isKindOfClass:NSDictionary.class] || _locked || _request) return;
    for (NSDictionary *group in _catalogs) {
        if (![choice[@"provider"] isEqual:group[@"provider"]]) continue;
        for (NSDictionary *row in group[@"models"]) {
            if (![choice[@"model"] isEqual:row[@"id"]]) continue;
            [self chooseModel:@{@"provider":group[@"provider"],@"label":group[@"label"],@"model":row[@"id"],@"name":row[@"name"]}];
            return;
        }
    }
    // Recent and favorite models work before the agents have answered.
    for (NSDictionary *row in [_offered ?: @[] arrayByAddingObjectsFromArray:quickModels(_base)])
        if ([choice[@"provider"] isEqual:row[@"provider"]] && [choice[@"model"] isEqual:row[@"model"]]) {
            [self chooseModel:modelRoute(row)];return;
        }
}
- (void)offer:(NSDictionary *)model {
    NSMutableArray *rows=[NSMutableArray arrayWithArray:_offered ?: @[]];
    addModel(rows,model);
    self.offered=rows;
}
- (void)chooseModel:(NSDictionary *)model {
    self.model=model;
    [self offer:model];
    rememberModel(model);
    [self emit:@"model" value:model];
    // Other open books keep the recipient they show. Only an empty one is filled.
    for (SBReader *r in readers)
        if (r!=self && r.edition && !r.locked && !r.model.count) {r.model=model;[r offer:model];[r emit:@"model" value:model];}
}
- (void)stopQuestion {
    _request=nil;
    [self stopHelper:@"ask"];
    _answerInput=nil;
}
// Passages leave only for the question that asked, after the record of them is saved.
- (void)found:(NSDictionary *)value {
    if (![value isKindOfClass:NSDictionary.class] || !_request || ![value[@"id"] isEqual:_request]) return;
    NSString *wire=value[@"wire"],*ticket=_request;
    if (![wire isKindOfClass:NSString.class] || [wire lengthOfBytesUsingEncoding:NSUTF8StringEncoding]>wireLimit) return;
    if (![self save:value[@"state"]]) {
        [self stopQuestion];[self emit:@"answer" value:@{@"id":ticket,@"error":@"unavailable"}];return;
    }
#ifdef SCRATCH_BOOK_TEST
    self.captured=wire;
#endif
    NSFileHandle *input=_answerInput;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        [input writeData:[[wire stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding] error:nil];
    });
}
- (void)answer:(NSString *)ticket result:(id)result {
    if (_closed || ![ticket isEqual:_request]) return;
    [self stopQuestion];
    [self emit:@"answer" value:@{@"id":ticket,@"response":result ?: NSNull.null}];
}
- (void)ask:(NSDictionary *)value {
    if (![value isKindOfClass:NSDictionary.class]) return;
    NSString *ticket=value[@"id"], *wire=value[@"wire"];
    if (![ticket isKindOfClass:NSString.class] || ![wire isKindOfClass:NSString.class]) return;
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"ScratchReaderAskDisabled"] || !_model.count ||
        ![value[@"model"] isEqual:_model] || _locked || !_edition || _request || !ticket.length ||
        !wire.length || [wire lengthOfBytesUsingEncoding:NSUTF8StringEncoding]>wireLimit) {
        [self emit:@"answer" value:@{@"id":ticket,@"error":@"unavailable"}];return;
    }
    _request=ticket;
    rememberModel(_model);
    if (![self save:value[@"state"]]) {
        _request=nil;[self emit:@"answer" value:@{@"id":ticket,@"error":@"save"}];return;
    }
#ifdef SCRATCH_BOOK_TEST
    self.captured=wire;
#else
    [self bridge:@{@"op":@"ask",@"provider":_model[@"provider"],@"model":_model[@"model"],@"wire":wire} then:nil];
#endif
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)msg {
    if (_closed || !msg.frameInfo.mainFrame || ![msg.body isKindOfClass:NSDictionary.class]) return;
    NSString *op=msg.body[@"op"];
    id value=msg.body[@"value"];
    if ([op isEqual:@"models"]) [self loadModels];
    else if ([op isEqual:@"selectModel"]) [self selectModel:value];
    else if ([op isEqual:@"disable"]) {
        [NSUserDefaults.standardUserDefaults setBool:[value boolValue] forKey:@"ScratchReaderAskDisabled"];
        for (SBReader *r in readers) {
            if ([value boolValue]) {[r stopQuestion];[r stopHelper:@"models"];[r stopHelper:@"prepare"];}
            [r emit:@"disabled" value:value];
        }
    } else if ([op isEqual:@"forget"] && !_locked && _edition) {
        [self stopQuestion];
        [self stopHelper:@"prepare"];
        __block BOOL ok;
        dispatch_sync(_io,^{
            NSString *tmp=[@"." stringByAppendingString:self.edition];
            ok=unlinkat(self.store.fd,tmp.UTF8String,0)==0 || errno==ENOENT;
            if (ok) ok=unlinkat(self.store.fd,[self.store coverName:self.edition].UTF8String,0)==0 || errno==ENOENT;
            if (ok) ok=unlinkat(self.store.fd,self.edition.UTF8String,0)==0 || errno==ENOENT;
            if (ok) fsync(self.store.fd);
        });
        if (ok) {_locked=YES;[_window close];}
        else [self emit:@"warning" value:@"Couldn’t remove the book data."];
    } else if ([op isEqual:@"ask"]) [self ask:value];
    else if ([op isEqual:@"found"]) [self found:value];
    else if ([op isEqual:@"stop"]) [self stopQuestion];
    else if ([op isEqual:@"prepare"]) [self prepare:value];
    else if ([op isEqual:@"stopPreparing"]) [self stopHelper:@"prepare"];
    else if ([op isEqual:@"target"]) {
        if (!_quote) scratch_book_event(_origin,322,_ticket);
    } else if ([op isEqual:@"pair"]) [self pair];
    else if ([op isEqual:@"switch"]) [_origin makeKeyAndOrderFront:nil];
    else if ([op isEqual:@"browse"] && [value isKindOfClass:NSString.class]) {
        // A page that an answer cites. Nothing else opens from here.
        NSURL *url=[NSURL URLWithString:value];
        if (url.host.length && !url.user && !url.password && [@[@"http",@"https"] containsObject:url.scheme.lowercaseString]) {
#ifdef SCRATCH_BOOK_TEST
            self.captured=url.absoluteString;
#else
            [NSWorkspace.sharedWorkspace openURL:url];
#endif
        }
    }
    else if ([op isEqual:@"copy"] && [value isKindOfClass:NSString.class]) {
        [NSPasteboard.generalPasteboard clearContents];
        [NSPasteboard.generalPasteboard setString:value forType:NSPasteboardTypeString];
    } else if ([op isEqual:@"quote"] && !_quote && _target && !_locked && _edition) {
        if (![self save:value[@"state"]]) {
            [self emit:@"target" value:@{@"name":_target[@"name"] ?: @"",@"status":@9}];return;
        }
        NSDictionary *q=@{@"token":_target[@"token"],@"text":value[@"text"],@"label":value[@"label"],
            @"link":[NSString stringWithFormat:@"book/%@/%@",_edition,value[@"id"]]};
        _quote=[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:q options:0 error:nil] encoding:NSUTF8StringEncoding];
        if (!scratch_book_event(_origin,323,_ticket)) {
            [self emit:@"target" value:@{@"name":@"",@"status":@9}];
            _quote=nil;[self emit:@"warning" value:@"The destination closed. Copy with source instead."];
        }
    } else if ([op isEqual:@"defaults"] && [value isKindOfClass:NSDictionary.class])
        [NSUserDefaults.standardUserDefaults setObject:value forKey:@"ScratchReaderDefaults"];
    else if ([op isEqual:@"pick"]) [self choose:nil];
    else if ([op isEqual:@"recent"] && editionID(value)) {
        NSDictionary *r=[_store load:value];
        if (r.count) [self open:r[@"path"] expected:value];
        else [self problem:@"This record is damaged or from a newer Scratch. Its data has been preserved."];
    } else if ([op isEqual:@"locate"]) [self choose:_wanted];
    else if ([op isEqual:@"cancel"]) {[self cancel];[self home];}
    else if ([op isEqual:@"lock"]) _locked=YES;
    else if ([op isEqual:@"save"] && _edition && !_locked && [value isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *row=[_record mutableCopy];
        row[@"state"]=value;
        row[@"updated"]=@(NSDate.date.timeIntervalSince1970);
        dispatch_async(_io,^{
            BOOL ok=[self.store save:row];
            dispatch_async(dispatch_get_main_queue(),^{
                if (self.closed) return;
                if (ok) self.record=row;
                [self emit:@"saved" value:@(ok)];
            });
        });
    }
    else if ([op isEqual:@"close"]) {_returning=YES;[_window performClose:nil];}
    else if ([op isEqual:@"drag"] && NSApp.currentEvent.type==NSEventTypeLeftMouseDown) [_window performWindowDragWithEvent:NSApp.currentEvent];
}
- (BOOL)windowShouldClose:(NSWindow *)window {
    if (_closing) return NO;
    if (!_edition || _locked) return YES;
    _closing=YES;
    [_web evaluateJavaScript:@"flush()" completionHandler:^(id value,NSError *error){
        self.closing=NO;
        if (!error && (value==NSNull.null||[self save:value])) [self.window close];
        else {
            NSAlert *alert=[NSAlert new];
            alert.messageText=@"Your latest changes could not be saved.";
            [alert addButtonWithTitle:@"Keep Reading"];
            [alert addButtonWithTitle:@"Close Without Saving"];
            [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response){
                if (response==NSAlertSecondButtonReturn) [self.window close];
            }];
        }
    }];
    return NO;
}
- (void)windowWillClose:(NSNotification *)note {
    [self stopQuestion];
    [self stopHelper:@"models"];
    [self stopHelper:@"prepare"];
    _closed=YES;
    [self unpair];
    if (_returning && _origin.isVisible) [_origin makeKeyAndOrderFront:nil];
    [self cancel];
    [_web.configuration.userContentController removeScriptMessageHandlerForName:@"reader"];
    _web.navigationDelegate=nil;
    _art.images=nil;
    [readers removeObject:self];
}
@end

@interface SBBookDrop : NSView
@property(copy) NSString *base;
@end
@implementation SBBookDrop
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (NSURL *)book:(id<NSDraggingInfo>)info {
    NSArray *files=[info.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    NSURL *url=files.count==1 ? files.firstObject : nil;
    return url.isFileURL && !url.host.length && [url.pathExtension.lowercaseString isEqual:@"epub"] ? url : nil;
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info {
    return [self book:info] ? NSDragOperationCopy : NSDragOperationNone;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)info {
    NSURL *url=[self book:info];
    if (!url) return NO;
    SBReader *reader=[SBReader new];
    reader.base=_base;reader.origin=self.window;
    [readers addObject:reader];
    [reader show:url.path picker:NO];
    return YES;
}
@end

uint64_t scratch_books(uint64_t host,uint64_t base,uint64_t action,uint64_t arg,uint64_t ticket) {
    if (![NSProcessInfo.processInfo.environment[@"SCRATCH_EPUB"] isEqual:@"1"]) return 0;
    if (action==4) {
        for (SBReader *r in readers.allObjects) {
            if (r.edition && !r.locked) {
                __block BOOL done=NO;
                [r.web evaluateJavaScript:@"flush()" completionHandler:^(id state, NSError *err){
                    if (!err && !r.closed) [r save:state];
                    done=YES;
                }];
                NSDate *end=[NSDate dateWithTimeIntervalSinceNow:1];
                while (!done && end.timeIntervalSinceNow>0)
                    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
            }
            [r.window close];
        }
        return 1;
    }
    if (!host || !base) return 0;
    if (action==10) {
        NSString *json=(__bridge NSString *)(void *)arg;
        looks=[NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        for (SBReader *r in readers) if (r.ready) [r emit:@"looks" value:looks ?: @{}];
        return 1;
    }
    if (action>=5 && action!=8) {
        for (SBReader *r in readers) {
            if (r.ticket!=ticket || r.origin!=(__bridge NSWindow *)blood_mac_nswindow(host)) continue;
            if (action==6) return (uint64_t)(__bridge void *)r.quote;
            if (action!=5) r.quote=nil;
            NSString *json=(__bridge NSString *)(void *)arg;
            r.target=[NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            [r emit:@"target" value:@{@"name":r.target[@"name"] ?: @"",@"status":@(action)}];
            return 1;
        }
        return 0;
    }
    if (!readers) readers=[NSMutableSet set];
    if (!action) {
        NSWindow *window=(__bridge NSWindow *)blood_mac_nswindow(host);
        SBBookDrop *drop=[[SBBookDrop alloc] initWithFrame:window.contentView.bounds];
        drop.base=(__bridge NSString *)(void *)base;
        drop.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
        [drop registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
        [window.contentView addSubview:drop];
        NSArray *args=NSProcessInfo.processInfo.arguments;
        static BOOL launched;
        if (!launched && args.count==4 && [args[1] isEqual:@"--blood-ui"] && [args[2] isEqual:@"--book"]) {
            launched=YES;
            NSString *path=args[3];
            if (![path isAbsolutePath]) path=[NSFileManager.defaultManager.currentDirectoryPath stringByAppendingPathComponent:path];
            dispatch_async(dispatch_get_main_queue(),^{
                if (!window.isVisible) return;
                SBReader *r=[SBReader new];
                r.origin=window;r.base=drop.base;
                [readers addObject:r];[r show:path picker:NO];
            });
        }
        return 1;
    }
    SBReader *r=[SBReader new];
    r.base=(__bridge NSString *)(void *)base;
    if (action==8) {
        r.citation=(__bridge NSString *)(void *)arg;
        NSString *edition=[r.citation componentsSeparatedByString:@"/"][1];
        for (SBReader *open in readers) if ([open.edition isEqual:edition] && [open.base isEqual:r.base]) {
            [open.window makeKeyAndOrderFront:nil];
            [open emit:@"citation" value:r.citation];
            return 1;
        }
    }
    r.origin=(__bridge NSWindow *)blood_mac_nswindow(host);
    [readers addObject:r];
    [r show:action==3 ? (__bridge NSString *)(void *)arg : nil picker:action==1];
    return 1;
}
