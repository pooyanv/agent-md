(() => {
  const registrations=new WeakMap(), bound=new WeakSet();
  let hovered=null, held=null;
  const entry=board=>(registrations.get(board)||[]).findLast(item=>!item.enabled||item.enabled());
  const field=target=>target?.closest?.('input,textarea,select,[role=textbox]');
  const release=()=>{
    held?.space?.(false);
    if(held?.board)delete held.board.dataset.spacePan;
    held=null;
  };
  const point=(board,x,y)=>{
    const rect=board.getBoundingClientRect();
    return {x:Number.isFinite(x)?x:rect.left+rect.width/2,y:Number.isFinite(y)?y:rect.top+rect.height/2};
  };
  window.agentMDInstallCanvasNavigation=(board,options)=>{
    const items=registrations.get(board)||[];items.push({...options,board});registrations.set(board,items);
    board.tabIndex=0;
    board.setAttribute('aria-label','Canvas. Space and drag to pan. Pinch to zoom. Command plus or minus to zoom. Shift 1 to fit.');
    if(bound.has(board))return;
    bound.add(board);
    board.addEventListener('pointerenter',()=>{hovered=board;});
    board.addEventListener('pointerleave',()=>{if(hovered===board)hovered=null;});
    board.addEventListener('wheel',event=>{
      const current=entry(board);if(!current||field(event.target))return;
      event.preventDefault();
      const unit=event.deltaMode===1?16:event.deltaMode===2?board.clientHeight:1;
      if(event.ctrlKey||event.metaKey){
        if(!board.dataset.nativeGesture)current.zoom(Math.exp(-event.deltaY*unit*.008),point(board,event.clientX,event.clientY));
      }else current.pan((event.deltaX+(event.shiftKey?event.deltaY:0))*unit,(event.shiftKey?0:event.deltaY)*unit);
    },{passive:false});
    let lastScale=1;
    board.addEventListener('gesturestart',event=>{if(!entry(board))return;event.preventDefault();lastScale=1;});
    board.addEventListener('gesturechange',event=>{
      const current=entry(board);if(!current)return;event.preventDefault();
      if(event.scale>0 && !board.dataset.nativeGesture)current.zoom(event.scale/lastScale,point(board,event.clientX,event.clientY));
      lastScale=event.scale;
    });
    board.addEventListener('gestureend',event=>{if(entry(board))event.preventDefault();lastScale=1;});
  };
  document.addEventListener('keydown',event=>{
    if(event.defaultPrevented||event.isComposing||field(event.target))return;
    const board=event.target.closest?.('.mermaid-diagram')||hovered;
    if(!board?.isConnected)return;
    if(event.target.isContentEditable && !board.contains(event.target))return;
    const current=entry(board);if(!current)return;
    const key=event.key.toLowerCase();let action;
    if(event.code==='Space'||event.key===' '){
      event.preventDefault();event.stopPropagation();
      if(held!==current)release();held=current;board.dataset.spacePan='true';current.space?.(true);return;
    }
    if((event.metaKey||event.ctrlKey)&&!event.altKey){
      if(key==='+'||key==='=')action=()=>current.zoom(1.25,point(board));
      else if(key==='-'||key==='_')action=()=>current.zoom(.8,point(board));
      else if(key==='0')action=current.reset;
    }else if(!event.altKey){
      if(key==='+'||key==='=')action=()=>current.zoom(1.25,point(board));
      else if(key==='-')action=()=>current.zoom(.8,point(board));
      else if(key==='0')action=current.reset;
      else if(event.shiftKey&&(key==='1'||key==='!'||event.code==='Digit1'))action=current.fit;
      else if(event.shiftKey&&(key==='2'||key==='@'||event.code==='Digit2'))action=current.fitSelection||current.fit;
      else if(current.arrowPan?.(event) && ['ArrowLeft','ArrowRight','ArrowUp','ArrowDown'].includes(event.key)){
        const step=event.shiftKey?160:40;
        const delta={ArrowLeft:[-step,0],ArrowRight:[step,0],ArrowUp:[0,-step],ArrowDown:[0,step]}[event.key];
        action=()=>current.pan(...delta);
      }
    }
    if(action){event.preventDefault();event.stopPropagation();action();}
  },true);
  document.addEventListener('keyup',event=>{if(event.code==='Space'||event.key===' ')release();},true);
  window.addEventListener('blur',release);
  document.addEventListener('visibilitychange',()=>{if(document.hidden)release();});
  const at=(x,y)=>{
    const board=document.elementFromPoint(x,y)?.closest('.mermaid-diagram');
    return board&&entry(board);
  };
  window.agentMDCanvasMagnify=(factor,x,y)=>{
    const current=at(x,y);if(!current)return false;
    current.board.dataset.nativeGesture='true';
    clearTimeout(current.gestureTimer);
    current.gestureTimer=setTimeout(()=>delete current.board.dataset.nativeGesture,150);
    current.zoom(Math.max(.1,factor),{x,y});return true;
  };
  window.agentMDCanvasSmartMagnify=(x,y)=>{
    const current=at(x,y);if(!current)return false;
    current.smartActual=!current.smartActual;
    (current.smartActual?current.reset:current.fit)();return true;
  };
})();
