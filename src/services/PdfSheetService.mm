#import "PdfSheetService.h"

#import <AppKit/AppKit.h>

@interface YWDSheetView : NSView
@property (nonatomic, copy) NSString* sheetTitle;
@property (nonatomic, copy) NSString* sheetSubtitle;
@property (nonatomic) NSInteger wordCount;
@end

@implementation YWDSheetView

- (void)drawRect:(NSRect)dirtyRect {
    [[NSColor whiteColor] setFill];
    NSRectFill(self.bounds);

    NSDictionary* titleAttrs = @{
        NSFontAttributeName: [NSFont boldSystemFontOfSize:22],
        NSForegroundColorAttributeName: [NSColor blackColor],
    };
    NSDictionary* subAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:12],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:0.35 alpha:1.0],
    };
    NSDictionary* numAttrs = @{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:14 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:0.25 alpha:1.0],
    };
    NSDictionary* footAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:10],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:0.5 alpha:1.0],
    };
    NSDictionary* infoAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:13],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:0.2 alpha:1.0],
    };

    [self.sheetTitle ?: @"汉字探险 · 听写纸"
        drawAtPoint:NSMakePoint(50, 790)
     withAttributes:titleAttrs];
    [self.sheetSubtitle ?: @""
        drawAtPoint:NSMakePoint(50, 762)
     withAttributes:subAttrs];
    [@"姓名：____________    班级：____________    课时：____________"
        drawAtPoint:NSMakePoint(50, 734)
     withAttributes:infoAttrs];
    [@"每行写一个词语 · 请用正上方视角拍照"
        drawAtPoint:NSMakePoint(50, 708)
     withAttributes:subAttrs];

    const NSInteger rows = MIN(MAX(self.wordCount, 1), 15);
    for (NSInteger i = 0; i < rows; ++i) {
        const CGFloat y = 674 - i * 41;
        NSString* num = [NSString stringWithFormat:@"%ld", (long)(i + 1)];
        [num drawAtPoint:NSMakePoint(50, y - 18) withAttributes:numAttrs];

        NSBezierPath* path = [NSBezierPath bezierPath];
        [path moveToPoint:NSMakePoint(85, y - 10)];
        [path lineToPoint:NSMakePoint(545, y - 10)];
        [[NSColor colorWithWhite:0.72 alpha:1.0] setStroke];
        [path setLineWidth:0.8];
        [path stroke];
    }

    [@"汉字探险 · 四年级上册 · 方块探险者"
        drawAtPoint:NSMakePoint(50, 36)
     withAttributes:footAttrs];
}

@end

@implementation PdfSheetService

- (nullable NSString*)generateSheetForTitle:(NSString*)title
                                   subtitle:(NSString*)subtitle
                                  wordCount:(NSInteger)wordCount
                                toDirectory:(NSString*)directory
                                      error:(NSError**)error {
    [[NSFileManager defaultManager] createDirectoryAtPath:directory
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    YWDSheetView* view = [[YWDSheetView alloc] initWithFrame:NSMakeRect(0, 0, 595, 842)];
    view.sheetTitle = title.length ? title : @"汉字探险 · 听写纸";
    view.sheetSubtitle = subtitle ?: @"";
    view.wordCount = wordCount;

    NSData* pdf = [view dataWithPDFInsideRect:view.bounds];
    if (!pdf) {
        if (error) {
            *error = [NSError errorWithDomain:@"YWDPrint"
                                         code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"生成 PDF 失败"}];
        }
        return nil;
    }

    NSString* name = [NSString stringWithFormat:@"听写纸-%@.pdf",
                                                [[NSUUID UUID] UUIDString]];
    NSString* path = [directory stringByAppendingPathComponent:name];
    if (![pdf writeToFile:path atomically:YES]) {
        if (error) {
            *error = [NSError errorWithDomain:@"YWDPrint"
                                         code:2
                                     userInfo:@{NSLocalizedDescriptionKey: @"写入 PDF 失败"}];
        }
        return nil;
    }
    return path;
}

@end
