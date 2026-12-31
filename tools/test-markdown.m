// Exercises the macOS print bridge without the user's clipboard or library.
#import <PDFKit/PDFKit.h>
#import "../src/macos/markdown.m"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSPasteboard *board=[NSPasteboard pasteboardWithUniqueName];
        NSString *path=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        @try {
            NSMutableArray *assets=[NSMutableArray array];
            NSString *large=[@"A" stringByPaddingToLength:12000000 withString:@"A" startingAtIndex:0];
            NSString *fragment=[NSString stringWithFormat:@"<img src=\"data:image/png;base64,%@\" alt=\"Photo\" />",large];
            NSString *xml=printMarkup(fragment,assets);
            assert(xml.length<80 && assets.count==1 && [assets[0] length]>12000000);
            NSString *body=@"<h1>Étude</h1><p>Three <strong>prints</strong>.</p>"
                "<table><tr><th>Film</th><th>Keepers</th></tr><tr><td>Gold</td>"
                "<td style=\"text-align:right\">12</td></tr></table><blockquote>Bring a roll.</blockquote>";
            assert(shareDocument(@"rich",@"Lab",body,body,@"",board));
            assert([[board stringForType:NSPasteboardTypeHTML] isEqual:body]);
            assert([[board stringForType:NSPasteboardTypeString] containsString:@"Three prints."]);
            assert([board dataForType:NSPasteboardTypeRTF].length);
            assert(shareDocument(@"image",@"Lab",body,body,@"",board));
            NSBitmapImageRep *png=[NSBitmapImageRep imageRepWithData:[board dataForType:NSPasteboardTypePNG]];
            assert(png.pixelsWide==1408 && png.pixelsHigh>240);
            NSMutableString *longBody=[body mutableCopy];
            for (NSInteger i=0;i<130;i++) [longBody appendFormat:@"<p>Observation %03ld.</p>",(long)i];
            [longBody appendString:@"<pre>"];
            for (NSInteger i=0;i<130;i++) [longBody appendFormat:@"line %03ld\n",(long)i];
            [longBody appendString:@"</pre>"];
            assert(shareDocument(@"pdf",@"Lab",longBody,@"",path,nil));
            PDFDocument *pdf=[[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]];
            assert(pdf.pageCount>1);
            NSString *all=pdf.string;
            assert([all containsString:@"Étude"] && [all containsString:@"Gold"]);
            NSUInteger start=0;
            for (NSInteger i=0;i<130;i++) {
                assert(([all containsString:[NSString stringWithFormat:@"line %03ld",(long)i]]));
                NSString *needle=[NSString stringWithFormat:@"Observation %03ld.",(long)i];
                NSRange row=[all rangeOfString:needle];
                assert(row.location!=NSNotFound && row.location>=start);
                start=NSMaxRange(row);
                assert([all rangeOfString:needle options:NSBackwardsSearch].location==row.location);
            }
        } @finally {
            [board releaseGlobally];
            [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        }
    }
    return 0;
}
