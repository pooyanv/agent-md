#define main AgentMDApplicationMain
#import "../NativeFallback/main.m"
#undef main
static NSUInteger checks;
static void pump(double duration){NSDate *end=[NSDate dateWithTimeIntervalSinceNow:duration];while(end.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];}
static void check(BOOL condition,NSString *message){checks++;if(!condition){fprintf(stderr,"FAIL: %s\n",message.UTF8String);exit(1);}}
static id js(AgentMarkDelegate *app,NSString *script){__block BOOL done=NO;__block id value;__block NSError *failure;NSData *encoded=[NSJSONSerialization dataWithJSONObject:@[script] options:0 error:nil];NSString *json=[[NSString alloc]initWithData:encoded encoding:NSUTF8StringEncoding];NSString *scoped=[NSString stringWithFormat:@"(()=>eval(%@[0]))()",json];[app.preview evaluateJavaScript:scoped completionHandler:^(id result,NSError *error){value=result;failure=error;done=YES;}];NSDate *end=[NSDate dateWithTimeIntervalSinceNow:8];while(!done&&end.timeIntervalSinceNow>0)pump(.01);check(done&&!failure,[NSString stringWithFormat:@"JavaScript: %@, %@",failure,script]);return value;}
static void snapshot(AgentMarkDelegate *app,NSString *path){
    __block BOOL done=NO;__block NSError *failure;
    [app.preview takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image,NSError *error){failure=error;NSBitmapImageRep *bitmap=image?[[NSBitmapImageRep alloc]initWithData:image.TIFFRepresentation]:nil;[[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES];done=YES;}];
    for(int i=0;i<100&&!done;i++)pump(.05);check(done&&!failure,@"Canvas snapshot captured");
}
static void load(AgentMarkDelegate *app,NSString *text){[NSObject cancelPreviousPerformRequestsWithTarget:app];app.editor.string=text;pump(.25);[NSObject cancelPreviousPerformRequestsWithTarget:app];[app updatePreview];for(int i=0;i<80;i++){pump(.05);if([js(app,[NSString stringWithFormat:@"Boolean(document.querySelector('.canvas-node')) && document.readyState==='complete' && document.body.dataset.previewGeneration==='%lu'",(unsigned long)app.previewGeneration]) boolValue])return;}check(NO,@"Canvas loaded");}

static void doubleClickShape(AgentMarkDelegate *app) {
    NSDictionary *center=js(app,@"(()=>{const rect=document.querySelector('[data-node=A] .canvas-shape').getBoundingClientRect();return {x:rect.x+rect.width/2,y:rect.y+rect.height/2};})()");
    NSPoint point=NSMakePoint([center[@"x"] doubleValue],[center[@"y"] doubleValue]);
    if (!app.preview.isFlipped) point.y=NSHeight(app.preview.bounds)-point.y;
    point=[app.preview convertPoint:point toView:nil];
    for (NSInteger click=1;click<=2;click++) {
        // Send the sequence to WebKit even if the test window is in the background.
        for (NSNumber *type in @[@(NSEventTypeLeftMouseDown),@(NSEventTypeLeftMouseUp)]) {
            NSEvent *event=[NSEvent mouseEventWithType:type.unsignedIntegerValue location:point modifierFlags:0
                timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:app.window.windowNumber
                context:nil eventNumber:click clickCount:click pressure:type.unsignedIntegerValue==NSEventTypeLeftMouseDown?1:0];
            if (event.type==NSEventTypeLeftMouseDown) [app.preview mouseDown:event];
            else [app.preview mouseUp:event];
            pump(.03);
        }
    }
}

int main(int argc,const char **argv){@autoreleasepool{
    NSApplication *application=NSApplication.sharedApplication;application.activationPolicy=NSApplicationActivationPolicyRegular;
    AgentMarkDelegate *app=[AgentMarkDelegate new];app.window=[[AgentMDWindow alloc]initWithContentRect:NSMakeRect(0,0,1260,850) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];app.window.releasedWhenClosed=NO;app.window.title=@"Agent MD advanced canvas tests";app.slashRange=NSMakeRange(NSNotFound,0);[app buildMenu];[app buildContent];[app.window makeKeyAndOrderFront:nil];[application activateIgnoringOtherApps:YES];[app applyWorkspaceMode];
    NSString *source=@"```mermaid\nflowchart LR\n A[Start] --> |Yes| B[Review]\n B --> |No| C[Done]\n%% agentmd-layout {\"A\":{\"x\":120,\"y\":100,\"w\":100,\"h\":70},\"B\":{\"x\":400,\"y\":100,\"w\":100,\"h\":70},\"C\":{\"x\":400,\"y\":300,\"w\":100,\"h\":70}}\n```\n";
    pump(.8);[app.window makeFirstResponder:app.editor];pump(.3);load(app,source);pump(.6);[app.window makeFirstResponder:app.preview];
    doubleClickShape(app);
    check([js(app,@"document.activeElement?.matches('.canvas-inline-label') && document.activeElement.value==='Start'") boolValue],@"Native double-click opens and focuses text editing on an unselected shape");
    js(app,@"document.activeElement.value='New shape text';document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true,cancelable:true}));true");pump(.25);
    check([app.editor.string containsString:@"A[\"New shape text\"]"],@"Shape text edits update the Mermaid source");
    doubleClickShape(app);
    check([js(app,@"document.activeElement?.matches('.canvas-inline-label') && document.activeElement.value==='New shape text'") boolValue],@"Double-click also opens text editing on a selected shape");
    js(app,@"document.activeElement.value='Discard this';document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));true");
    check([app.editor.string containsString:@"A[\"New shape text\"]"],@"Escape cancels a shape text edit");
    load(app,source);
    js(app,@"window.canvasTestErrors=[];window.addEventListener('error',e=>canvasTestErrors.push(e.message));window.board=()=>document.querySelector('.mermaid-diagram');window.model=()=>agentMDCanvasParse(document.querySelector('.diagram-editor').value);window.point=(x,y)=>new DOMPoint(x,y).matrixTransform(board().querySelector('svg').getScreenCTM());window.canvasPointer=(target,type,x,y,extra={})=>{const p=point(x,y);board().setPointerCapture=()=>{};target.dispatchEvent(new PointerEvent(type,{bubbles:true,cancelable:true,pointerId:42,clientX:p.x,clientY:p.y,...extra}));};window.selectNode=id=>{const n=model().nodes.find(n=>n.id===id);canvasPointer(board().querySelector('[data-node='+id+']'),'pointerdown',n.x,n.y);canvasPointer(board(),'pointerup',n.x,n.y);};window.selectEdge=i=>{const path=board().querySelector('[data-edge=\"'+i+'\"] path'),p=path.getPointAtLength(path.getTotalLength()/2);canvasPointer(path,'pointerdown',p.x,p.y);canvasPointer(board(),'pointerup',p.x,p.y);};window.setting=(name,value)=>{const input=document.querySelector('[aria-label=\"'+name+'\"]');input.checked=value;input.dispatchEvent(new Event('change',{bubbles:true}));};true");
    js(app,@"canvasPointer(board().querySelector('svg'),'pointerdown',40,40);canvasPointer(board(),'pointermove',480,365);canvasPointer(board(),'pointerup',480,365);true");
    check([js(app,@"document.querySelectorAll('.canvas-node.selected').length===3 && document.querySelectorAll('[data-edge].selected').length===2") boolValue],@"A marquee selects shapes and connecting lines");
    check([app.editor.string isEqual:source],@"Marquee selection does not rewrite the file");
    js(app,@"const n=model().nodes[0];window.beforeGroup=model().nodes.map(n=>({id:n.id,x:n.x,y:n.y}));canvasPointer(board().querySelector('[data-node=A]'),'pointerdown',n.x,n.y);canvasPointer(board(),'pointermove',n.x+35,n.y+24);canvasPointer(board(),'pointerup',n.x+35,n.y+24);true");pump(.25);
    check([js(app,@"model().nodes.every(n=>{const p=beforeGroup.find(p=>p.id===n.id);return Math.abs(n.x-p.x-35)<1&&Math.abs(n.y-p.y-24)<1})") boolValue],@"Dragging a marquee selection moves all selected shapes");
    js(app,@"board().dispatchEvent(new KeyboardEvent('keydown',{key:'Delete',bubbles:true}));true");pump(.2);
    check([js(app,@"model().nodes.length===0&&model().edges.length===0") boolValue],@"Delete removes the entire selected group");
    js(app,@"board().dispatchEvent(new KeyboardEvent('keydown',{key:'z',metaKey:true,bubbles:true}));true");pump(.2);
    check([js(app,@"model().nodes.length===3&&model().edges.length===2") boolValue],@"Undo restores a group deletion as one action");
    js(app,@"board().dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true}));selectNode('A');const picker=document.querySelector('[aria-label=\"Add shape\"]');picker.value='circle';picker.dispatchEvent(new Event('change',{bubbles:true}));true");pump(.2);
    check([js(app,@"model().nodes.length===3&&model().nodes[0].shape==='circle'&&model().nodes[0].label==='Start'&&Boolean(document.querySelector('[data-node=A] ellipse'))") boolValue],@"A shape choice converts the selected shape and preserves its text and links");
    js(app,@"document.querySelector('[aria-label=\"Change shape or connector\"]').click();document.querySelector('.canvas-shape-palette [data-shape=triangle]').click();const size=document.querySelector('.canvas-context-toolbar:not([hidden]) [aria-label=\"Font size\"]');size.value=24;size.dispatchEvent(new Event('change',{bubbles:true}));true");pump(.2);
    check([js(app,@"model().nodes[0].shape==='triangle'&&model().nodes[0].fontSize===24&&getComputedStyle(document.querySelector('[data-node=A] .canvas-node-label')).fontSize==='24px'") boolValue],@"The floating shape menu converts a shape and changes its font size");
    js(app,@"selectEdge(0);const size=document.querySelector('.canvas-context-toolbar:not([hidden]) [aria-label=\"Font size\"]');size.value=19;size.dispatchEvent(new Event('change',{bubbles:true}));document.querySelector('.canvas-context-toolbar:not([hidden]) .canvas-color').click();document.querySelector('.canvas-palette [data-color=\"#4e5ba6\"]').click();setting('Auto color Yes/No lines',true);true");pump(.2);
    check([js(app,@"getComputedStyle(document.querySelector('[data-edge=\"0\"] .canvas-edge')).stroke==='rgb(0, 166, 147)'&&getComputedStyle(document.querySelector('[data-edge=\"1\"] .canvas-edge')).stroke==='rgb(215, 52, 52)'") boolValue],@"The Yes/No option colors decision lines green and red");
    check([js(app,@"getComputedStyle(document.querySelector('[data-edge=\"0\"] .canvas-edge-label')).fontSize==='19px'") boolValue],@"Line labels support their own font size");
    js(app,@"setting('Auto color Yes/No lines',false);true");
    check([js(app,@"getComputedStyle(document.querySelector('[data-edge=\"0\"] .canvas-edge')).stroke==='rgb(78, 91, 166)'") boolValue],@"Turning automatic colors off restores the manual line color");
    js(app,@"setting('Auto color Yes/No lines',true);setting('Right-angle lines only',true);selectEdge(0);true");
    check([js(app,@"[...document.querySelectorAll('.canvas-edge')].every(p=>!p.getAttribute('d').includes(' C '))&&document.querySelectorAll('.canvas-segment-handle').length>0") boolValue],@"Right-angle lines expose blue segment handles");
    check([js(app,@"!document.querySelector('[aria-label=\"Connector path\"]')&&[...document.querySelectorAll('[data-node=A] .canvas-port')].length===4") boolValue],@"Right-angle routing uses a single canvas toggle and four visible attachment points per shape");
    check([js(app,@"window.dot=(id,x,y)=>{const node=board().querySelector('[data-node='+id+']'),port=node.querySelector('[data-side-x=\"'+x+'\"][data-side-y=\"'+y+'\"]');return new DOMPoint(+port.getAttribute('cx'),+port.getAttribute('cy')).matrixTransform(node.transform.baseVal.getItem(0).matrix);};window.endAt=(i,end,p)=>{const path=board().querySelector('[data-edge=\"'+i+'\"] .canvas-edge'),q=path.getPointAtLength(end?path.getTotalLength():0);return Math.hypot(p.x-q.x,p.y-q.y)<.1;};endAt(0,false,dot('A',1,0))&&endAt(0,true,dot('B',-1,0))&&endAt(1,false,dot('B',0,1))&&endAt(1,true,dot('C',0,-1))") boolValue],@"All connectors meet their visible dots, including a triangle's side dot");
    NSString *beforeToolbarMove=app.editor.string;
    check([js(app,@"const grip=document.querySelector('.canvas-toolbar-grip'),bar=grip.parentElement,oldTop=bar.offsetTop,rect=grip.getBoundingClientRect();bar.setPointerCapture=()=>{};const event=(type,delta)=>new PointerEvent(type,{bubbles:true,pointerId:91,clientX:rect.x+8,clientY:rect.y+8+delta});grip.dispatchEvent(event('pointerdown',0));bar.dispatchEvent(event('pointermove',120));bar.dispatchEvent(event('lostpointercapture',120));window.movedTop=bar.offsetTop;document.querySelector('[aria-label=\"Zoom in\"]').click();document.querySelector('[aria-label=\"Zoom out\"]').click();movedTop>=oldTop+100&&bar.offsetTop===movedTop") boolValue],@"Dragging the toolbar grip moves it and the position survives a canvas redraw");
    check([app.editor.string isEqual:beforeToolbarMove],@"Toolbar movement does not change the document");
    check([js(app,@"const source='flowchart LR\\n A --> B\\n%% agentmd-connectors '+JSON.stringify([{from:'A',to:'B',route:'orthogonal'}]);const migrated=agentMDCanvasParse(source),off=agentMDCanvasParse(source+'\\n%% agentmd-settings '+JSON.stringify({orthogonal:false}));migrated.settings.orthogonal===true&&migrated.edges[0].route===undefined&&off.settings.orthogonal===false") boolValue],@"Legacy per-line right-angle layouts migrate to the canvas setting unless explicitly switched off");
    js(app,@"const handle=document.querySelector('.canvas-segment-handle'),x=Number(handle.getAttribute('x'))+8,y=Number(handle.getAttribute('y'))+3;window.oldPath=document.querySelector('[data-edge=\"0\"] .canvas-edge').getAttribute('d');canvasPointer(handle,'pointerdown',x,y);canvasPointer(board(),'pointermove',x+(handle.dataset.horizontal==='true'?0:48),y+(handle.dataset.horizontal==='true'?48:0));canvasPointer(board(),'pointerup',x,y);true");pump(.2);
    check([js(app,@"model().edges[0].bends?.length>0&&document.querySelector('[data-edge=\"0\"] .canvas-edge').getAttribute('d')!==oldPath") boolValue],@"Dragging a segment handle changes and saves the line route");
    js(app,@"selectEdge(0);const label=document.querySelector('[data-edge=\"0\"] .canvas-edge-label'),path=document.querySelector('[data-edge=\"0\"] .canvas-edge'),end=path.getPointAtLength(path.getTotalLength()*.85);canvasPointer(label,'pointerdown',Number(label.getAttribute('x')),Number(label.getAttribute('y'))+8);canvasPointer(board(),'pointermove',end.x,end.y);canvasPointer(board(),'pointerup',end.x,end.y);true");pump(.2);
    check([js(app,@"model().edges[0].labelT>.6") boolValue],@"Labels can move along right-angle lines");
    js(app,@"selectEdge(1);const handle=board().querySelector('[data-endpoint=to]'),start=dot('C',0,-1),target=dot('C',-1,0);canvasPointer(handle,'pointerdown',start.x,start.y);canvasPointer(board(),'pointermove',target.x+3,target.y+4);canvasPointer(board(),'pointerup',target.x+3,target.y+4);true");pump(.2);
    check([js(app,@"model().edges[1].toPort?.x===-1&&model().edges[1].toPort.y===0&&endAt(1,true,dot('C',-1,0))") boolValue],@"An endpoint dropped off center snaps to the nearest dot and saves that side");
    js(app,@"setting('Right-angle lines only',false);true");
    check([js(app,@"[...document.querySelectorAll('.canvas-edge')].every(path=>path.getAttribute('d').includes(' C '))") boolValue],@"Turning the canvas toggle off restores curved routing for all default connectors");
    js(app,@"setting('Right-angle lines only',true);true");
    check([js(app,@"endAt(1,true,dot('C',-1,0))") boolValue],@"Turning right-angle routing back on restores the chosen attachment dot");
    js(app,@"document.querySelector('.canvas-add-table').click();true");pump(.2);
    check([js(app,@"model().nodes.find(n=>n.shape==='table').table.length===3&&document.querySelectorAll('.canvas-grid td').length===6") boolValue],@"A canvas table starts with editable rows and columns");
    js(app,@"window.tableId=model().nodes.find(n=>n.shape==='table').id;window.tableAction=selector=>{const node=model().nodes.find(n=>n.id===tableId),target=document.querySelector('[data-node='+tableId+'] '+selector);canvasPointer(target,'pointerdown',node.x,node.y);};tableAction('[data-table-add=row]');tableAction('[data-table-add=column]');true");pump(.2);
    check([js(app,@"model().nodes.find(n=>n.id===tableId).table.length===4&&model().nodes.find(n=>n.id===tableId).table[0].length===3") boolValue],@"The canvas table plus controls add a row and a column");
    js(app,@"const cell=document.querySelector('[data-node='+tableId+'] [data-cell-row=\"0\"][data-cell-column=\"0\"]');cell.dispatchEvent(new MouseEvent('dblclick',{bubbles:true}));const field=document.querySelector('.canvas-cell-editor');field.value='مرحله بررسی';field.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}));true");pump(.2);
    check([js(app,@"model().nodes.find(n=>n.id===tableId).table[0][0]==='مرحله بررسی'") boolValue],@"Canvas table cells save Persian text");
    js(app,@"tableAction('[data-table-column=\"1\"]');board().dispatchEvent(new KeyboardEvent('keydown',{key:'Delete',bubbles:true}));tableAction('[data-table-row=\"1\"]');board().dispatchEvent(new KeyboardEvent('keydown',{key:'Backspace',bubbles:true}));true");pump(.2);
    check([js(app,@"model().nodes.length===4&&model().nodes.find(n=>n.id===tableId).table.length===3&&model().nodes.find(n=>n.id===tableId).table[0].length===2") boolValue],@"Selecting a row or column and pressing Delete removes only that row or column");
    js(app,@"board().dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true}));selectNode('A');[...document.querySelectorAll('.canvas-tools button')].find(b=>b.textContent==='Connect').click();tableAction('[data-cell-row=\"0\"]');true");pump(.2);
    check([js(app,@"model().edges.some(edge=>edge.from==='A'&&edge.to===tableId)") boolValue],@"A canvas table can be connected to a shape");
    js(app,@"document.querySelector('[aria-label=\"Fit all cards\"]').click();document.querySelector('[aria-label=\"Shapes and connectors\"]').click();true");pump(.1);
    snapshot(app,@"/tmp/agentmd-canvas-light.png");
    js(app,@"window.syntaxResult=null;mermaid.parse(document.querySelector('.diagram-editor').value).then(()=>syntaxResult=true).catch(error=>syntaxResult=String(error));true");pump(.5);
    check([js(app,@"syntaxResult===true") boolValue],@"The saved advanced canvas remains valid Mermaid");
    NSString *saved=app.editor.string;[app updatePreview];pump(.6);
    check([js(app,@"(()=>{const m=agentMDCanvasParse(document.querySelector('.diagram-editor').value);return m.settings.orthogonal&&m.settings.autoDecisionColors&&m.nodes[0].shape==='triangle'&&m.nodes[0].fontSize===24&&m.edges[0].fontSize===19&&m.edges[0].bends.length>0&&m.nodes.find(n=>n.shape==='table').table[0][0]==='مرحله بررسی';})()") boolValue],@"Settings, shapes, fonts, routes, and table content survive reload");
    check([app.editor.string isEqual:saved],@"Reload does not rewrite the saved canvas source");
    app.mode=1;[app applyWorkspaceMode];[app updatePreview];pump(.6);
    check([js(app,@"[...document.querySelectorAll('.canvas-context-toolbar,.canvas-shape-palette,.canvas-settings-panel,.canvas-dock')].every(el=>getComputedStyle(el).display==='none')&&document.querySelectorAll('.canvas-table-add').length===0") boolValue],@"Read mode hides all new editing controls");
    check([app.editor.string isEqual:saved],@"Read mode preserves the complete saved canvas");
    app.mode=0;app.fileURL=[NSURL fileURLWithPath:@"/tmp/agentmd-canvas-test.mmd"];[app applyWorkspaceMode];
    load(app,@"flowchart LR\n A[Start] --> B[End]\n");
    js(app,@"document.querySelector('.canvas-add-table').click();true");pump(.25);
    check([js(app,@"agentMDCanvasParse(document.querySelector('.diagram-editor').value).nodes.some(n=>n.shape==='table')") boolValue],@"Standalone .mmd files support the canvas editing controls");
    check([app.editor.string containsString:@"agentmd-layout"]&&![app.editor.string containsString:@"```"],@"Standalone .mmd edits save raw Mermaid without Markdown fences");
    js(app,@"window.shapeSyntaxResult=null;mermaid.parse('flowchart LR\\n A@{ shape: tri, label: \"Triangle\" }\\n B@{ shape: flip-tri, label: \"Inverted\" }\\n C@{ shape: stadium, label: \"Capsule\" }\\n D@{ shape: cyl, label: \"Cylinder\" }\\n E@{ shape: hex, label: \"Hexagon\" }\\n F@{ shape: lean-r, label: \"Parallelogram\" }').then(()=>shapeSyntaxResult=true).catch(error=>shapeSyntaxResult=String(error));true");pump(.5);
    check([js(app,@"shapeSyntaxResult===true") boolValue],@"All added shapes use valid Mermaid syntax");
    app.themeMode=2;[app updatePreview];pump(.6);
    js(app,@"document.querySelector('[aria-label=\"Shapes and connectors\"]').click();true");snapshot(app,@"/tmp/agentmd-canvas-khesht.png");
    [NSObject cancelPreviousPerformRequestsWithTarget:app];[app.window orderOut:nil];printf("PASS: %lu advanced canvas checks\n",(unsigned long)checks);
}return 0;}
