#import <Cocoa/Cocoa.h>

// Only Scratch-generated markup is accepted here. Traverse the local tree
// directly so printing and rich copy never launch a browser or fetch URLs.
static NSColor *ink(unsigned rgb) {
    return [NSColor colorWithSRGBRed:(rgb>>16)/255.0 green:((rgb>>8)&255)/255.0
                                blue:(rgb&255)/255.0 alpha:1];
}

static void appendText(NSMutableAttributedString *text, NSString *s, NSDictionary *attrs) {
    if (s.length) [text appendAttributedString:[[NSAttributedString alloc] initWithString:s attributes:attrs]];
}

static void insertFigure(NSMutableAttributedString *text, NSImage *image, NSDictionary *attrs, CGFloat width) {
    if (!image || image.size.width<=0 || image.size.height<=0) return;
    CGFloat scale=MIN(1,MIN(width/image.size.width,540/image.size.height));
    NSTextAttachment *attachment=[NSTextAttachment new];
    attachment.image=image;
    attachment.bounds=NSMakeRect(0,0,image.size.width*scale,image.size.height*scale);
    NSMutableAttributedString *piece=[[NSAttributedString attributedStringWithAttachment:attachment] mutableCopy];
    [piece addAttributes:attrs range:NSMakeRange(0,piece.length)];
    [text appendAttributedString:piece];
}

static void inlineContent(NSArray<NSString *> *images, NSXMLNode *node, NSMutableAttributedString *text, NSDictionary *attrs, CGFloat width) {
    if (node.kind==NSXMLTextKind) {appendText(text,node.stringValue,attrs);return;}
    if (node.kind!=NSXMLElementKind) return;
    NSXMLElement *element=(NSXMLElement *)node;
    NSString *name=node.name;
    NSMutableDictionary *style=[attrs mutableCopy];
    NSFont *font=style[NSFontAttributeName];
    if ([name isEqual:@"strong"] || [name isEqual:@"em"]) {
        NSFontTraitMask trait=[name isEqual:@"em"] ? NSItalicFontMask : NSBoldFontMask;
        style[NSFontAttributeName]=[[NSFontManager sharedFontManager] convertFont:font toHaveTrait:trait] ?: font;
    } else if ([name isEqual:@"s"]) style[NSStrikethroughStyleAttributeName]=@1;
    else if ([name isEqual:@"mark"]) style[NSBackgroundColorAttributeName]=ink(0xf8e8ef);
    else if ([name isEqual:@"code"]) {
        style[NSFontAttributeName]=[NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
        style[NSBackgroundColorAttributeName]=ink(0xf8e8ef);
    } else if ([name isEqual:@"a"]) {
        NSString *url=[element attributeForName:@"href"].stringValue;
        style[NSForegroundColorAttributeName]=ink(0x126970);
        style[NSUnderlineStyleAttributeName]=@1;
        if (url.length) style[NSLinkAttributeName]=url;
    } else if ([name isEqual:@"br"]) {appendText(text,@"\u2028",style);return;}
    else if ([name isEqual:@"img"]) {
        NSUInteger index=[element attributeForName:@"src"].stringValue.integerValue;
        if (index>=images.count) return;
        NSString *src=images[index];
        NSRange comma=[src rangeOfString:@","];
        if (comma.location!=NSNotFound && [src hasPrefix:@"data:image/"]) {
            NSData *bytes=[[NSData alloc] initWithBase64EncodedString:[src substringFromIndex:NSMaxRange(comma)] options:0];
            NSBitmapImageRep *bitmap=bytes ? [NSBitmapImageRep imageRepWithData:bytes] : nil;
            if (bitmap && bitmap.pixelsWide>0 && bitmap.pixelsHigh>0 &&
                bitmap.pixelsWide<=40000000/bitmap.pixelsHigh) {
                NSImage *image=[[NSImage alloc] initWithSize:NSMakeSize(bitmap.pixelsWide,bitmap.pixelsHigh)];
                [image addRepresentation:bitmap];
                insertFigure(text,image,attrs,width);
                return;
            }
        }
        appendText(text,[element attributeForName:@"alt"].stringValue ?: @"Image",attrs);
        return;
    } else if ([name isEqual:@"span"] && [[element attributeForName:@"class"].stringValue isEqual:@"track"]) {
        NSXMLElement *bar=[element elementsForName:@"span"].firstObject;
        NSArray *fields=[[bar attributeForName:@"style"].stringValue componentsSeparatedByString:@";"];
        if (fields.count!=3) return;
        double start=[[fields[0] componentsSeparatedByString:@":"].lastObject doubleValue]/100;
        double length=[[fields[1] componentsSeparatedByString:@":"].lastObject doubleValue]/100;
        NSColor *fill=ink([fields[2] hasSuffix:@"126970"]?0x126970:0xa41d65);
        NSImage *image=[NSImage imageWithSize:NSMakeSize(MAX(1,width-16),8) flipped:NO drawingHandler:^BOOL(NSRect rect) {
            [ink(0xf8e8ef) setFill];
            [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:4 yRadius:4] fill];
            rect.origin.x+=start*rect.size.width;
            rect.size.width*=length;
            [fill setFill];
            if (length>0) [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:4 yRadius:4] fill];
            return YES;
        }];
        insertFigure(text,image,attrs,width);
        return;
    }
    for (NSXMLNode *child in node.children) inlineContent(images,child,text,style,width);
}

static NSDictionary *face(CGFloat size, NSFontWeight weight, unsigned color, NSMutableParagraphStyle *para) {
    return @{NSFontAttributeName:[NSFont systemFontOfSize:size weight:weight],
             NSForegroundColorAttributeName:ink(color),NSParagraphStyleAttributeName:para};
}

static void tableContent(NSArray<NSString *> *images, NSXMLElement *node, NSMutableAttributedString *text, CGFloat width) {
    NSArray<NSXMLElement *> *rows=[node elementsForName:@"tr"];
    NSInteger columns=rows.firstObject.childCount;
    if (!columns) return;
    NSTextTable *table=[NSTextTable new];
    table.numberOfColumns=columns;
    table.layoutAlgorithm=NSTextTableFixedLayoutAlgorithm;
    table.collapsesBorders=YES;
    [table setValue:100 type:NSTextBlockPercentageValueType forDimension:NSTextBlockWidth];
    NSInteger row=0;
    for (NSXMLElement *tr in rows) {
        NSInteger col=0;
        for (NSXMLElement *cell in tr.children) {
            NSTextTableBlock *block=[[NSTextTableBlock alloc] initWithTable:table startingRow:row rowSpan:1 startingColumn:col columnSpan:1];
            [block setWidth:5 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockPadding];
            [block setWidth:0.5 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockBorder];
            [block setBorderColor:ink(0xe1cbd7)];
            if (!row) block.backgroundColor=ink(0xf8e8ef);
            NSMutableParagraphStyle *para=[NSMutableParagraphStyle new];
            para.textBlocks=@[block];
            NSString *align=[cell attributeForName:@"style"].stringValue;
            if ([align hasSuffix:@"right"]) para.alignment=NSTextAlignmentRight;
            if ([align hasSuffix:@"center"]) para.alignment=NSTextAlignmentCenter;
            NSDictionary *attrs=face(12,row ? NSFontWeightRegular : NSFontWeightSemibold,row ? 0x28142d : 0x126970,para);
            inlineContent(images,cell,text,attrs,width/columns);
            appendText(text,@"\n",attrs);
            col++;
        }
        row++;
    }
}

// A bitmap can be tens of MB. Keep it out of the XML parser's attribute
// buffer, using the fixed image tag emitted by mx_image. Literal text can
// never match the prefix because the writer escapes angle brackets.
static NSString *printMarkup(NSString *body, NSMutableArray<NSString *> *images) {
    NSMutableString *xml=[NSMutableString stringWithString:@"<main>"];
    NSString *prefix=@"<img src=\"";
    NSUInteger cursor=0;
    while (cursor<body.length) {
        NSRange tag=[body rangeOfString:prefix options:NSLiteralSearch range:NSMakeRange(cursor,body.length-cursor)];
        if (tag.location==NSNotFound) break;
        NSUInteger from=NSMaxRange(tag);
        NSRange end=[body rangeOfString:@"\"" options:NSLiteralSearch range:NSMakeRange(from,body.length-from)];
        if (end.location==NSNotFound) return nil;
        [xml appendString:[body substringWithRange:NSMakeRange(cursor,from-cursor)]];
        [xml appendFormat:@"%lu",(unsigned long)images.count];
        [images addObject:[body substringWithRange:NSMakeRange(from,end.location-from)]];
        cursor=end.location;
    }
    [xml appendString:[body substringFromIndex:cursor]];
    [xml appendString:@"</main>"];
    return xml;
}

static NSTextStorage *document(NSString *body, CGFloat width) {
    NSMutableArray<NSString *> *images=[NSMutableArray array];
    NSString *xml=printMarkup(body,images);
    if (!xml) return nil;
    NSXMLDocument *tree=[[NSXMLDocument alloc] initWithXMLString:xml options:NSXMLNodeLoadExternalEntitiesNever|NSXMLNodePreserveWhitespace error:nil];
    if (!tree) return nil;
    NSTextStorage *text=[NSTextStorage new];
    BOOL belowTable=NO;
    for (NSXMLElement *node in tree.rootElement.children) {
        NSString *name=node.name;
        if ([name isEqual:@"table"]) {tableContent(images,node,text,width);belowTable=YES;continue;}
        NSMutableParagraphStyle *para=[NSMutableParagraphStyle new];
        para.lineSpacing=3;
        para.paragraphSpacing=8;
        BOOL heading=[name hasPrefix:@"h"] && ![name isEqual:@"hr"];
        BOOL quote=[name isEqual:@"blockquote"];
        if (heading) para.paragraphSpacingBefore=text.length ? 14 : 0;
        if (belowTable) para.paragraphSpacingBefore=MAX(para.paragraphSpacingBefore,12);
        belowTable=NO;
        if (quote) {para.firstLineHeadIndent=14;para.headIndent=14;}
        NSXMLNode *level=[node attributeForName:@"data-level"];
        if (level) {
            para.firstLineHeadIndent=level.stringValue.integerValue*16;
            para.headIndent=para.firstLineHeadIndent+18;
            para.paragraphSpacing=4;
        }
        // TextKit treats one table cell as an indivisible object. A long
        // listing must flow through ordinary line fragments across pages.
        if ([name isEqual:@"pre"] && (node.stringValue.length>600 ||
            [node.stringValue componentsSeparatedByString:@"\n"].count>18)) {
            para.firstLineHeadIndent=10;
            para.headIndent=10;
            para.tailIndent=-10;
        } else if ([name isEqual:@"pre"]) {
            NSTextTable *table=[NSTextTable new];
            table.numberOfColumns=1;
            [table setValue:100 type:NSTextBlockPercentageValueType forDimension:NSTextBlockWidth];
            NSTextTableBlock *plate=[[NSTextTableBlock alloc] initWithTable:table startingRow:0 rowSpan:1 startingColumn:0 columnSpan:1];
            [plate setWidth:10 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockPadding];
            plate.backgroundColor=ink(0xf8e8ef);
            para.paragraphSpacing=0;
            para.textBlocks=@[plate];
            belowTable=YES;
        }
        CGFloat size=heading ? ([name isEqual:@"h1"] ? 25 : [name isEqual:@"h2"] ? 18 : 15) : 13;
        NSMutableDictionary *attrs=[face(size,heading ? NSFontWeightBold : NSFontWeightRegular,quote ? 0x126970 : 0x28142d,para) mutableCopy];
        if ([name isEqual:@"pre"]) {
            attrs[NSFontAttributeName]=[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
            attrs[NSBackgroundColorAttributeName]=ink(0xf8e8ef);
        }
        if ([name isEqual:@"hr"]) appendText(text,@"──────────",attrs);
        else if ([name isEqual:@"pre"]) appendText(text,[node.stringValue stringByReplacingOccurrencesOfString:@"\n" withString:@"\u2028"],attrs);
        else inlineContent(images,node,text,attrs,width);
        appendText(text,@"\n",attrs);
    }
    return text;
}

static void drawPage(NSLayoutManager *layout, NSRange glyphs, NSSize size, NSString *name, NSUInteger page) {
    [ink(0xfffcf8) setFill];
    NSRectFill(NSMakeRect(0,0,size.width,size.height));
    NSDictionary *caption=face(11,NSFontWeightSemibold,0xa41d65,[NSMutableParagraphStyle new]);
    [name drawInRect:NSMakeRect(48,32,size.width-96,18) withAttributes:caption];
    [ink(0xe1cbd7) setFill];
    NSRectFill(NSMakeRect(48,55,size.width-96,1));
    [layout drawBackgroundForGlyphRange:glyphs atPoint:NSMakePoint(48,76)];
    [layout drawGlyphsForGlyphRange:glyphs atPoint:NSMakePoint(48,76)];
    if (page) [[NSString stringWithFormat:@"%02lu",(unsigned long)page] drawAtPoint:NSMakePoint(size.width-66,size.height-38) withAttributes:caption];
}

static BOOL shareDocument(NSString *kind, NSString *title, NSString *body, NSString *html, NSString *path, NSPasteboard *board) {
    BOOL pdf=[kind isEqual:@"pdf"];
    CGFloat width=pdf ? 516 : 608;
    NSTextStorage *text=document(body,width);
    if (!text.length) return NO;
    if ([kind isEqual:@"rich"]) {
        NSMutableAttributedString *fallback=[text mutableCopy];
        [[fallback mutableString] replaceOccurrencesOfString:@"\uFFFC" withString:@"" options:0 range:NSMakeRange(0,fallback.length)];
        NSData *rtf=[fallback RTFFromRange:NSMakeRange(0,fallback.length) documentAttributes:@{}];
        NSPasteboardItem *item=[NSPasteboardItem new];
        if (![item setString:fallback.string forType:NSPasteboardTypeString] || ![item setString:html forType:NSPasteboardTypeHTML]) return NO;
        if (rtf) [item setData:rtf forType:NSPasteboardTypeRTF];
        [board clearContents];
        return [board writeObjects:@[item]];
    }
    NSLayoutManager *layout=[NSLayoutManager new];
    [text addLayoutManager:layout];
    NSUInteger total=layout.numberOfGlyphs;
    if (!total) return NO;
    if (!pdf) {
        NSTextContainer *box=[[NSTextContainer alloc] initWithSize:NSMakeSize(width,8192)];
        box.lineFragmentPadding=0;
        [layout addTextContainer:box];
        NSRange range=[layout glyphRangeForTextContainer:box];
        if (NSMaxRange(range)<total) return NO;
        NSSize size=NSMakeSize(width+96,ceil(NSMaxY([layout usedRectForTextContainer:box]))+120);
        NSBitmapImageRep *bitmap=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:size.width*2 pixelsHigh:size.height*2 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        if (!bitmap) return NO;
        CGContextRef ctx=[NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap].CGContext;
        [NSGraphicsContext saveGraphicsState];
        @try {
            CGContextTranslateCTM(ctx,0,size.height*2);
            CGContextScaleCTM(ctx,2,-2);
            NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:ctx flipped:YES];
            drawPage(layout,range,size,title,0);
        } @finally { [NSGraphicsContext restoreGraphicsState]; }
        NSData *png=[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if (!png.length) return NO;
        [board clearContents];
        return [board setData:png forType:NSPasteboardTypePNG];
    }
    NSMutableData *data=[NSMutableData data];
    CGRect paper=CGRectMake(0,0,612,792);
    CGDataConsumerRef sink=CGDataConsumerCreateWithCFData((__bridge CFMutableDataRef)data);
    if (!sink) return NO;
    CGContextRef ctx=CGPDFContextCreate(sink,&paper,NULL);
    CGDataConsumerRelease(sink);
    if (!ctx) return NO;
    NSUInteger last=0,page=0;
    @try {
        while (last<total && page<512) {
            @autoreleasepool {
                NSTextContainer *box=[[NSTextContainer alloc] initWithSize:NSMakeSize(width,660)];
                box.lineFragmentPadding=0;
                [layout addTextContainer:box];
                NSRange range=[layout glyphRangeForTextContainer:box];
                if (NSMaxRange(range)<=last) break;
                last=NSMaxRange(range);
                CGPDFContextBeginPage(ctx,NULL);
                [NSGraphicsContext saveGraphicsState];
                @try {
                    CGContextTranslateCTM(ctx,0,792);
                    CGContextScaleCTM(ctx,1,-1);
                    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:ctx flipped:YES];
                    drawPage(layout,range,paper.size,title,++page);
                } @finally {
                    [NSGraphicsContext restoreGraphicsState];
                    CGPDFContextEndPage(ctx);
                }
            }
        }
    } @finally {CGPDFContextClose(ctx);CGContextRelease(ctx);}
    return last==total && data.length && [data writeToFile:path options:NSDataWritingAtomic error:nil];
}

uint64_t scratch_markdown_share(uint64_t kind,uint64_t title,uint64_t body,uint64_t html,uint64_t path,uint64_t board) {
    @autoreleasepool {
        @try {
            return shareDocument((__bridge NSString *)(void *)kind,(__bridge NSString *)(void *)title,
                (__bridge NSString *)(void *)body,(__bridge NSString *)(void *)html,
                (__bridge NSString *)(void *)path,(__bridge NSPasteboard *)(void *)board);
        } @catch (NSException *exception) {return 0;}
    }
}
