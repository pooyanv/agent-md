(() => {
  const escape=value=>String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
  const shape=(node,props)=>{
    const w=node.w||160,h=node.h||70,x=-w/2,y=-h/2;
    if(node.shape==='circle')return `<ellipse rx="${w/2}" ry="${h/2}" ${props}/>`;
    if(node.shape==='diamond')return `<polygon points="0,${y} ${w/2},0 0,${h/2} ${x},0" ${props}/>`;
    if(node.shape==='triangle')return `<polygon points="0,${y} ${w/2},${h/2} ${x},${h/2}" ${props}/>`;
    if(node.shape==='invertedTriangle')return `<polygon points="${x},${y} ${w/2},${y} 0,${h/2}" ${props}/>`;
    if(node.shape==='hexagon')return `<polygon points="${x+w*.2},${y} ${w*.3},${y} ${w/2},0 ${w*.3},${h/2} ${x+w*.2},${h/2} ${x},0" ${props}/>`;
    if(node.shape==='parallelogram')return `<polygon points="${x+w*.18},${y} ${w/2},${y} ${w*.32},${h/2} ${x},${h/2}" ${props}/>`;
    if(node.shape==='cylinder'){
      const r=Math.min(14,h*.18);
      return `<path d="M ${x} ${y+r} C ${x} ${y-r/2} ${w/2} ${y-r/2} ${w/2} ${y+r} L ${w/2} ${h/2-r} C ${w/2} ${h/2+r/2} ${x} ${h/2+r/2} ${x} ${h/2-r} Z" ${props}/><path d="M ${x} ${y+r} C ${x} ${y+r*2.5} ${w/2} ${y+r*2.5} ${w/2} ${y+r}" fill="none" stroke="${node.color?'var(--shape-border)':'var(--canvas-border)'}"/>`;
    }
    return `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${['round','pill'].includes(node.shape)?Math.min(w,h)/2:node.shape==='table'?12:8}" ${props}/>`;
  };
  const label=(node,ink)=>{
    const size=node.fontSize||14,width=(node.w||160)-24,capacity=Math.max(1,Math.floor(width/(size*.57)));
    const lines=[];
    for(const line of node.label.split('\n')){
      let current='';
      for(const word of line.split(' ')){
        if(current.length+word.length+1>capacity&&current){lines.push(current);current='';}
        current+=(current?' ':'')+word;
      }lines.push(current);
    }
    const count=Math.max(1,Math.floor(((node.h||70)-12)/(size*1.25))),shown=lines.slice(0,count);
    if(lines.length>count)shown[shown.length-1]=shown.at(-1).slice(0,Math.max(1,capacity-1))+'…';
    const first=-(shown.length-1)*size*.625+size*.35;
    return `<text class="canvas-node-label" text-anchor="middle" fill="${ink}" style="font:${size}px 'Inter Local','AzarMehr DS2',sans-serif;font-weight:${node.bold?700:400};pointer-events:none">${shown.map((line,i)=>`<tspan x="0" y="${first+i*size*1.25}">${escape(line)}</tspan>`).join('')}</text>`;
  };
  const table=(node,ink,selection,editable)=>{
    const rows=node.table||[['',''],['',''],['','']],count=rows[0].length,w=node.w,h=node.h,rh=h/rows.length,cw=w/count;
    const selected=selection?.id===node.id?selection:null;
    const body=rows.map((row,r)=>`<tr>${row.map((cell,c)=>`<td dir="auto" role="gridcell" tabindex="${editable?0:-1}" data-cell-row="${r}" data-cell-column="${c}" class="${selected&&(selected.kind==='row'&&selected.index===r||selected.kind==='column'&&selected.index===c||selected.kind==='cell'&&selected.row===r&&selected.column===c)?'selected-cell':''}" aria-label="Row ${r+1}, column ${c+1}: ${escape(cell)}">${escape(cell)||'<br>'}</td>`).join('')}</tr>`).join('');
    let handles='';
    if(editable){
      handles=`<g class="canvas-table-move" role="button" tabindex="0" aria-label="Move table" data-table-move="true"><rect x="${-w/2-22}" y="${-h/2-22}" width="22" height="22" rx="4" fill="var(--canvas-card)"/><text x="${-w/2-11}" y="${-h/2-7}" text-anchor="middle">⠿</text></g>`+rows.map((row,r)=>`<g class="canvas-table-selector" role="button" tabindex="0" aria-label="Select row ${r+1}" data-table-row="${r}"><rect x="${-w/2-20}" y="${-h/2+r*rh}" width="20" height="${rh}" fill="transparent"/><text x="${-w/2-10}" y="${-h/2+(r+.5)*rh+4}" text-anchor="middle">⋮</text></g>`).join('')+
        rows[0].map((cell,c)=>`<g class="canvas-table-selector" role="button" tabindex="0" aria-label="Select column ${c+1}" data-table-column="${c}"><rect x="${-w/2+c*cw}" y="${-h/2-20}" width="${cw}" height="20" fill="transparent"/><text x="${-w/2+(c+.5)*cw}" y="${-h/2-6}" text-anchor="middle">⋯</text></g>`).join('')+
        `<g class="canvas-table-add canvas-table-add-column" role="button" tabindex="0" aria-label="Add canvas table column" data-table-add="column"><rect class="canvas-table-hit" x="${w/2+1}" y="${-h/2}" width="28" height="${h}"/><rect class="canvas-table-plus" x="${w/2+4}" y="-10" width="20" height="20" rx="5"/><text x="${w/2+14}" y="5" text-anchor="middle">+</text></g>`+
        `<g class="canvas-table-add canvas-table-add-row" role="button" tabindex="0" aria-label="Add canvas table row" data-table-add="row"><rect class="canvas-table-hit" x="${-w/2}" y="${h/2+1}" width="${w}" height="28"/><rect class="canvas-table-plus" x="-10" y="${h/2+4}" width="20" height="20" rx="5"/><text x="0" y="${h/2+19}" text-anchor="middle">+</text></g>`;
    }
    return `<foreignObject class="canvas-table-object" x="${-w/2}" y="${-h/2}" width="${w}" height="${h}"><div xmlns="http://www.w3.org/1999/xhtml" class="canvas-grid" style="color:${ink};font-size:${node.fontSize||14}px;font-weight:${node.bold?700:400}"><table role="grid">${body}</table></div></foreignObject>${handles}`;
  };
  const icons={
    rect:'<rect x="5" y="5" width="22" height="22" rx="2"/>',circle:'<circle cx="16" cy="16" r="11"/>',diamond:'<path d="M16 3 29 16 16 29 3 16Z"/>',triangle:'<path d="M16 4 29 27H3Z"/>',invertedTriangle:'<path d="M3 5H29L16 28Z"/>',round:'<rect x="4" y="7" width="24" height="18" rx="8"/>',pill:'<rect x="3" y="8" width="26" height="16" rx="8"/>',cylinder:'<ellipse cx="16" cy="7" rx="10" ry="4"/><path d="M6 7v18c0 6 20 6 20 0V7M6 24c0 6 20 6 20 0"/>',hexagon:'<path d="M9 4h14l7 12-7 12H9L2 16Z"/>',parallelogram:'<path d="M10 5h20l-8 22H2Z"/>',table:'<rect x="3" y="5" width="26" height="22" rx="3"/><path d="M3 12h26M3 19h26M16 5v22"/>',orthogonal:'<path d="M5 28V13q0-5 5-5h17M21 2l6 6-6 6"/>',curve:'<path d="M5 28C5 6 27 28 27 5M21 10l6-5 3 8"/>',straight:'<path d="M5 27 27 5M17 5h10v10"/>',line:'<path d="M5 27 27 5"/>'
  };
  const icon=kind=>`<svg viewBox="0 0 32 32" width="28" height="28" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true">${icons[kind]||icons.rect}</svg>`;
  window.AgentMDCanvasShapes={shape,label,table,icon};
})();
