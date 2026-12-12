(() => {
  const escape = value => String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
  const style = document.createElement('style');
  style.textContent = `.canvas-tools{display:flex;gap:6px;flex-wrap:wrap;padding:10px;background:#F3F0F8;color:#292436;align-items:center}.canvas-tools button,.canvas-tools input,.canvas-tools select{font:12px 'Inter Local',sans-serif;border:1px solid #B9B0CC;border-radius:6px;padding:6px;background:#fff;color:#292436}.canvas-tools button{cursor:pointer;min-height:30px}.canvas-tools button:hover{background:#E9E0FA}.canvas-tools button:focus-visible,.canvas-node:focus-visible{outline:2px solid #38BDF8;outline-offset:2px}.canvas-tools input{width:120px}.canvas-hint{font:12px/1.5 'Inter Local',sans-serif;padding:8px 12px;color:#635A70}.canvas-node{cursor:grab;touch-action:none}.canvas-node.selected .canvas-shape{stroke:#7055CB;stroke-width:3}.dark .canvas-tools,.evening .canvas-tools{background:#1E293B;color:#E2E8F0}.dark .canvas-tools button,.dark .canvas-tools input,.dark .canvas-tools select,.evening .canvas-tools button,.evening .canvas-tools input,.evening .canvas-tools select{background:#334155;color:#F1F5F9;border-color:#64748B}.dark .canvas-hint,.evening .canvas-hint{color:#CBD5E1}`;
  document.head.appendChild(style);
  const shapes = [['rect','Rectangle'],['round','Rounded rectangle'],['diamond','Decision diamond'],['circle','Circle'],['triangle','Triangle'],['invertedTriangle','Inverted triangle'],['pill','Capsule'],['cylinder','Cylinder'],['hexagon','Hexagon'],['parallelogram','Parallelogram'],['table','Table']];
  const edgeEntities = {'#35;':'#','#124;':'|','&#124;':'|','#quot;':'"'};
  const decodeEdgeLabel = label => label.replace(/&#124;|#(?:35|124|quot);/g, entity => edgeEntities[entity]);
  const encodeEdgeLabel = label => label.replace(/[#|"]/g, char => ({'#':'#35;','|':'#124;','"':'#quot;'})[char]);
  const validColor=value=>typeof value==='string'&&/^#[0-9a-f]{6}$/i.test(value);
  // Housh Design System, Initial Palette (Figma node 1:189).
  const shadeNames=['25','50','100','200','300','400','500','600','700','800','900','950'];
  const palette=[
    ['Brand Colors','4e5ba6 00a693 ffb36b',['Primary','Secondary','Support']],
    ['Base','ffffff 000000 808080',['White','Black','Gray']],
    ['Persian Colors','1c39bb 0067a5 32127a 00a693 cc3333 701c1c d99058 f77fbe fe28a2 f1c453 f7a38f decdeb',
      ['Persian Blue','Medium Persian Blue','Persian Indigo','Persian Green','Persian Red','Persian Plum',
       'Persian Orange','Persian Pink','Persian Rose','Persian Yellow (approximate)',
       'Persian Melon (approximate)','Pale Persian Lilac (approximate)']],
    ['Gold','fcfaf3 f9f5e6 f6ecce ecdaa3 d4af37 b39122 896e17 735d15 604e12 46380d 352c0e 1d1501'],
    ['Khaki','fcfbf9 fbfaf6 f9f8f3 ebe9e1 d1cdbf aba79c 75736a 5f5d56 474540 383631 282723 191815'],
    ['Gray modern','fcfcfd f8fafc eef2f6 e3e8ef cdd5df 9aa4b2 697586 4b5565 364152 202939 121926 0d121c'],
    ['Primary','fcfcfd f8f9fc eaecf5 d5d9eb b3b8db 717bbc 4e5ba6 3e4784 363f72 293056 101323 0d0f1c'],
    ['Persian Green','f8fffe f0fdfb e6f5f3 c7eae5 9ad9d1 66c1b6 00a693 008b7a 185f53 103f37 081f1b 040f0d'],
    ['Moss','fafdf7 f1fbe7 e3f8d0 d0f3b0 acdc79 86cb3c 669f2a 4f7a21 3f621a 335015 2b4212 1a280b'],
    ['Warning','fffcf5 fffaeb fef0c7 fedf89 fec84b fdb022 f79009 dc6803 b54708 93370d 5f250c 4e1d09'],
    ['Red','fffcfc fff7f7 ffe1e1 ffd3d3 ffa6a6 dd5555 d73434 b32b2b 8f2222 471111 230808 260000'],
    ['Blood Red','fffcfc fef5f3 f7e2dd e9bcb0 d5846e c75e41 b93815 942d11 6f220d 4a1608 250b04 130602'],
    ['Violet','fbf9fd f3f0f4 e0dae2 c2b5c6 866c8d 684771 4a2355 3f1e48 34193c 2a1430 1f0f24 0a050c']
  ];
  const shadeRamps=new Map(palette.filter(([, , names])=>!names)
    .map(([family,colors])=>[family,colors.split(' ').map(hex=>'#'+hex)]));
  const shapeBorder=(node,dark)=>{
    if(node.borderColor)return node.borderColor;
    if(!node.color)return 'var(--canvas-border)';
    const color=node.color.toLowerCase();
    const chosenRamp=shadeRamps.get(node.colorFamily);
    const ramp=chosenRamp?.includes(color)?chosenRamp:[...shadeRamps.values()].find(shades=>shades.includes(color));
    if(ramp){
      const index=ramp.indexOf(color)+(dark?-2:2);
      return ramp[Math.max(0,Math.min(ramp.length-1,index))];
    }
    const target=dark?255:0;
    const channels=color.slice(1).match(/../g).map(hex=>{
      const value=parseInt(hex,16);
      return Math.round(value+(target-value)*.22).toString(16).padStart(2,'0');
    });
    return '#'+channels.join('');
  };
  const readTextStyle=(item,saved)=>{
    if(saved?.textColor==='black'||saved?.textColor==='white')item.textColor=saved.textColor;
    if(saved?.bold===true)item.bold=true;
    if(Number.isFinite(saved?.fontSize))item.fontSize=Math.max(8,Math.min(96,saved.fontSize));
  };
  const makePaletteGroups=()=>{
    const groups=document.createElement('div');
    groups.className='canvas-palette-groups';
    for(const [family,colors,names=shadeNames] of palette){
      const group=document.createElement('fieldset');
      const legend=document.createElement('legend');
      legend.textContent=family;
      const swatches=document.createElement('div');
      swatches.className='canvas-swatches';
      colors.split(' ').forEach((hex,index)=>{
        const color='#'+hex;
        const swatch=document.createElement('button');
        swatch.type='button';swatch.dataset.color=color;
        swatch.dataset.family=family;
        swatch.style.setProperty('--swatch',color);
        swatch.title=`${family} ${names[index]} · ${color.toUpperCase()}`;
        swatch.setAttribute('aria-label',swatch.title);
        swatches.append(swatch);
      });
      group.append(legend,swatches);
      groups.append(group);
    }
    return groups;
  };
  let paletteDialog;
  const showColorPalette=(block,name,item,onChoose)=>{
    if(!paletteDialog){
      paletteDialog=document.createElement('dialog');
      paletteDialog.className='canvas-palette';
      paletteDialog.contentEditable='false';
      paletteDialog.setAttribute('aria-labelledby','canvas-palette-title');
      const header=document.createElement('header');
      const title=document.createElement('strong');
      title.id='canvas-palette-title';
      const close=document.createElement('button');
      close.type='button';close.textContent='Close';
      close.addEventListener('click',()=>paletteDialog.close());
      header.append(title,close);
      const groups=makePaletteGroups();
      paletteDialog.append(header,groups);
    }
    block.append(paletteDialog);
    paletteDialog.querySelector('strong').textContent=name+' · Housh palette';
    for(const swatch of paletteDialog.querySelectorAll('[data-color]')){
      const active=swatch.dataset.color===item.color?.toLowerCase()&&
        (!item.colorFamily||item.colorFamily===swatch.dataset.family);
      swatch.setAttribute('aria-pressed',String(active));
    }
    paletteDialog.onclick=event=>{
      const swatch=event.target.closest('[data-color]');
      if(!swatch)return;
      paletteDialog.close();
      onChoose(swatch.dataset.color,swatch.dataset.family);
    };
    paletteDialog.showModal();
    paletteDialog.querySelector('.canvas-palette-groups').scrollTop=0;
  };
  const contrastingInk=color=>{
    const [r,g,b]=color.slice(1).match(/../g).map(hex=>{
      const channel=parseInt(hex,16)/255;
      return channel<=.04045?channel/12.92:((channel+.055)/1.055)**2.4;
    });
    return .2126*r+.7152*g+.0722*b>.179?'#000000':'#ffffff';
  };
  window.AgentMDColorPalette={makeGroups:makePaletteGroups, contrastingInk};
  const parse = source => {
    const lines = source.trim().split(/\r?\n/); const heading = lines.shift()?.match(/^(flowchart|graph)\s+(LR|RL|TD|TB|BT)\s*$/);
    if (!heading) return null;
    const model = {direction:heading[2],nodes:[],edges:[],comments:[],settings:{}}; let positions = {}, connectors=[];
    const node = term => {
      const modern=term.trim().match(/^([A-Za-z_][\w-]*)@\{\s*shape:\s*([\w-]+),\s*label:\s*"([^"]*)"\s*\}$/);
      if(modern){
        const kind=({tri:'triangle','flip-tri':'invertedTriangle',stadium:'pill',cyl:'cylinder',hex:'hexagon','lean-r':'parallelogram'})[modern[2]];
        if(!kind)return null;
        let found=model.nodes.find(n=>n.id===modern[1]);
        const props={id:modern[1],label:modern[3].replaceAll('#quot;','"'),shape:kind};
        if(found)Object.assign(found,props);else {found=props;model.nodes.push(found);}
        return found;
      }
      const cylinder = term.trim().match(/^([A-Za-z_][\w-]*)\[\(([^)]*)\)\]$/);
      if(cylinder) return node(`${cylinder[1]}@{ shape: cyl, label: "${cylinder[2].replaceAll('"','#quot;')}" }`);
      const match = term.trim().match(/^([A-Za-z_][\w-]*)(?:\[([^\]]*)\]|\(\(([^)]*)\)\)|\(([^)]*)\)|\{([^}]*)\})?$/);
      if (!match) return null;
      let found = model.nodes.find(n => n.id === match[1]);
      const label = match.slice(2).find(v => v !== undefined);
      const props = {id:match[1], label:(label ?? match[1]).replace(/^"(.*)"$/,'$1').replaceAll('#quot;','"'), shape:match[3] !== undefined ? 'circle' : match[4] !== undefined ? 'round' : match[5] !== undefined ? 'diamond' : 'rect'};
      if (!found) { found = props; model.nodes.push(found); } else if (label !== undefined) Object.assign(found,props);
      return found;
    };
    for (let line of lines) {
      line = line.trim().replace(/;$/,''); if (!line) continue;
      if(line.startsWith('%% agentmd-settings ')){try{const value=JSON.parse(line.slice(20));model.settings={autoDecisionColors:value.autoDecisionColors===true,orthogonal:value.orthogonal===true};}catch{return null;}continue;}
      if (line.startsWith('%% agentmd-original ')) {
        try { model.original = JSON.parse(line.slice('%% agentmd-original '.length)); } catch { return null; }
        if (typeof model.original !== 'string') return null;
        continue;
      }
      if (line.startsWith('%% agentmd-layout ')) { try { positions = JSON.parse(line.slice(18)); } catch { return null; } continue; }
      if (line.startsWith('%% agentmd-connectors ')) { try { connectors = JSON.parse(line.slice(22)); } catch { return null; } continue; }
      if (line.startsWith('%%{')) return null;
      if (line.startsWith('%%')) { model.comments.push(line); continue; }
      const terms = line.split(/\s*(<-->|<-\.->|-->|-\.->|---|-\.-)\s*(?:\|([^|]*)\|\s*)?/);
      if (terms.length > 1) {
        let previous = node(terms[0]); if (!previous) return null;
        for (let i=1;i<terms.length;i+=3) {
          const link=terms[i],next=node(terms[i+2]);
          if(!next)return null;
          model.edges.push({from:previous.id,to:next.id,label:decodeEdgeLabel(terms[i+1]||''),
            line:link.includes('.')?'dotted':'solid',arrow:link.startsWith('<')?'both':link.endsWith('>')?'end':'none'});
          previous=next;
        }
      } else if (!node(line)) return null;
    }
    model.nodes.forEach((n,i)=>{
      const p=positions[n.id];
      n.x=Number.isFinite(p?.x)?p.x:130+(i%3)*230;
      n.y=Number.isFinite(p?.y)?p.y:100+Math.floor(i/3)*150;
      n.w=Number.isFinite(p?.w)?Math.max(80,p.w):(n.shape==='circle'?90:160);
      n.h=Number.isFinite(p?.h)?Math.max(50,p.h):(n.shape==='diamond'?100:n.shape==='circle'?90:70);
      if(validColor(p?.color)){
        n.color=p.color;
        if(shadeRamps.get(p.colorFamily)?.includes(p.color.toLowerCase()))n.colorFamily=p.colorFamily;
      }
      if(validColor(p?.borderColor))n.borderColor=p.borderColor;
      if(validColor(p?.importedInk))n.importedInk=p.importedInk;
      if(shapes.some(([id])=>id===p?.shape))n.shape=p.shape;
      if(n.shape==='table'){
        n.table=Array.isArray(p?.table)&&p.table.length?p.table.slice(0,100).map(row=>Array.isArray(row)?row.slice(0,50).map(cell=>String(cell??'')):['']):[['',''],['',''],['','']];
        const columns=Math.max(1,...n.table.map(row=>row.length));n.table=n.table.map(row=>Array.from({length:columns},(_,i)=>row[i]||''));
      }
      n.label=n.label.replace(/&#91;|&#93;|&#124;/g,value=>({'&#91;':'[','&#93;':']','&#124;':'|'})[value]);
      readTextStyle(n,p);
    });
    model.edges.forEach((edge,index)=>{
      const saved=connectors[index];
      if(saved?.reverse===true&&edge.arrow==='end'&&saved.from===edge.to&&saved.to===edge.from){
        [edge.from,edge.to]=[edge.to,edge.from];
        edge.arrow='start';
      }
      if(saved?.from!==edge.from||saved?.to!==edge.to)return;
      for(const key of ['fromPort','toPort']){
        const port=saved[key];
        if(Number.isFinite(port?.x)&&Number.isFinite(port?.y)){
          edge[key]={x:Math.max(-1,Math.min(1,port.x)),y:Math.max(-1,Math.min(1,port.y))};
        }
      }
      if(Number.isFinite(saved.labelT))edge.labelT=Math.max(0,Math.min(1,saved.labelT));
      if(validColor(saved.color))edge.color=saved.color;
      if(saved.route==='orthogonal')model.settings.orthogonal??=true;
      if(saved.route==='curve'||saved.route==='straight')edge.route=saved.route;
      if(Array.isArray(saved.bends)&&saved.bends.length<=64&&saved.bends.every(p=>Number.isFinite(p?.x)&&Number.isFinite(p?.y)))edge.bends=saved.bends.map(p=>({x:p.x,y:p.y}));
      readTextStyle(edge,saved);
    });
    return model;
  };
  const serialize = model => {
    const quote = s => '"'+s.replaceAll('"','#quot;').replaceAll('\n',' ').replaceAll('[','&#91;').replaceAll(']','&#93;').replaceAll('|','&#124;')+'"';
    const modernShapes={triangle:'tri',invertedTriangle:'flip-tri',pill:'stadium',cylinder:'cyl',hexagon:'hex',parallelogram:'lean-r'};
    const shape = n => modernShapes[n.shape]?`@{ shape: ${modernShapes[n.shape]}, label: ${quote(n.label)} }`:n.shape==='diamond' ? `{${quote(n.label)}}` : n.shape==='circle' ? `((${quote(n.label)}))` : n.shape==='round' ? `(${quote(n.label)})` : `[${quote(n.label)}]`;
    const positions=Object.fromEntries(model.nodes.map(n=>[n.id,{
      x:Math.round(n.x),y:Math.round(n.y),w:n.w||160,h:n.h||70,
      color:n.color,colorFamily:n.colorFamily,borderColor:n.borderColor,importedInk:n.importedInk,textColor:n.textColor,bold:n.bold,fontSize:n.fontSize,shape:n.shape,table:n.table
    }]));
    const links=model.edges.map(edge=>{
      const link=edge.arrow==='none'?(edge.line==='dotted'?'-.-':'---'):(edge.arrow==='both'?'<':'')+(edge.line==='dotted'? '-.->':'-->');
      const [from,to]=edge.arrow==='start'?[edge.to,edge.from]:[edge.from,edge.to];
      const label=edge.label?'|'+encodeEdgeLabel(edge.label)+'| ':'';
      return `  ${from} ${link} ${label}${to}`;
    });
    const lines=[`flowchart ${model.direction}`,...model.comments,...model.nodes.map(n=>`  ${n.id}${shape(n)}`),...links,'%% agentmd-layout '+JSON.stringify(positions)];
    if(model.edges.some(edge=>edge.fromPort||edge.toPort||edge.labelT!==undefined||edge.arrow==='start'||edge.color||edge.textColor||edge.bold||edge.fontSize||edge.route||edge.bends)){
      lines.push('%% agentmd-connectors '+JSON.stringify(model.edges.map(edge=>({
        from:edge.from,to:edge.to,fromPort:edge.fromPort,toPort:edge.toPort,
        reverse:edge.arrow==='start'||undefined,labelT:edge.labelT,
        color:edge.color,textColor:edge.textColor,bold:edge.bold,fontSize:edge.fontSize,route:edge.route,bends:edge.bends
      }))));
    }
    if(model.original)lines.push('%% agentmd-original '+JSON.stringify(model.original));
    if(model.settings?.autoDecisionColors||model.settings?.orthogonal)lines.push('%% agentmd-settings '+JSON.stringify(model.settings));
    return lines.join('\n');
  };
  // Convert only syntax the canvas can preserve. The original is kept for restoration.
  const importFlowchart = (source, svg) => {
    if (!svg || !/^\s*(flowchart|graph)\s/.test(source)) return null;
    const classes = new Map(), assignments = [], plain = [];
    for (const line of source.split(/\r?\n/)) {
      const definition = line.match(/^\s*classDef\s+([\w-]+)\s+(.+?);?\s*$/);
      const assignment = line.match(/^\s*class\s+([\w-]+(?:\s*,\s*[\w-]+)*)\s+([\w-]+);?\s*$/);
      if (definition) {
        const style = {};
        for (const property of definition[2].split(',')) {
          const match = property.match(/^\s*(fill|stroke|color)\s*:\s*(#[0-9a-f]{6})\s*$/i);
          if (!match) return null;
          const key = {fill:'color',stroke:'borderColor',color:'importedInk'}[match[1].toLowerCase()];
          style[key] = match[2];
        }
        if (definition[1] === 'default') return null;
        classes.set(definition[1], style);
      } else if (assignment) assignments.push([assignment[1].split(/\s*,\s*/), assignment[2]]);
      else plain.push(line);
    }
    const model = parse(plain.join('\n'));
    if (!model?.nodes.length || svg.querySelectorAll('.flowchart-link').length !== model.edges.length) return null;
    const rendered = new Map([...svg.querySelectorAll('g.node')].map(node => [
      node.id.match(/^flowchart-(.+)-\d+$/)?.[1], node
    ]));
    if (rendered.size !== model.nodes.length) return null;
    const matrix = svg.getCTM()?.inverse();
    if (!matrix) return null;
    for (const node of model.nodes) {
      const element = rendered.get(node.id), transform = element?.getCTM();
      if (!transform) return null;
      const box = element.getBBox();
      const center = new DOMPoint(box.x + box.width / 2, box.y + box.height / 2).matrixTransform(matrix.multiply(transform));
      if (![center.x, center.y, box.width, box.height].every(Number.isFinite)) return null;
      node.x = center.x * 1.25;
      node.y = center.y * 1.25;
      node.w = Math.max(80, box.width);
      node.h = Math.max(50, box.height);
    }
    for (const [ids, name] of assignments) {
      if (!classes.has(name)) return null;
      for (const id of ids) {
        const node = model.nodes.find(item => item.id === id);
        if (!node) return null;
        Object.assign(node, classes.get(name));
      }
    }
    model.original = source;
    return model;
  };
  window.agentMDCanvasParse = parse;
  const curvePoint=([start,first,second,end],t)=>{
    const u=1-t;
    return {
      x:u**3*start.x+3*u*u*t*first.x+3*u*t*t*second.x+t**3*end.x,
      y:u**3*start.y+3*u*u*t*first.y+3*u*t*t*second.y+t**3*end.y
    };
  };
  const nearestCurvePosition=(curve,point)=>{
    let position=0,distance=Infinity;
    const scan=(from,to,steps)=>{
      for(let i=0;i<=steps;i++){
        const t=from+(to-from)*i/steps;
        const p=curvePoint(curve,t),delta=(p.x-point.x)**2+(p.y-point.y)**2;
        if(delta<distance){distance=delta;position=t;}
      }
    };
    scan(0,1,40);
    scan(Math.max(0,position-.025),Math.min(1,position+.025),20);
    return Number(position.toFixed(4));
  };
  const install = () => document.querySelectorAll('.mermaid-block').forEach((block,index) => {
    if (block.dataset.canvasInstalled) return;
    const area=block.querySelector('.diagram-editor'), diagram=block.querySelector('.mermaid-diagram');
    if (!area || !diagram) return;
    block.dataset.canvasInstalled='true';
    const tools=document.createElement('div'); tools.className='canvas-tools'; tools.contentEditable='false';
    const hint=document.createElement('div'); hint.className='canvas-hint'; hint.contentEditable='false';
    let model=parse(area.value), selected=null, selectedEdge=null, connect=null, drag=null, undo=[],redo=[], tool='select', pan={x:0,y:0}, zoom=1, spaceHeld=false;
    const selectedNodes=new Set(),selectedEdges=new Set();
    let tableSelection=null,newEdgeRoute='curve',newEdgeArrow='end',shapeMenu=null;
    const editable=()=>document.body.isContentEditable||document.body.dataset.diagramEditable==='true';
    const conversion=document.createElement('button');
    conversion.type='button';conversion.className='canvas-convert';conversion.hidden=true;
    block.querySelector('.diagram-toolbar').append(conversion);
    let importCandidate=null;
    const refreshConversion=()=>{
      importCandidate = editable() && !model ? importFlowchart(area.value,diagram.querySelector('svg')) : null;
      conversion.hidden = !editable() || !(importCandidate || model?.original);
      conversion.textContent = model?.original ? 'Restore Mermaid' : 'Convert to Canvas';
      conversion.title = model?.original ? 'Restore the original source and discard canvas changes' : 'Create an editable canvas and keep the original Mermaid source';
    };
    diagram.addEventListener('agentmd-mermaid-rendered',refreshConversion);
    conversion.addEventListener('blur',refreshConversion);
    conversion.addEventListener('click',()=>{
      if (!editable()) return;
      if (model?.original) {
        if (conversion.textContent !== 'Confirm Restore') {conversion.textContent='Confirm Restore';return;}
        area.value=model.original;
        area.dispatchEvent(new Event('input',{bubbles:true}));
        return;
      }
      if (!importCandidate) return;
      model=importCandidate;undo=[];redo=[];
      clearSelection();publish();fitCards();
    });
    const perimeter=(node,point)=>{let x=(point.x-node.x)/((node.w||160)/2),y=(point.y-node.y)/((node.h||70)/2);const scale=node.shape==='circle'?Math.hypot(x,y):node.shape==='diamond'?Math.abs(x)+Math.abs(y):Math.max(Math.abs(x),Math.abs(y));return scale?{x:x/scale,y:y/scale}:{x:1,y:0};};
    const anchor=(node,port,towards)=>{const p=port||perimeter(node,towards);return{x:node.x+p.x*(node.w||160)/2,y:node.y+p.y*(node.h||70)/2};};
    const ports=[{x:0,y:-1},{x:1,y:0},{x:0,y:1},{x:-1,y:0}];
    const facingPort=(x,y)=>Math.abs(x)>=Math.abs(y)?{x:Math.sign(x)||1,y:0}:{x:0,y:Math.sign(y)};
    const dotPosition=(node,side)=>{
      const {x,y}=side;
      const triangle=node.shape==='triangle'||node.shape==='invertedTriangle';
      const sideWidth=triangle?0.5:node.shape==='parallelogram'?0.82:1;
      const height=node.h/2+(node.shape==='cylinder'?Math.min(14,node.h*.18)/8:0);
      return {x:node.x+x*node.w/2*sideWidth,y:node.y+y*height};
    };
    const nearestDot=(node,point)=>{
      const distance=side=>{const dot=dotPosition(node,side);return Math.hypot(dot.x-point.x,dot.y-point.y);};
      return ports.reduce((nearest,side)=>distance(side)<distance(nearest)?side:nearest);
    };
    const rightAngleMode=()=>model?.settings?.orthogonal===true;
    const connectorPort=(node,towards,saved)=>{
      if(!rightAngleMode())return saved||perimeter(node,towards);
      return saved?facingPort(saved.x,saved.y):facingPort(towards.x-node.x,towards.y-node.y);
    };
    const connectorCurve=edge=>{
      const from=model.nodes.find(n=>n.id===edge.from),to=model.nodes.find(n=>n.id===edge.to);
      if(!from||!to)return null;
      const u=connectorPort(from,to,edge.fromPort),v=connectorPort(to,from,edge.toPort);
      const start=rightAngleMode()?dotPosition(from,u):anchor(from,u,to);
      const end=rightAngleMode()?dotPosition(to,v):anchor(to,v,from);
      const reach=Math.max(38,Math.min(200,Math.hypot(end.x-start.x,end.y-start.y)*.48));
      return [start,{x:start.x+reach*u.x,y:start.y+reach*u.y},
        {x:end.x+reach*v.x,y:end.y+reach*v.y},end];
    };
    const edgeRoute=edge=>rightAngleMode()?'orthogonal':edge.route||'curve';
    const edgeGeometry=edge=>{
      const curve=connectorCurve(edge);return curve?window.AgentMDCanvasGeometry.geometry(curve,edge,edgeRoute(edge),curvePoint,nearestCurvePosition):null;
    };
    const edgeColor=edge=>{
      if(model.settings?.autoDecisionColors){const yes=/\byes\b/i.test(edge.label),no=/\bno\b/i.test(edge.label);if(yes!==no)return yes?'#00a693':'#d73434';}
      return edge.color;
    };
    const clearSelection=()=>{selected=null;selectedEdge=null;selectedNodes.clear();selectedEdges.clear();tableSelection=null;};
    const allSelected=()=>[...model.nodes.filter(n=>selectedNodes.has(n.id)||n.id===selected),...model.edges.filter((e,i)=>selectedEdges.has(i)||i===selectedEdge)];
    const applySelection=(item,action)=>{
      const items=allSelected();(items.includes(item)?items:[item]).forEach(action);
    };
    const changeShape=kind=>{
      if(!shapes.some(([id])=>id===kind))return;
      const nodes=model?.nodes.filter(n=>selectedNodes.has(n.id)||n.id===selected)||[];
      if(nodes.length){mutate(()=>nodes.forEach(n=>{
        n.shape=kind;
        if(kind==='circle')n.w=n.h=Math.max(n.w,n.h);
        if(kind==='table'){n.table=n.table||[[n.label,''],['',''],['','']];n.w=Math.max(280,n.w);n.h=Math.max(132,n.h);}
      }));setTool('select');}
      else{placementShape=kind;setTool('shape');}
    };
    const createNode=(point, nodeShape='rect')=>{
      let i=1;
      while(model.nodes.some(n=>n.id==='N'+i))i++;
      const n={id:'N'+i,label:'New node',shape:nodeShape,x:point.x,y:point.y,
        w:nodeShape==='table'?320:nodeShape==='circle'?90:160,h:nodeShape==='table'?144:nodeShape==='circle'?90:nodeShape==='diamond'?100:70};
      if(nodeShape==='table'){n.label='Table';n.table=[['',''],['',''],['','']];}
      model.nodes.push(n);clearSelection();selected=n.id;selectedNodes.add(n.id);
      return n;
    };
    diagram.tabIndex=0;
    const dock=document.createElement('div');dock.className='canvas-dock';dock.contentEditable='false';
    let placementShape='rect';
    const shapePicker=document.createElement('select');
    shapePicker.setAttribute('aria-label','Add shape');
    shapePicker.title='Choose a shape, then click the canvas';
    shapePicker.add(new Option('Shape…',''));
    for(const [value,label] of shapes) shapePicker.add(new Option(label,value));
    const setTool=value=>{
      tool=value;delete diagram.dataset.connecting;connect=null;
      dock.querySelectorAll('button[data-tool]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.tool===value)));
      diagram.dataset.tool=value;
      shapePicker.value=value==='shape'?placementShape:'';
      hint.textContent=value==='shape'?'Click the canvas to place the shape.':value==='connector'?'Drag a connection handle, or select a start and destination.':value==='hand'?'Drag the canvas to pan.':'Select a connecting line to add or edit its label.';
    };
    for(const [value,title] of [['select','Select (V)'],['hand','Hand (H)'],['connector','Connector (C)']]){const b=document.createElement('button');b.type='button';b.textContent=title;b.dataset.tool=value;b.addEventListener('click',()=>setTool(value));dock.appendChild(b);}
    const cardButton=document.createElement('button');cardButton.type='button';cardButton.textContent='+ Text card';dock.prepend(cardButton);
    cardButton.after(shapePicker);
    shapePicker.addEventListener('change',()=>{
      if(shapePicker.value)changeShape(shapePicker.value);
      diagram.focus({preventScroll:true});
    });
    const edgeAction=document.createElement('button');
    edgeAction.className='canvas-edge-action';
    edgeAction.type='button';
    const edgeTools=document.createElement('div');
    edgeTools.className='canvas-edge-tools';edgeTools.contentEditable='false';edgeTools.hidden=true;
    const toolbarGrip=document.createElement('button');
    toolbarGrip.type='button';
    toolbarGrip.className='canvas-toolbar-grip';
    toolbarGrip.textContent='⠿';
    toolbarGrip.title='Drag to move the connector toolbar';
    toolbarGrip.setAttribute('aria-label','Move connector toolbar with the arrow keys');
    edgeTools.append(toolbarGrip,edgeAction);
    const edgeSelect=(property,label,choices)=>{
      const control=document.createElement('select');
      control.setAttribute('aria-label',label);
      control.title=label;
      for(const [value,text] of choices)control.add(new Option(text,value));
      control.addEventListener('change',()=>{
        const edge=model?.edges[selectedEdge];
        if(edge)mutate(()=>model.edges.filter((item,i)=>selectedEdges.has(i)||i===selectedEdge).forEach(item=>{item[property]=control.value;}));
      });
      edgeTools.append(control);
      return control;
    };
    const lineStyle=edgeSelect('line','Line style',[['solid','Solid'],['dotted','Dotted']]);
    const arrowStyle=edgeSelect('arrow','Arrow position',[['end','Arrow at end'],['start','Arrow at start'],['both','Arrows at both ends'],['none','No arrows']]);
    const nodeTools=document.createElement('div');
    nodeTools.className='canvas-edge-tools';nodeTools.contentEditable='false';nodeTools.hidden=true;
    const colorControl=(container,name,itemForSelection,defaultColor,trackFamily=false)=>{
      const picker=document.createElement('button');
      picker.type='button';picker.className='canvas-color';
      picker.textContent=name;picker.setAttribute('aria-haspopup','dialog');
      const chip=document.createElement('span');
      chip.className='canvas-color-chip';chip.setAttribute('aria-hidden','true');
      picker.append(chip);
      const reset=document.createElement('button');
      reset.type='button';reset.textContent='Reset color';
      picker.addEventListener('click',()=>{
        const item=itemForSelection();
        if(!item)return;
        showColorPalette(block,name,item,(color,family)=>{
          const colorFamily=trackFamily&&shadeRamps.has(family)?family:undefined;
          if(itemForSelection()!==item||(item.color===color&&item.colorFamily===colorFamily))return;
          mutate(()=>{
            applySelection(item,target=>{target.color=color;target.colorFamily=colorFamily;delete target.borderColor;});
          });
        });
      });
      reset.addEventListener('click',()=>{
        const item=itemForSelection();
        if(item?.color)mutate(()=>{
          applySelection(item,target=>{delete target.color;delete target.colorFamily;});
        });
      });
      container.append(picker,reset);
      return item=>{
        chip.style.setProperty('--swatch',item?.color||defaultColor);
        reset.hidden=!item?.color;
      };
    };
    const textControls=(container,itemForSelection)=>{
      const color=document.createElement('select');
      color.setAttribute('aria-label','Text color');
      const placeholder=new Option('Text color…','');
      placeholder.disabled=true;
      color.add(placeholder);
      color.add(new Option('Black text','black'));
      color.add(new Option('White text','white'));
      color.addEventListener('change',()=>{
        const item=itemForSelection();
        if(item)mutate(()=>applySelection(item,target=>target.textColor=color.value));
      });
      const bold=document.createElement('button');
      bold.type='button';bold.textContent='Bold';
      bold.addEventListener('click',()=>{
        const item=itemForSelection();
        if(!item)return;
        mutate(()=>{
          const value=!item.bold;applySelection(item,target=>{if(value)target.bold=true;else delete target.bold;});
        });
      });
      const size=document.createElement('input');size.type='number';size.min='8';size.max='96';size.step='1';size.className='canvas-font-size';size.setAttribute('aria-label','Font size');size.title='Font size';
      size.addEventListener('change',()=>{const item=itemForSelection(),value=Number(size.value);if(item&&Number.isFinite(value))mutate(()=>applySelection(item,target=>target.fontSize=Math.max(8,Math.min(96,value))));});
      container.append(size,color,bold);
      return item=>{
        size.value=item?.fontSize||(model?.edges.includes(item)?12:14);
        color.value=item?.textColor||'';
        bold.setAttribute('aria-pressed',String(item?.bold===true));
      };
    };
    const selectedNode=()=>model?.nodes.find(node=>node.id===selected||selectedNodes.has(node.id));
    const selectedConnector=()=>model?.edges[selectedEdge];
    const darkTheme=document.body.matches('.dark,.evening,.un8-dark');
    const refreshLineColor=colorControl(edgeTools,'Line color',selectedConnector,'#727272');
    const refreshShapeColor=colorControl(nodeTools,'Shape color',selectedNode,darkTheme?'#262626':'#ffffff',true);
    const refreshLineText=textControls(edgeTools,selectedConnector);
    const refreshShapeText=textControls(nodeTools,selectedNode);
    const selectionShape=document.createElement('select');selectionShape.setAttribute('aria-label','Change selected shape');
    for(const [id,name] of shapes)selectionShape.add(new Option(name,id));
    selectionShape.addEventListener('change',()=>changeShape(selectionShape.value));nodeTools.prepend(selectionShape);
    const optionsPanel=document.createElement('div');optionsPanel.className='canvas-settings-panel';optionsPanel.hidden=true;optionsPanel.contentEditable='false';
    const setting=(name,key)=>{
      const label=document.createElement('label'),input=document.createElement('input');input.type='checkbox';input.setAttribute('aria-label',name);
      input.addEventListener('change',()=>mutate(()=>{model.settings=model.settings||{};model.settings[key]=input.checked;}));
      label.append(input,document.createTextNode(name));optionsPanel.append(label);return input;
    };
    const autoColors=setting('Auto color Yes/No lines','autoDecisionColors'),rightAngles=setting('Right-angle lines only','orthogonal');
    const optionsButton=document.createElement('button');optionsButton.type='button';optionsButton.textContent='Options';optionsButton.setAttribute('aria-expanded','false');
    optionsButton.addEventListener('click',()=>{optionsPanel.hidden=!optionsPanel.hidden;optionsButton.setAttribute('aria-expanded',String(!optionsPanel.hidden));});dock.append(optionsButton);
    let toolbarPosition=null;
    const placeToolbar=(control,rect,left,top)=>{
      control.style.left=Math.max(8,Math.min(left,rect.width-control.offsetWidth-8))+'px';
      control.style.top=Math.max(8,Math.min(top,rect.height-control.offsetHeight-8))+'px';
    };
    const positionContextTools=()=>{
      if(!model)return;
      const svg=diagram.querySelector('svg'),matrix=svg?.getScreenCTM();if(!matrix)return;
      const stage=diagram.parentElement;if(!stage)return;const rect=stage.getBoundingClientRect();
      const nodes=model.nodes.filter(n=>selectedNodes.has(n.id)||n.id===selected);
      let anchor;
      if(nodes.length)anchor={x:nodes.reduce((a,n)=>a+n.x,0)/nodes.length,y:Math.min(...nodes.map(n=>n.y-n.h/2))};
      else{const edge=model.edges[selectedEdge],geometry=edge&&edgeGeometry(edge);if(geometry)anchor=geometry.at(edge.labelT??.5);}
      if(!anchor)return;
      const point=new DOMPoint(anchor.x,anchor.y).matrixTransform(matrix);
      for(const control of [nodeTools,edgeTools]){
        if(control.hidden)continue;
        if(control===edgeTools&&toolbarPosition){
          placeToolbar(control,rect,toolbarPosition.x,toolbarPosition.y);
          continue;
        }
        let top=point.y-rect.top-control.offsetHeight-16;
        if(top<8){
          const bottom=nodes.length?new DOMPoint(anchor.x,Math.max(...nodes.map(n=>n.y+n.h/2))).matrixTransform(matrix).y:point.y;
          top=bottom-rect.top+20;
        }
        placeToolbar(control,rect,point.x-rect.left-control.offsetWidth/2,top);
      }
    };
    const refreshEdgeTools=()=>{
      const edge=model?.edges[selectedEdge];
      const node=selectedNode();
      edgeTools.hidden=!editable()||!edge||Boolean(node);
      nodeTools.hidden=!editable()||!node;
      edgeAction.textContent=edge?.label?'Edit label':'Add label';
      lineStyle.value=edge?.line||'solid';
      arrowStyle.value=edge?.arrow||'end';
      refreshLineColor(edge);
      refreshShapeColor(node);
      refreshLineText(edge);
      refreshShapeText(node);
      if(node){selectionShape.value=node.shape;selectionPaletteButton.innerHTML=window.AgentMDCanvasShapes.icon(node.shape)+'<span aria-hidden="true">⌄</span>';}
      if(model){autoColors.checked=Boolean(model.settings?.autoDecisionColors);rightAngles.checked=Boolean(model.settings?.orthogonal);}
      positionContextTools();
    };
    const zoomBar=document.createElement('div');zoomBar.className='canvas-zoom';zoomBar.contentEditable='false';
    const zoomLabel=document.createElement('output');zoomLabel.setAttribute('aria-label','Canvas zoom');
    for(const [name,icon,action] of [['Zoom in','+',()=>zoomBy(1.25)],['Zoom out','−',()=>zoomBy(.8)],['Fit all cards','↔',()=>fitCards()]]){
      const b=document.createElement('button');b.type='button';b.title=name;b.setAttribute('aria-label',name);b.textContent=icon;b.addEventListener('click',action);zoomBar.append(b);
    }
    const fullscreenButton=document.createElement('button');
    fullscreenButton.type='button';
    fullscreenButton.className='canvas-fullscreen';
    const isFullscreen=()=>block.classList.contains('canvas-fullscreen-view');
    let beforeFullscreen;
    const updateFullscreenButton=()=>{
      const active=isFullscreen();
      const name=active?'Exit full screen':'Full screen canvas';
      fullscreenButton.setAttribute('aria-label',name);
      fullscreenButton.title=active?name+' (Esc)':name;
      const corners=active?'M2 6h4V2m12 4h-4V2M2 14h4v4m12-4h-4v4':'M2 7V2h5m6 0h5v5M2 13v5h5m6 0h5v-5';
      fullscreenButton.innerHTML=`<svg viewBox="0 0 20 20" width="14" height="14" aria-hidden="true"><path d="${corners}" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
    };
    const fullscreenBridge=window.webkit?.messageHandlers?.canvasFullscreen;
    fullscreenButton.hidden=!fullscreenBridge;
    fullscreenButton.addEventListener('click',()=>{
      if(isFullscreen()){fullscreenBridge.postMessage(false);return;}
      beforeFullscreen={x:scrollX,y:scrollY};
      block.classList.add('canvas-fullscreen-view');
      document.body.classList.add('canvas-fullscreen-active');
      updateFullscreenButton();
      window.agentMDExitCanvasFullscreen=()=>{
        block.classList.remove('canvas-fullscreen-view');
        document.body.classList.remove('canvas-fullscreen-active');
        updateFullscreenButton();
        fullscreenButton.focus({preventScroll:true});
        window.scrollTo(beforeFullscreen.x,beforeFullscreen.y);
        delete window.agentMDExitCanvasFullscreen;
      };
      fullscreenBridge.postMessage(true);
    });
    document.addEventListener('keydown',event=>{
      if(event.key!=='Escape'||!isFullscreen())return;
      if(paletteDialog?.open||event.target.matches?.('.canvas-inline-label'))return;
      event.preventDefault();
      event.stopPropagation();
      fullscreenBridge.postMessage(false);
    },true);
    updateFullscreenButton();
    zoomBar.append(fullscreenButton);
    zoomBar.append(zoomLabel);
    const clone = () => JSON.stringify(model);
    const publish = () => { area.value=serialize(model); area.dispatchEvent(new Event('input',{bubbles:true})); draw(); };
    const mutate = action => { if(!editable())return;undo.push(clone()); redo=[]; action(); publish(); };
    const button = (name,action) => { const b=document.createElement('button');b.type='button';b.textContent=name;b.addEventListener('click',action);tools.appendChild(b);return b; };
    const shape=document.createElement('select');shape.setAttribute('aria-label','Node shape');
    for(const [value,label] of shapes) shape.add(new Option(label,value));
    tools.appendChild(shape);
    button('Add node',()=>{
      if(!model)return;
      const index=model.nodes.length;
      mutate(()=>createNode({x:130+(index%3)*230,y:100+Math.floor(index/3)*150},shape.value));
    });
    const label=document.createElement('input');label.placeholder='Node label';label.setAttribute('aria-label','Node label');tools.appendChild(label);
    button('Rename',()=>{const n=model?.nodes.find(n=>n.id===selected);if(n&&label.value.trim())mutate(()=>{n.label=label.value.trim();n.shape=shape.value;});});
    button('Connect',()=>{connect=selected;hint.textContent=connect?'Select the destination node.':'Select the start node, then the destination.';diagram.dataset.connecting='true';});
    const removeSelected=()=>{
      if(!model)return;
      if(tableSelection){
        const cell=tableSelection,node=model.nodes.find(n=>n.id===cell.id);
        if(cell.kind==='row'||cell.kind==='column')changeTable(cell.id,'remove-'+cell.kind,cell.index);
        else if(node)mutate(()=>node.table[cell.row][cell.column]='');
        return;
      }
      const ids=new Set(selectedNodes);if(selected)ids.add(selected);
      const edges=new Set(selectedEdges);if(selectedEdge!==null)edges.add(selectedEdge);
      if(!ids.size&&!edges.size)return;
      mutate(()=>{model.nodes=model.nodes.filter(n=>!ids.has(n.id));model.edges=model.edges.filter((e,i)=>!edges.has(i)&&!ids.has(e.from)&&!ids.has(e.to));clearSelection();});
    };
    button('Delete',removeSelected);
    const history = backwards => {if(!editable())return;const from=backwards?undo:redo,to=backwards?redo:undo;if(!from.length)return;to.push(clone());model=JSON.parse(from.pop());publish();};
    button('Undo',()=>history(true));button('Redo',()=>history(false));
    const boardWidth=()=>760;
    const isStandalone=()=>document.body.classList.contains('standalone-canvas');
    const boardHeight=()=>(isStandalone()||isFullscreen())&&diagram.clientWidth&&diagram.clientHeight
      ?boardWidth()*diagram.clientHeight/diagram.clientWidth:430;
    const center=()=>({x:pan.x+boardWidth()/zoom/2,y:pan.y+boardHeight()/zoom/2});
    const zoomBy=(factor,point=center())=>{
      const next=Math.max(.08,Math.min(4,zoom*factor)), ratio=zoom/next;
      pan={x:point.x-(point.x-pan.x)*ratio,y:point.y-(point.y-pan.y)*ratio};zoom=next;draw();
    };
    const fitCards=(nodes=model?.nodes||[])=>{
      if(!nodes.length){pan={x:0,y:0};zoom=1;draw();return;}
      const left=Math.min(...nodes.map(n=>n.x-(n.w||160)/2)),right=Math.max(...nodes.map(n=>n.x+(n.w||160)/2));
      const top=Math.min(...nodes.map(n=>n.y-(n.h||70)/2)),bottom=Math.max(...nodes.map(n=>n.y+(n.h||70)/2));
      zoom=Math.min(1,boardWidth()/(right-left+140),boardHeight()/(bottom-top+140));
      pan={x:(left+right-boardWidth()/zoom)/2,y:(top+bottom-boardHeight()/zoom)/2};draw();
    };
    const refreshEdgeSelection=()=>{
      refreshEdgeTools();
      diagram.querySelectorAll('[data-edge]').forEach(group=>{
        const edgeIndex=Number(group.dataset.edge),edge=model.edges[edgeIndex];
        const active=edgeIndex===selectedEdge||selectedEdges.has(edgeIndex),arrow=edge.arrow||'end';
        group.classList.toggle('selected',active);
        const path=group.querySelector('.canvas-edge');
        const marker=`url(#canvas-arrow-${index}${edgeColor(edge)?'-edge-'+edgeIndex:active?'-selected':''})`;
        path.setAttribute('marker-start',arrow==='start'||arrow==='both'?marker:'none');
        path.setAttribute('marker-end',arrow==='end'||arrow==='both'?marker:'none');
      });
      const handles=diagram.querySelector('.canvas-endpoints');
      if(!handles)return;
      const edge=model.edges[selectedEdge],geometry=edge&&edgeGeometry(edge);
      handles.innerHTML=editable()&&geometry?[[geometry.start,'from'],[geometry.end,'to']].map(([point,end])=>
        `<circle class="canvas-endpoint" data-endpoint="${end}" data-edge-index="${selectedEdge}" cx="${point.x}" cy="${point.y}" r="7"/>`).join('')+
        geometry.handles.map(handle=>`<rect class="canvas-segment-handle" data-segment="${handle.index}" data-horizontal="${handle.horizontal}" x="${handle.x-8}" y="${handle.y-3}" width="16" height="6" rx="3" transform="rotate(${handle.horizontal?0:90} ${handle.x} ${handle.y})"/>`).join(''):'';
    };
    const refreshSelection=()=>{
      diagram.querySelectorAll('.canvas-node').forEach(node=>{
        const id=node.dataset.node;
        node.classList.toggle('selected',id===selected||selectedNodes.has(id));
        const selection=tableSelection?.id===id?tableSelection:null;
        node.querySelectorAll('[data-cell-row]').forEach(cell=>{
          const row=Number(cell.dataset.cellRow),column=Number(cell.dataset.cellColumn);
          const active=selection?.kind==='row'?row===selection.index
            :selection?.kind==='column'?column===selection.index
            :row===selection?.row&&column===selection.column;
          cell.classList.toggle('selected-cell',active);
        });
      });
      const node=model.nodes.find(item=>item.id===selected);
      if(node){label.value=node.label;shape.value=node.shape;}
      refreshEdgeSelection();
    };
    const selectEdge=(edgeIndex,add=false)=>{
      if(!add)clearSelection();
      if(add&&selectedEdges.has(edgeIndex))selectedEdges.delete(edgeIndex);else selectedEdges.add(edgeIndex);
      selectedEdge=selectedEdges.has(edgeIndex)?edgeIndex:(selectedEdges.values().next().value??null);
      tableSelection=null;
      refreshSelection();
    };
    const draw = () => {
      block.dataset.visualCanvas=model?'true':'';
      dock.hidden=!editable()||!model; zoomBar.hidden=!model;
      refreshEdgeTools();
      if(!model){tools.hidden=true; options.hidden=true;hint.hidden=!editable();hint.textContent='This diagram uses Mermaid source editing.';return;}
      block.classList.remove('mermaid-error');
      tools.hidden=!editable(); options.hidden=!editable();
      hint.hidden=false;
      hint.textContent=editable() ? 'Double-click a shape or line to edit its text. Drag a line label to move it.' : 'Switch to Editing mode to change this canvas.';
      const width=boardWidth(),height=boardHeight();
      zoomLabel.textContent=Math.round(zoom*100)+'%';
      const edges=model.edges.map((edge,i)=>{
        const geometry=edgeGeometry(edge);
        if(!geometry)return '';
        const path=geometry.path,label=geometry.at(edge.labelT??.5);
        const dotted=edge.line==='dotted'?' stroke-dasharray="1 6" stroke-linecap="round"':'';
        const effectiveColor=edgeColor(edge),color=effectiveColor?` style="--connector-color:${effectiveColor}"`:'';
        const ink=edge.textColor||'var(--canvas-ink)';
        return `<g data-edge="${i}"${color}><path class="canvas-edge-hit" d="${path}" stroke="transparent" stroke-width="16" fill="none"/><path class="canvas-edge" d="${path}" fill="none"${dotted}/><text class="canvas-edge-label" x="${label.x}" y="${label.y-8}" text-anchor="middle" fill="${ink}" style="font-size:${edge.fontSize||12}px;font-weight:${edge.bold?700:400}">${escape(edge.label)}</text></g>`;
      }).join('');
      const nodes=model.nodes.map(node=>{
        const w=node.w||160,h=node.h||70,id=escape(node.id);
        const border=shapeBorder(node,darkTheme);
        const props=`class="canvas-shape" fill="${node.color||'var(--canvas-card)'}" stroke="${border}" stroke-width="1.5"`;
        const shape=window.AgentMDCanvasShapes.shape(node,props);
        const handles=editable()?
          `<rect class="canvas-selection" x="${-w/2-4}" y="${-h/2-4}" width="${w+8}" height="${h+8}"/>`+
          ports.map(side=>{
            const dot=rightAngleMode()?dotPosition(node,side):anchor(node,side);
            return `<circle class="canvas-port" data-port="${id}" data-side-x="${side.x}" data-side-y="${side.y}" cx="${dot.x-node.x}" cy="${dot.y-node.y}" r="6"/>`;
          }).join('')+
          [-1,1].flatMap(x=>[-1,1].map(y=>
            `<rect class="canvas-resize" data-resize="${id}" x="${x*w/2-4}" y="${y*h/2-4}" width="8" height="8"/>`)).join('')
          :'';
        const ink=node.textColor||node.importedInk||(node.color?contrastingInk(node.color):'var(--canvas-ink)');
        const content=node.shape==='table'?window.AgentMDCanvasShapes.table(node,ink,tableSelection,editable()):window.AgentMDCanvasShapes.label(node,ink);
        const style=node.color?` style="--shape-border:${border}"`:'';
        return `<g class="canvas-node ${selected===node.id||selectedNodes.has(node.id)?'selected':''}" data-node="${id}" transform="translate(${node.x},${node.y})" tabindex="0" role="group" aria-label="${escape(node.label)}"${style}>${shape}${content}${handles}</g>`;
      }).join('');
      const draft=drag?.kind==='connection'&&drag.point?`<line class="canvas-draft" x1="${drag.start.x}" y1="${drag.start.y}" x2="${drag.point.x}" y2="${drag.point.y}"/>`:'';
      const coloredMarkers=model.edges.map((edge,i)=>edgeColor(edge)
        ? `<marker id="canvas-arrow-${index}-edge-${i}" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto-start-reverse"><path d="M0,0 L8,4 L0,8 Z" fill="${edgeColor(edge)}"/></marker>`
        : '').join('');
      diagram.innerHTML=`<svg class="mermaid-svg" viewBox="${pan.x} ${pan.y} ${width/zoom} ${height/zoom}" role="group" aria-label="Editable flowchart"><defs><marker id="canvas-arrow-${index}" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto-start-reverse"><path d="M0,0 L8,4 L0,8 Z" fill="var(--canvas-edge)"/></marker><marker id="canvas-arrow-${index}-selected" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto-start-reverse"><path d="M0,0 L8,4 L0,8 Z" fill="var(--canvas-accent)"/></marker>${coloredMarkers}</defs>${edges}${nodes}<g class="canvas-endpoints"></g>${draft}${drag?.kind==='marquee'?`<rect class="canvas-marquee" x="${Math.min(drag.point.x,drag.current.x)}" y="${Math.min(drag.point.y,drag.current.y)}" width="${Math.abs(drag.point.x-drag.current.x)}" height="${Math.abs(drag.point.y-drag.current.y)}"/>`:''}</svg>`;
      refreshEdgeSelection();
      positionContextTools();
      if(selected){const n=model.nodes.find(n=>n.id===selected);if(n){label.value=n.label;shape.value=n.shape;}}
    };
    const pageBackground=getComputedStyle(document.body).backgroundColor;
    if(pageBackground!=='rgba(0, 0, 0, 0)')block.style.setProperty('--canvas-board',pageBackground);
    const stage=document.createElement('div');
    stage.className='canvas-stage';
    diagram.before(stage);
    stage.append(diagram,dock,zoomBar,optionsPanel);
    dock.hidden=!editable();
    const toolbar=block.querySelector('.diagram-toolbar');
    edgeTools.classList.add('canvas-context-toolbar');nodeTools.classList.add('canvas-context-toolbar');
    stage.append(edgeTools,nodeTools);
    let toolbarDrag=null;
    edgeTools.addEventListener('pointerdown',event=>{
      if(event.button!==0||event.target!==edgeTools&&!toolbarGrip.contains(event.target))return;
      event.preventDefault();
      toolbarDrag={id:event.pointerId,x:event.clientX-edgeTools.offsetLeft,y:event.clientY-edgeTools.offsetTop};
      edgeTools.setPointerCapture(event.pointerId);
      edgeTools.dataset.dragging='true';
    });
    edgeTools.addEventListener('pointermove',event=>{
      if(toolbarDrag?.id!==event.pointerId)return;
      toolbarPosition={x:event.clientX-toolbarDrag.x,y:event.clientY-toolbarDrag.y};
      positionContextTools();
      toolbarPosition={x:edgeTools.offsetLeft,y:edgeTools.offsetTop};
    });
    edgeTools.addEventListener('lostpointercapture',()=>{
      toolbarDrag=null;
      delete edgeTools.dataset.dragging;
    });
    toolbarGrip.addEventListener('keydown',event=>{
      const direction={ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]}[event.key];
      if(!direction)return;
      event.preventDefault();
      toolbarPosition={x:edgeTools.offsetLeft+direction[0]*16,y:edgeTools.offsetTop+direction[1]*16};
      positionContextTools();
    });
    const options=document.createElement('details');options.className='canvas-options';options.contentEditable='false';
    const summary=document.createElement('summary');summary.textContent='Card tools';options.append(summary,tools);
    shape.addEventListener('change',()=>changeShape(shape.value));
    const paletteButton=document.createElement('button');paletteButton.type='button';paletteButton.className='canvas-shape-menu-button';paletteButton.innerHTML=window.AgentMDCanvasShapes.icon('rect')+'<span aria-hidden="true">⌄</span>';paletteButton.setAttribute('aria-label','Shapes and connectors');paletteButton.setAttribute('aria-expanded','false');
    const selectionPaletteButton=paletteButton.cloneNode(true);selectionPaletteButton.setAttribute('aria-label','Change shape or connector');nodeTools.prepend(selectionPaletteButton);
    shapePicker.after(paletteButton);
    for(const control of [nodeTools,edgeTools,optionsPanel])control.addEventListener('input',event=>event.stopPropagation());
    shapeMenu=document.createElement('div');shapeMenu.className='canvas-shape-palette';shapeMenu.contentEditable='false';shapeMenu.hidden=true;shapeMenu.setAttribute('role','dialog');shapeMenu.setAttribute('aria-label','Shapes and connectors');stage.append(shapeMenu);
    let expandedShapes=false;
    const closeShapeMenu=()=>{shapeMenu.hidden=true;paletteButton.setAttribute('aria-expanded','false');selectionPaletteButton.setAttribute('aria-expanded','false');};
    const iconButton=(name,kind,action)=>{
      const button=document.createElement('button');button.type='button';button.title=name;button.setAttribute('aria-label',name);button.innerHTML=window.AgentMDCanvasShapes.icon(kind);button.addEventListener('click',action);return button;
    };
    const renderShapeMenu=()=>{
      shapeMenu.replaceChildren();
      const connectors=document.createElement('div');connectors.className='canvas-shape-palette-group';
      for(const [name,kind,route,arrow] of [['Curved arrow','curve','curve','end'],['Straight arrow','straight','straight','end'],['Straight line','line','straight','none']]){
        if(rightAngleMode())break;
        const button=iconButton(name,kind,()=>{
          const edges=model.edges.filter((edge,i)=>selectedEdges.has(i)||i===selectedEdge);
          if(edges.length){mutate(()=>edges.forEach(edge=>{edge.route=route;edge.arrow=arrow;}));setTool('select');}
          else{newEdgeRoute=route;newEdgeArrow=arrow;setTool('connector');}
          closeShapeMenu();diagram.focus({preventScroll:true});
        });
        connectors.append(button);
      }
      const figures=document.createElement('div');figures.className='canvas-shape-palette-group';
      const basic=['rect','circle','diamond','triangle','invertedTriangle','pill','cylinder','table'];
      for(const [kind,name] of shapes.filter(([kind])=>expandedShapes||basic.includes(kind))){
        const button=iconButton(name,kind,()=>{changeShape(kind);closeShapeMenu();diagram.focus({preventScroll:true});});
        button.dataset.shape=kind;button.setAttribute('aria-pressed',String(selectedNode()?.shape===kind));figures.append(button);
      }
      const more=document.createElement('button');more.type='button';more.textContent=expandedShapes?'Fewer shapes':'More shapes';more.setAttribute('aria-expanded',String(expandedShapes));more.addEventListener('click',()=>{expandedShapes=!expandedShapes;renderShapeMenu();});
      if(connectors.childElementCount)shapeMenu.append(connectors);
      shapeMenu.append(figures,more);
    };
    const openShapeMenu=owner=>{
      const open=shapeMenu.hidden;closeShapeMenu();if(!open)return;
      renderShapeMenu();shapeMenu.hidden=false;owner.setAttribute('aria-expanded','true');
      const box=stage.getBoundingClientRect(),anchor=owner.getBoundingClientRect();
      shapeMenu.style.left=Math.max(8,Math.min(anchor.left-box.left,box.width-shapeMenu.offsetWidth-8))+'px';
      shapeMenu.style.top=Math.max(8,anchor.top-box.top-shapeMenu.offsetHeight-10)+'px';
    };
    paletteButton.addEventListener('click',()=>openShapeMenu(paletteButton));selectionPaletteButton.addEventListener('click',()=>openShapeMenu(selectionPaletteButton));
    document.addEventListener('pointerdown',event=>{
      if(!shapeMenu.contains(event.target)&&!event.target.closest('.canvas-shape-menu-button'))closeShapeMenu();
      if(!optionsPanel.contains(event.target)&&event.target!==optionsButton){optionsPanel.hidden=true;optionsButton.setAttribute('aria-expanded','false');}
    });
    const tableButton=iconButton('Add table','table',()=>{mutate(()=>createNode(center(),'table'));setTool('select');});tableButton.className='canvas-add-table';dock.insertBefore(tableButton,optionsButton);
    const changeTable=(id,kind,index=null)=>{
      const node=model.nodes.find(n=>n.id===id);if(!node?.table)return;
      mutate(()=>{
        const rh=node.h/node.table.length,cw=node.w/node.table[0].length;
        if(kind==='add-row'&&node.table.length<100){node.table.push(node.table[0].map(()=>''));node.h+=rh;node.y+=rh/2;}
        if(kind==='add-column'&&node.table[0].length<50){node.table.forEach(row=>row.push(''));node.w+=cw;node.x+=cw/2;}
        if(kind==='remove-row'&&node.table.length>1){node.table.splice(index,1);node.h-=rh;node.y-=rh/2;}
        if(kind==='remove-column'&&node.table[0].length>1){node.table.forEach(row=>row.splice(index,1));node.w-=cw;node.x-=cw/2;}
        tableSelection=null;
      });
    };
    const editTableCell=(id,row,column)=>{
      const node=model.nodes.find(n=>n.id===id),target=diagram.querySelector(`[data-node="${id}"] [data-cell-row="${row}"][data-cell-column="${column}"]`);
      if(!node?.table||!target||!editable())return;
      const bounds=target.getBoundingClientRect(),field=document.createElement('textarea');field.className='canvas-inline-label canvas-cell-editor';field.dir='auto';field.setAttribute('aria-label',`Edit row ${row+1}, column ${column+1}`);field.value=node.table[row][column];
      field.style.cssText=`position:fixed;left:${bounds.left}px;top:${bounds.top}px;width:${Math.max(60,bounds.width)}px;height:${Math.max(38,bounds.height)}px;z-index:50;font-size:${node.fontSize||14}px`;
      block.append(field);let finished=false;
      const finish=commit=>{if(finished)return;finished=true;const value=field.value;field.remove();if(commit&&value!==node.table[row][column])mutate(()=>node.table[row][column]=value);};
      field.addEventListener('input',event=>event.stopPropagation());field.addEventListener('keydown',event=>{event.stopPropagation();if(event.key==='Escape'||event.key==='Enter'&&!event.shiftKey){event.preventDefault();finish(event.key==='Enter');diagram.focus({preventScroll:true});}else if(event.key==='Tab'){event.preventDefault();const columns=node.table[0].length,count=node.table.length*columns,next=(row*columns+column+(event.shiftKey?-1:1)+count)%count;finish(true);editTableCell(id,Math.floor(next/columns),next%columns);}});
      field.addEventListener('blur',()=>finish(true));field.focus({preventScroll:true});field.select();
    };

    stage.after(options);block.appendChild(hint);
    area.addEventListener('input',()=>{
      model=parse(area.value);draw();
      if(model)refreshConversion();
      else{importCandidate=null;conversion.hidden=true;}
    });
    const pointFor=(event,matrix)=>new DOMPoint(event.clientX,event.clientY).matrixTransform(matrix);
    const attachmentAt=(event,point)=>{
      const hit=document.elementsFromPoint(event.clientX,event.clientY)
        .map(element=>element.closest('[data-node]')).find(Boolean);
      if(hit){
        const node=model.nodes.find(n=>n.id===hit.dataset.node);
        return {node,port:nearestDot(node,point)};
      }
      return null;
    };
    const moveRightAngleEnd=(edge,gesture,attachment)=>{
      const end=gesture.end,key=end+'Port',original=gesture.original;
      edge[end]=attachment?.node.id??original[end];
      edge[key]=attachment?.port??original[key];
      if(!edge[key])delete edge[key];
      const oldNode=model.nodes.find(n=>n.id===original[end]);
      const otherNode=model.nodes.find(n=>n.id===original[end==='from'?'to':'from']);
      const oldSide=connectorPort(oldNode,otherNode,original[key]);
      const port=attachment?.port;
      if(!attachment||edge[end]===original[end]&&port.x===oldSide.x&&port.y===oldSide.y){
        if(original.bends)edge.bends=original.bends;
      }else delete edge.bends;
    };
    const editLabel=(id,edgeIndex=null)=>{
      const isEdge=edgeIndex!==null;
      const item=isEdge?model?.edges[edgeIndex]:model?.nodes.find(n=>n.id===id);
      if(!item||!editable())return;
      const target=diagram.querySelector(isEdge?`[data-edge="${edgeIndex}"]`:`[data-node="${id}"]`);
      if(!target)return;
      const bounds=target.getBoundingClientRect();
      const field=document.createElement(isEdge?'input':'textarea');
      field.className='canvas-inline-label';
      field.value=item.label;
      field.setAttribute('aria-label',isEdge?'Edit connection label':'Edit card text');
      field.placeholder=isEdge?'Connection label':'Card text';
      const width=isEdge?Math.min(220,innerWidth-24):Math.max(100,bounds.width);
      const height=isEdge?38:Math.max(50,bounds.height);
      const label=target.querySelector('.canvas-edge-label');
      const matrix=label?.getScreenCTM();
      const anchorPoint=matrix?new DOMPoint(Number(label.getAttribute('x')),Number(label.getAttribute('y'))).matrixTransform(matrix):null;
      const left=anchorPoint?Math.max(12,Math.min(anchorPoint.x-width/2,innerWidth-width-12)):bounds.left;
      const top=anchorPoint?Math.max(8,Math.min(anchorPoint.y-height,innerHeight-height-8)):bounds.top;
      field.style.cssText=`position:fixed;left:${left}px;top:${top}px;width:${width}px;height:${height}px;z-index:30`;
      block.appendChild(field);
      let done=false;
      const finish=commit=>{
        if(done)return;
        done=true;
        const value=field.value.trim();
        field.remove();
        if(commit&&(isEdge||value)&&value!==item.label)mutate(()=>item.label=value);
      };
      field.addEventListener('input',event=>event.stopPropagation());
      field.addEventListener('keydown',event=>{
        event.stopPropagation();
        if(event.key==='Escape'||(event.key==='Enter'&&(isEdge||!event.shiftKey))){
          event.preventDefault();
          finish(event.key==='Enter');
          diagram.focus({preventScroll:true});
        }
      });
      field.addEventListener('blur',()=>finish(true));
      field.focus({preventScroll:true});
      field.select();
    };
    edgeAction.addEventListener('click',()=>editLabel(null,selectedEdge));
    const addCard=point=>{if(!editable()||!model)return;mutate(()=>createNode(point));editLabel(selected);};
    cardButton.addEventListener('click',()=>addCard(center()));
    diagram.addEventListener('dblclick',event=>{
      if(!editable()||!model)return;
      if(event.target.closest('[data-port],[data-endpoint],[data-segment],[data-resize],[data-table-add],[data-table-row],[data-table-column],[data-table-move]'))return;
      const hit=document.elementFromPoint(event.clientX,event.clientY);
      const id=event.target.closest('[data-node]')?.dataset.node||hit?.closest('[data-node]')?.dataset.node;
      const edge=event.target.closest('[data-edge]')||hit?.closest('[data-edge]');
      event.preventDefault();
      const cell=event.target.closest('[data-cell-row]')||hit?.closest('[data-cell-row]');
      if(id&&cell){editTableCell(id,Number(cell.dataset.cellRow),Number(cell.dataset.cellColumn));return;}
      if(id){editLabel(id);return;}
      if(edge){
        selectEdge(Number(edge.dataset.edge));
        editLabel(null,selectedEdge);
        return;
      }
      const matrix=diagram.querySelector('svg')?.getScreenCTM()?.inverse();
      if(matrix)addCard(pointFor(event,matrix));
    });
    window.agentMDInstallCanvasNavigation?.(diagram,{
      enabled:()=>Boolean(model),
      pan:(dx,dy)=>{
        const scale=diagram.querySelector('svg')?.getScreenCTM()?.a;if(!scale)return;
        pan.x+=dx/scale;pan.y+=dy/scale;draw();
      },
      zoom:(factor,point)=>{
        const matrix=diagram.querySelector('svg')?.getScreenCTM()?.inverse();
        if(matrix)zoomBy(factor,pointFor({clientX:point.x,clientY:point.y},matrix));
      },
      reset:()=>zoomBy(1/zoom),fit:()=>fitCards(),
      fitSelection:()=>fitCards(selectedNodes.size?model.nodes.filter(n=>selectedNodes.has(n.id)):selected?model.nodes.filter(n=>n.id===selected):model.nodes),
      arrowPan:event=>!editable()||(!selected&&!selectedNodes.size&&selectedEdge===null&&!selectedEdges.size&&!event.target.closest('[data-node]')),
      space:value=>{spaceHeld=value;}
    });
    diagram.addEventListener('pointerdown',event=>{
      if(!model)return;const svg=diagram.querySelector('svg');if(!svg)return;
      const matrix=svg.getScreenCTM().inverse(),point=pointFor(event,matrix),id=event.target.closest('[data-node]')?.dataset.node;
      diagram.focus({preventScroll:true});
      if(tool==='hand'||spaceHeld||event.button===1){event.preventDefault();drag={kind:'pan',matrix,point,initial:{...pan}};diagram.dataset.panning='true';diagram.setPointerCapture(event.pointerId);return;}
      if(!editable()||event.button!==0)return;event.preventDefault();
      const tableAdd=event.target.closest('[data-table-add]'),row=event.target.closest('[data-table-row]'),column=event.target.closest('[data-table-column]'),cell=event.target.closest('[data-cell-row]');
      if(tableAdd&&id){clearSelection();selected=id;selectedNodes.add(id);changeTable(id,'add-'+tableAdd.dataset.tableAdd);return;}
      if(id&&(row||column||cell)&&event.shiftKey){if(selectedNodes.has(id)){selectedNodes.delete(id);selected=selectedNodes.values().next().value??null;}else{if(selected)selectedNodes.add(selected);selectedNodes.add(id);selected=id;}tableSelection=null;refreshSelection();return;}
      if(id&&(row||column||(cell&&tool!=='connector'&&!diagram.dataset.connecting))){
        clearSelection();selected=id;selectedNodes.add(id);
        tableSelection=row?{id,kind:'row',index:Number(row.dataset.tableRow)}:column?{id,kind:'column',index:Number(column.dataset.tableColumn)}:{id,kind:'cell',row:Number(cell.dataset.cellRow),column:Number(cell.dataset.cellColumn)};
        refreshSelection();return;
      }
      tableSelection=null;
      const endpoint=event.target.closest('[data-endpoint]');
      if(endpoint){
        selectedEdge=Number(endpoint.dataset.edgeIndex);
        drag={kind:'endpoint',edge:selectedEdge,end:endpoint.dataset.endpoint,matrix,before:clone(),point,original:{...model.edges[selectedEdge]}};
        diagram.setPointerCapture(event.pointerId);return;
      }
      const segment=event.target.closest('[data-segment]');
      if(segment&&selectedEdge!==null){
        const geometry=edgeGeometry(model.edges[selectedEdge]);
        drag={kind:'segment',edge:selectedEdge,segment:Number(segment.dataset.segment),horizontal:segment.dataset.horizontal==='true',points:geometry.points.map(p=>({...p})),matrix,before:clone()};
        diagram.setPointerCapture(event.pointerId);return;
      }
      const port=event.target.closest('[data-port]');
      if(port){
        const from=model.nodes.find(n=>n.id===port.dataset.port);
        const fromPort=rightAngleMode()?{x:Number(port.dataset.sideX),y:Number(port.dataset.sideY)}:perimeter(from,point);
        const start=rightAngleMode()?dotPosition(from,fromPort):anchor(from,fromPort);
        drag={kind:'connection',from:from.id,fromPort,start,point,matrix,before:clone()};
        diagram.setPointerCapture(event.pointerId);draw();return;
      }
      if(tool==='shape'&&!id){mutate(()=>createNode(point,placementShape));setTool('select');return;}
      if((tool==='connector'||diagram.dataset.connecting)&&id){if(!connect){connect=id;hint.textContent='Select the destination node.';return;}if(connect!==id)mutate(()=>model.edges.push({from:connect,to:id,label:'',route:newEdgeRoute,arrow:newEdgeArrow}));connect=null;delete diagram.dataset.connecting;setTool('select');return;}
      const edge=event.target.closest('[data-edge]');
      if(edge){
        selectEdge(Number(edge.dataset.edge),event.shiftKey);
        if(!event.shiftKey&&event.target.matches('.canvas-edge-label')){
          const connector=model.edges[selectedEdge],geometry=edgeGeometry(connector);
          if(geometry){const anchorPoint=geometry.at(connector.labelT??.5);drag={kind:'label',edge:selectedEdge,geometry,matrix,before:clone(),point,offset:{x:anchorPoint.x-point.x,y:anchorPoint.y-point.y}};}
        }return;
      }
      if(!id){
        const nodes=event.shiftKey?new Set(selectedNodes):new Set(),edges=event.shiftKey?new Set(selectedEdges):new Set();
        if(event.shiftKey&&selected)nodes.add(selected);if(event.shiftKey&&selectedEdge!==null)edges.add(selectedEdge);
        if(!event.shiftKey)clearSelection();
        drag={kind:'marquee',matrix,point,current:point,nodes,edges};diagram.setPointerCapture(event.pointerId);draw();return;
      }
      if(event.shiftKey){
        if(selectedNodes.has(id)||selected===id){selectedNodes.delete(id);selected=selectedNodes.values().next().value??null;}
        else{if(selected)selectedNodes.add(selected);selectedNodes.add(id);selected=id;}
        refreshSelection();return;
      }
      if(!selectedNodes.has(id)){clearSelection();selectedNodes.add(id);}selected=id;
      drag={kind:event.target.closest('[data-resize]')?'resize':'node',id,before:clone(),matrix,point,
        screenStart:{x:event.clientX,y:event.clientY},
        origins:new Map(model.nodes.filter(n=>selectedNodes.has(n.id)).map(n=>[n.id,{x:n.x,y:n.y}])),
        bends:model.edges.map(e=>e.bends?.map(p=>({...p})))};
      // Preserve the native click target until the pointer starts moving the shape.
      refreshSelection();
    });
    document.addEventListener('pointermove',event=>{
      if(!drag)return;const point=pointFor(event,drag.matrix);
      if(drag.kind==='pan'){pan.x=drag.initial.x-(point.x-drag.point.x);pan.y=drag.initial.y-(point.y-drag.point.y);draw();return;}
      if(drag.kind==='marquee'){
        drag.current=point;const rect={x:Math.min(drag.point.x,point.x),y:Math.min(drag.point.y,point.y),w:Math.abs(point.x-drag.point.x),h:Math.abs(point.y-drag.point.y)};
        selectedNodes.clear();selectedEdges.clear();for(const id of drag.nodes)selectedNodes.add(id);for(const i of drag.edges)selectedEdges.add(i);
        for(const n of model.nodes)if(n.x+n.w/2>=rect.x&&n.x-n.w/2<=rect.x+rect.w&&n.y+n.h/2>=rect.y&&n.y-n.h/2<=rect.y+rect.h)selectedNodes.add(n.id);
        model.edges.forEach((edge,i)=>{const geometry=edgeGeometry(edge);if(geometry&&window.AgentMDCanvasGeometry.intersects(geometry,rect))selectedEdges.add(i);});
        selected=selectedNodes.values().next().value??null;selectedEdge=selectedEdges.values().next().value??null;draw();return;
      }
      if(drag.kind==='connection'){drag.point=point;draw();return;}
      if(drag.kind==='segment'){
        const points=drag.points.map(p=>({...p})),axis=drag.horizontal?'y':'x';points[drag.segment][axis]=point[axis];points[drag.segment+1][axis]=point[axis];
        const first=points[1],start=points[0],last=points.at(-2),end=points.at(-1),initial=drag.points;
        if(Math.abs(first.x-start.x)>.01&&Math.abs(first.y-start.y)>.01)points.splice(1,0,Math.abs(initial[1].x-initial[0].x)>=Math.abs(initial[1].y-initial[0].y)?{x:first.x,y:start.y}:{x:start.x,y:first.y});
        if(Math.abs(last.x-end.x)>.01&&Math.abs(last.y-end.y)>.01)points.splice(points.length-1,0,Math.abs(initial.at(-2).x-initial.at(-1).x)>=Math.abs(initial.at(-2).y-initial.at(-1).y)?{x:last.x,y:end.y}:{x:end.x,y:last.y});
        model.edges[drag.edge].bends=points.slice(1,-1);draw();return;
      }
      if(drag.kind==='label'){
        if(!drag.moved){if(Math.hypot(point.x-drag.point.x,point.y-drag.point.y)<3)return;drag.moved=true;diagram.setPointerCapture(event.pointerId);}
        const edge=model.edges[drag.edge];edge.labelT=drag.geometry.nearest({x:point.x+drag.offset.x,y:point.y+drag.offset.y});
        const label=drag.geometry.at(edge.labelT),text=diagram.querySelector(`[data-edge="${drag.edge}"] .canvas-edge-label`);
        text.setAttribute('x',label.x);text.setAttribute('y',label.y-8);positionContextTools();return;
      }
      if(drag.kind==='endpoint'){
        const edge=model.edges[drag.edge];
        if(rightAngleMode()){
          if(!drag.moved&&Math.hypot(point.x-drag.point.x,point.y-drag.point.y)<3)return;
          drag.moved=true;
          moveRightAngleEnd(edge,drag,attachmentAt(event,point));
        }else{
          const node=model.nodes.find(n=>n.id===edge[drag.end]);
          edge[drag.end+'Port']=perimeter(node,point);
        }
        draw();return;
      }
      const node=model.nodes.find(n=>n.id===drag.id);if(!node)return;
      if(!drag.moved){
        if(Math.hypot(event.clientX-drag.screenStart.x,event.clientY-drag.screenStart.y)<3)return;
        drag.moved=true;
        diagram.setPointerCapture(event.pointerId);
      }
      if(drag.kind==='resize'){node.w=Math.max(node.shape==='table'?120:80,Math.abs(point.x-node.x)*2);node.h=Math.max(node.shape==='table'?node.table.length*28:50,Math.abs(point.y-node.y)*2);}
      else{
        const dx=point.x-drag.point.x,dy=point.y-drag.point.y;
        for(const n of model.nodes){const origin=drag.origins.get(n.id);if(origin){n.x=origin.x+dx;n.y=origin.y+dy;}}
        model.edges.forEach((edge,i)=>{if(drag.bends[i]&&drag.origins.has(edge.from)&&drag.origins.has(edge.to))edge.bends=drag.bends[i].map(p=>({x:p.x+dx,y:p.y+dy}));});
      }draw();
    });
    const finish=event=>{if(!drag)return;const gesture=drag;drag=null;delete diagram.dataset.panning;if(gesture.kind==='marquee'){draw();return;}if(gesture.kind==='pan'||(['label','node','resize'].includes(gesture.kind)&&!gesture.moved))return;
      const point=pointFor(event,gesture.matrix),hit=document.elementFromPoint(event.clientX,event.clientY)?.closest('[data-node]')?.dataset.node;
      if(gesture.kind==='connection'&&Math.hypot(point.x-gesture.start.x,point.y-gesture.start.y)<4){draw();return;}
      if(gesture.kind==='connection'){
        const attachment=rightAngleMode()?attachmentAt(event,point):null;
        let target=attachment?.node??model.nodes.find(n=>n.id===hit);
        if(!target||target.id===gesture.from)target=createNode(point);
        const toPort=rightAngleMode()?(attachment?.node===target?attachment.port:connectorPort(target,gesture.start)):perimeter(target,gesture.start);
        model.edges.push({from:gesture.from,to:target.id,label:'',route:newEdgeRoute,arrow:newEdgeArrow,fromPort:gesture.fromPort,toPort});
      }
      if(gesture.kind==='endpoint'){
        const edge=model.edges[gesture.edge];
        if(rightAngleMode()){
          if(gesture.moved)moveRightAngleEnd(edge,gesture,attachmentAt(event,point));
        }else{
          const node=model.nodes.find(n=>n.id===hit);
          if(node){edge[gesture.end]=node.id;edge[gesture.end+'Port']=perimeter(node,point);}
        }
      }
      if(clone()!==gesture.before){undo.push(gesture.before);redo=[];publish();}else draw();
    };
    document.addEventListener('pointerup',finish);
    document.addEventListener('pointercancel',()=>{
      if(!drag)return;
      delete diagram.dataset.panning;
      if(drag.before)model=JSON.parse(drag.before);
      drag=null;
      draw();
    });
    diagram.addEventListener('keydown',event=>{if(event.target.matches('input,textarea'))return;if(!editable()||!model)return;
      if(event.key==='Enter'&&event.target.closest('[data-table-add]')){event.preventDefault();changeTable(event.target.closest('[data-node]').dataset.node,'add-'+event.target.closest('[data-table-add]').dataset.tableAdd);return;}
      if(event.metaKey||event.ctrlKey){if(event.key.toLowerCase()==='z'){event.preventDefault();history(!event.shiftKey);}return;}
      if(event.key==='Escape'){clearSelection();shapeMenu.hidden=true;optionsPanel.hidden=true;connect=null;setTool('select');draw();return;}
      if(event.key==='Enter'&&tableSelection?.kind==='cell'){event.preventDefault();editTableCell(tableSelection.id,tableSelection.row,tableSelection.column);return;}
      if(['Delete','Backspace'].includes(event.key)){event.preventDefault();removeSelected();return;}
      const mode={v:'select',h:'hand',s:'shape',c:'connector'}[event.key.toLowerCase()];if(mode){event.preventDefault();setTool(mode);return;}
      if(event.key==='Enter'&&selectedEdge!==null){event.preventDefault();editLabel(null,selectedEdge);return;}
      const id=event.target.closest('[data-node]')?.dataset.node;if(id&&!selectedNodes.has(id)){clearSelection();selected=id;selectedNodes.add(id);}const n=model.nodes.find(n=>n.id===selected);if(!n)return;if(event.key==='Enter'){event.preventDefault();editLabel(n.id);return;}const steps={ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]};if(steps[event.key]){event.preventDefault();mutate(()=>{const dx=steps[event.key][0]*(event.shiftKey?10:1),dy=steps[event.key][1]*(event.shiftKey?10:1);for(const node of model.nodes)if(node.id===selected||selectedNodes.has(node.id)){node.x+=dx;node.y+=dy;}for(const edge of model.edges)if(edge.bends&&selectedNodes.has(edge.from)&&selectedNodes.has(edge.to))edge.bends=edge.bends.map(p=>({x:p.x+dx,y:p.y+dy}));});diagram.focus({preventScroll:true});}});

    diagram.addEventListener('auxclick',event=>{if(event.button===1)event.preventDefault();});
    setTool('select');
    if(isStandalone()||model?.nodes.some(n=>n.x-(n.w||160)/2<0||n.y-(n.h||70)/2<0||n.x+(n.w||160)/2>boardWidth()||n.y+(n.h||70)/2>boardHeight()))fitCards();else draw();
    let previousHeight=boardHeight(),wasStandalone=isStandalone();
    const observer=new ResizeObserver(()=>{
      const height=boardHeight(),standalone=isStandalone();
      if(standalone!==wasStandalone){
        wasStandalone=standalone;previousHeight=height;
        if(model)fitCards();
        return;
      }
      if(Math.abs(height-previousHeight)<.01)return;
      pan.y+=(previousHeight-height)/(2*zoom);
      previousHeight=height;
      if(model)draw();
    });
    observer.observe(diagram);
    refreshConversion();
  });
  document.addEventListener('agentmd-diagrams-created',install);
  install();
})();
