(() => {
  const distance=(a,b)=>Math.hypot(b.x-a.x,b.y-a.y);
  const clean=points=>points.filter((p,i)=>!i||distance(p,points[i-1])>.01);
  const cardinal=(from,towards)=>Math.abs(towards.x-from.x)>=Math.abs(towards.y-from.y)
    ?{x:Math.sign(towards.x-from.x)||1,y:0}:{x:0,y:Math.sign(towards.y-from.y)||1};
  const orthogonalize=points=>{
    const result=[points[0]];
    for(const point of points.slice(1)){
      const last=result.at(-1);
      if(Math.abs(point.x-last.x)>.01&&Math.abs(point.y-last.y)>.01)result.push({x:point.x,y:last.y});
      result.push(point);
    }
    return clean(result);
  };
  const orthogonalPoints=(curve,edge)=>{
    const [start,first,second,end]=curve,u=cardinal(start,first),v=cardinal(end,second);
    if(edge.bends?.length){
      const middle=edge.bends.map(p=>({...p}));
      if(u.x)middle[0].y=start.y;else middle[0].x=start.x;
      const entry=middle[0],exit=middle.at(-1);
      if(v.x)exit.y=end.y;else exit.x=end.x;
      const leavesFromDot=(entry.x-start.x)*u.x+(entry.y-start.y)*u.y>0.01;
      const approachesToDot=(exit.x-end.x)*v.x+(exit.y-end.y)*v.y>0.01;
      if(leavesFromDot&&approachesToDot)return orthogonalize([start,...middle,end]);
    }
    const a={x:start.x+u.x*32,y:start.y+u.y*32},b={x:end.x+v.x*32,y:end.y+v.y*32};
    if(u.x&&v.x){
      const x=u.x===v.x?(u.x>0?Math.max(a.x,b.x)+48:Math.min(a.x,b.x)-48):(a.x+b.x)/2;
      return clean([start,a,{x,y:a.y},{x,y:b.y},b,end]);
    }
    if(u.y&&v.y){
      const y=u.y===v.y?(u.y>0?Math.max(a.y,b.y)+48:Math.min(a.y,b.y)-48):(a.y+b.y)/2;
      return clean([start,a,{x:a.x,y},{x:b.x,y},b,end]);
    }
    return clean([start,a,u.x?{x:b.x,y:a.y}:{x:a.x,y:b.y},b,end]);
  };
  const roundedPath=points=>{
    let path=`M ${points[0].x} ${points[0].y}`;
    for(let i=1;i<points.length-1;i++){
      const a=points[i-1],p=points[i],b=points[i+1],before=distance(a,p),after=distance(p,b);
      const r=Math.min(12,before/2,after/2);
      if(!r)continue;
      const u={x:p.x-(p.x-a.x)*r/before,y:p.y-(p.y-a.y)*r/before};
      const v={x:p.x+(b.x-p.x)*r/after,y:p.y+(b.y-p.y)*r/after};
      path+=` L ${u.x} ${u.y} Q ${p.x} ${p.y} ${v.x} ${v.y}`;
    }
    const end=points.at(-1);return path+` L ${end.x} ${end.y}`;
  };
  const polyline=points=>{
    const lengths=points.slice(1).map((p,i)=>distance(points[i],p)),total=lengths.reduce((a,b)=>a+b,0)||1;
    const at=t=>{
      let remaining=Math.max(0,Math.min(1,t))*total;
      for(let i=0;i<lengths.length;i++){
        if(remaining<=lengths[i]||i===lengths.length-1){const f=lengths[i]?remaining/lengths[i]:0;return{x:points[i].x+(points[i+1].x-points[i].x)*f,y:points[i].y+(points[i+1].y-points[i].y)*f};}
        remaining-=lengths[i];
      }
      return points.at(-1);
    };
    const nearest=point=>{
      let best=Infinity,position=0,passed=0;
      lengths.forEach((length,i)=>{
        const a=points[i],b=points[i+1],dx=b.x-a.x,dy=b.y-a.y;
        const fraction=length?Math.max(0,Math.min(1,((point.x-a.x)*dx+(point.y-a.y)*dy)/(length*length))):0;
        const projected={x:a.x+fraction*dx,y:a.y+fraction*dy},delta=distance(projected,point);
        if(delta<best){best=delta;position=(passed+fraction*length)/total;}
        passed+=length;
      });return position;
    };
    return {at,nearest};
  };
  const geometry=(curve,edge,route,curvePoint,nearestCurvePosition)=>{
    if(route==='orthogonal'){
      const points=orthogonalPoints(curve,edge),{at,nearest}=polyline(points);
      const handles=points.slice(1,-2).flatMap((a,j)=>{
        const i=j+1,b=points[i+1];if(distance(a,b)<18)return [];
        return[{index:i,x:(a.x+b.x)/2,y:(a.y+b.y)/2,horizontal:Math.abs(a.y-b.y)<.1}];
      });
      return {points,path:roundedPath(points),at,nearest,handles,start:points[0],end:points.at(-1)};
    }
    const [a,b,c,d]=curve;
    if(route==='straight'){const points=[a,d];return {points,path:`M ${a.x} ${a.y} L ${d.x} ${d.y}`,...polyline(points),handles:[],start:a,end:d};}
    return {path:`M ${a.x} ${a.y} C ${b.x} ${b.y}, ${c.x} ${c.y}, ${d.x} ${d.y}`,at:t=>curvePoint(curve,t),nearest:p=>nearestCurvePosition(curve,p),handles:[],start:a,end:d};
  };
  const segmentHits=(a,b,r)=>{
    let lo=0,hi=1;const dx=b.x-a.x,dy=b.y-a.y;
    for(const [p,q] of [[-dx,a.x-r.x],[dx,r.x+r.w-a.x],[-dy,a.y-r.y],[dy,r.y+r.h-a.y]]){
      if(!p){if(q<0)return false;continue;}const t=q/p;
      if(p<0)lo=Math.max(lo,t);else hi=Math.min(hi,t);if(lo>hi)return false;
    }return true;
  };
  const intersects=(geometry,rect)=>{
    const samples=geometry.points||Array.from({length:41},(_,i)=>geometry.at(i/40));
    return samples.slice(1).some((point,i)=>segmentHits(samples[i],point,rect));
  };
  window.AgentMDCanvasGeometry={geometry,intersects};
})();
