#import "WordBookLoader.h"

#include <unordered_map>

namespace {

std::string toStd(NSString* s) {
    if (s == nil) return {};
    const char* utf8 = [s UTF8String];
    return utf8 ? std::string(utf8) : std::string();
}

NSString* toNS(const std::string& s) {
    return [NSString stringWithUTF8String:s.c_str()] ?: @"";
}

WordMeta parseMeta(NSDictionary* dict) {
    WordMeta meta;
    meta.word = toStd(dict[@"word"]);
    meta.difficulty = toStd(dict[@"difficulty"]);
    meta.risk = toStd(dict[@"risk"]);
    meta.analysis = toStd(dict[@"analysis"]);
    meta.explanation = toStd(dict[@"explanation"]);
    id types = dict[@"error_types"];
    if ([types isKindOfClass:[NSArray class]]) {
        for (id t in (NSArray*)types) {
            if ([t isKindOfClass:[NSString class]]) {
                meta.errorTypes.push_back(toStd((NSString*)t));
            }
        }
    }
    return meta;
}

}  // namespace

@implementation WordBookLoader

+ (BOOL)loadBook:(WordBook&)book dataDir:(NSString*)dataDir error:(NSError**)error {
    if (dataDir.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"YWDData"
                                         code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"数据目录为空"}];
        }
        return NO;
    }

    NSString* basePath = [dataDir stringByAppendingPathComponent:@"小学语文词语表.json"];
    NSString* metaPath = [dataDir stringByAppendingPathComponent:@"小学语文词语表_易错频次分析.json"];

    NSData* baseData = [NSData dataWithContentsOfFile:basePath options:0 error:error];
    if (!baseData) return NO;
    id baseRoot = [NSJSONSerialization JSONObjectWithData:baseData options:0 error:error];
    if (![baseRoot isKindOfClass:[NSDictionary class]]) {
        if (error) {
            *error = [NSError errorWithDomain:@"YWDData"
                                         code:2
                                     userInfo:@{NSLocalizedDescriptionKey: @"主词语表不是 JSON 对象"}];
        }
        return NO;
    }

    std::unordered_map<std::string, WordMeta> metaMap;
    NSString* grade;
    NSData* metaData = [NSData dataWithContentsOfFile:metaPath options:0 error:nil];
    if (metaData) {
        id metaRoot = [NSJSONSerialization JSONObjectWithData:metaData options:0 error:nil];
        if ([metaRoot isKindOfClass:[NSDictionary class]]) {
            grade = ((NSDictionary*)metaRoot)[@"grade"];
            NSArray* units = ((NSDictionary*)metaRoot)[@"units"];
            if ([units isKindOfClass:[NSArray class]]) {
                for (NSDictionary* unit in units) {
                    NSArray* sections = unit[@"sections"];
                    if (![sections isKindOfClass:[NSArray class]]) continue;
                    for (NSDictionary* section in sections) {
                        NSArray* words = section[@"words"];
                        if (![words isKindOfClass:[NSArray class]]) continue;
                        for (id w in words) {
                            if (![w isKindOfClass:[NSDictionary class]]) continue;
                            WordMeta meta = parseMeta((NSDictionary*)w);
                            if (!meta.word.empty()) {
                                metaMap[meta.word] = meta;
                            }
                        }
                    }
                }
            }
        }
    }

    WordBook out;
    out.title = toStd(((NSDictionary*)baseRoot)[@"title"]);
    out.grade = toStd(grade);

    NSArray* units = ((NSDictionary*)baseRoot)[@"units"];
    if (![units isKindOfClass:[NSArray class]]) {
        if (error) {
            *error = [NSError errorWithDomain:@"YWDData"
                                         code:3
                                     userInfo:@{NSLocalizedDescriptionKey: @"主词语表缺少 units"}];
        }
        return NO;
    }

    for (NSDictionary* unitDict in units) {
        if (![unitDict isKindOfClass:[NSDictionary class]]) continue;
        Unit unit;
        unit.unit = [unitDict[@"unit"] intValue];
        unit.name = toStd(unitDict[@"unit_name"]);

        NSArray* sections = unitDict[@"sections"];
        if ([sections isKindOfClass:[NSArray class]]) {
            for (NSDictionary* sectionDict in sections) {
                if (![sectionDict isKindOfClass:[NSDictionary class]]) continue;
                Section section;
                section.label = toStd(sectionDict[@"label"]);
                section.title = toStd(sectionDict[@"title"]);
                section.type = toStd(sectionDict[@"type"]);
                id lessonNo = sectionDict[@"lesson_num"] ?: sectionDict[@"lesson_no"];
                section.lessonNo = [lessonNo intValue];

                NSArray* words = sectionDict[@"words"];
                if ([words isKindOfClass:[NSArray class]]) {
                    for (id w in words) {
                        std::string word;
                        if ([w isKindOfClass:[NSString class]]) {
                            word = toStd((NSString*)w);
                        } else if ([w isKindOfClass:[NSDictionary class]]) {
                            word = toStd(((NSDictionary*)w)[@"word"]);
                        }
                        if (word.empty()) continue;
                        section.words.push_back(word);
                        auto it = metaMap.find(word);
                        if (it != metaMap.end()) {
                            section.metas.push_back(it->second);
                        } else {
                            WordMeta meta;
                            meta.word = word;
                            section.metas.push_back(meta);
                        }
                    }
                }
                unit.sections.push_back(std::move(section));
            }
        }
        out.units.push_back(std::move(unit));
    }

    book = std::move(out);
    return YES;
}

@end
