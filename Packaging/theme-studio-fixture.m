#define main AgentMDInternalMain
#import "NativeFallback/main.m"
#undef main

int main(int argc, const char *argv[]) {
 @autoreleasepool {
    NSString *sample=@"# Release notes\n\nKeep the project focused on the first release. See the [release checklist](#table) and confirm the rollout date.\n\n## What changed\n\nThe draft now includes **owner assignments**, a short summary, and a `release_status` field.\n\n---\n\n## Callouts\n\n> [!CODEX]\n> Could you make the opening clearer?\n>\n> Lead with the decision. Put the background in the next paragraph so readers can find the action quickly.\n\n> [!NOTE]\n> Share the final checklist with the team before the release.\n\n> [!WARNING]\n> Check the release date before sending this to customers.\n\n## Source examples\n\n```json\n{\n  \"status\": \"ready\",\n  \"reviewers\": 3\n}\n```\n\n## Release checklist\n\n| Step | Owner |\n| --- | --- |\n| Review the draft | Alex |\n| Publish release notes | Sam |\n\n- [x] Check the screenshots\n- [ ] Send the release notes";
    AgentMarkDelegate *renderer=[AgentMarkDelegate new];
    renderer.renderMarkdown=sample;
    NSString *resources=argc>1 ? [NSString stringWithUTF8String:argv[1]] : @"Assets";
    renderer.renderResources=[NSURL fileURLWithPath:resources isDirectory:YES];
    renderer.modernNavigation=YES;
    NSMutableArray *results=[NSMutableArray array];
    for(NSInteger n=0;n<21;n++){
     renderer.themeMode=n;
     renderer.darkMode=[@[@1,@3,@4,@10,@14,@17,@19,@20] containsObject:@(n)];
     NSMutableArray *views=[NSMutableArray array];
     for(NSNumber *mode in @[@2,@1,@0]){
      renderer.mode=mode.integerValue;
      NSString *html=[renderer previewDocument:[renderer previewHTMLForMode:renderer.mode] mode:renderer.mode generation:1];
      [views addObject:html];
     }
     [results addObject:views];
    }
    NSData *data=[NSJSONSerialization dataWithJSONObject:results options:0 error:nil];
    fwrite(data.bytes,1,data.length,stdout);
 }
}
