#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
NSString *AgentMDRenderRapidMarkdown(NSString *source, NSURL *file, NSURL *resources,
                                    NSInteger theme, NSInteger direction, NSUInteger generation);
NSString *AgentMDRenderMarkdownFragment(NSString *source, NSURL *file, NSURL *resources);
NS_ASSUME_NONNULL_END
