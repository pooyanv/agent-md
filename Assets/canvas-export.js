(() => {
  const visual = [
    "fill", "fill-opacity", "fill-rule", "stroke", "stroke-width", "stroke-opacity",
    "stroke-dasharray", "stroke-dashoffset", "stroke-linecap", "stroke-linejoin",
    "marker-start", "marker-mid", "marker-end", "opacity", "display", "visibility",
    "color", "font-family", "font-size", "font-weight", "font-style", "text-anchor",
    "dominant-baseline", "alignment-baseline", "direction", "white-space"
  ];
  const html = [
    "box-sizing", "width", "height", "padding", "margin", "overflow",
    "border-collapse", "border-spacing", "border-width", "border-style", "border-color",
    "background-color", "vertical-align", "text-align", "line-height",
    "table-layout", "overflow-wrap", "word-break", "justify-content", "align-items"
  ];
  const controls = ".canvas-selection,.canvas-port,.canvas-resize,.canvas-endpoints,.canvas-edge-hit,.canvas-draft,.canvas-marquee,.canvas-table-move,.canvas-table-selector,.canvas-table-add";
  const xml = "http://www.w3.org/2000/svg";
  const part = (tag,attributes,text) => {
    const node = document.createElementNS(xml,tag);
    for (const [name,value] of Object.entries(attributes)) node.setAttribute(name,value);
    if (text !== undefined) node.textContent = text;
    return node;
  };
  // Replace Canvas's HTML tables with SVG objects so they also work in vector editors.
  const vectorTable = (object,index) => {
    const frame = object.getBoundingClientRect();
    const x = object.x.baseVal.value, y = object.y.baseVal.value;
    const width = object.width.baseVal.value, height = object.height.baseVal.value;
    if (!frame.width || !frame.height) return null;
    const toX = value=>x+(value-frame.left)*width/frame.width;
    const toY = value=>y+(value-frame.top)*height/frame.height;
    const clipId = "agentmd-export-table-"+index;
    const clip = part("clipPath",{id:clipId});
    clip.append(part("rect",{x,y,width,height}));
    const group = part("g",{"clip-path":`url(#${clipId})`});
    group.append(clip);
    const range = document.createRange();
    for (const cell of object.querySelectorAll("td")) {
      const box = cell.getBoundingClientRect();
      if (box.top >= frame.bottom) continue;
      const css = getComputedStyle(cell);
      group.append(part("rect",{x:toX(box.left),y:toY(box.top),
        width:box.width*width/frame.width,height:box.height*height/frame.height,fill:"none",
        stroke:css.borderLeftColor,"stroke-width":parseFloat(css.borderLeftWidth)}));
      const text = cell.firstChild;
      if (text?.nodeType !== Node.TEXT_NODE) continue;
      const lines = new Map(), rtl = css.direction === "rtl";
      let offset = 0;
      for (const character of text.data) {
        range.setStart(text,offset);
        offset += character.length;
        range.setEnd(text,offset);
        const rect = range.getClientRects()[0];
        if (!rect || rect.top >= box.bottom || rect.top >= frame.bottom || character === "\n") continue;
        const key = Math.round(rect.top * 10);
        if (!lines.has(key)) lines.set(key,{left:rect.left,right:rect.right,top:rect.top,text:""});
        const line = lines.get(key);
        line.left = Math.min(line.left,rect.left);
        line.right = Math.max(line.right,rect.right);
        line.text += character;
      }
      const baseline = parseFloat(css.fontSize)*.9;
      for (const line of lines.values()) {
        group.append(part("text",{x:toX(rtl ? line.right : line.left),y:toY(line.top)+baseline,
          direction:rtl ? "rtl" : "ltr","text-anchor":"start",fill:css.color,
          "font-family":css.fontFamily,"font-size":css.fontSize,"font-weight":css.fontWeight,
          "xml:space":"preserve"},line.text));
      }
    }
    return group;
  };
  window.agentMDCanvasExport = async (index, format) => {
    const block = document.querySelectorAll(".mermaid-block")[index];
    if (!block) throw new Error("The diagram is no longer open.");
    const source = block.querySelector(".diagram-editor").value + "\n";
    if (format === "mermaid") return {source};
    await document.fonts.ready;
    const svg = block.querySelector(".mermaid-diagram svg");
    const box = svg?.getBBox();
    if (!box || !box.width || !box.height) throw new Error("Render the diagram before exporting.");
    const padding = 18;
    const width = Math.ceil(box.width + 2 * padding);
    const height = Math.ceil(box.height + 2 * padding);
    const selected = [...svg.querySelectorAll(".selected,.selected-cell")].map(node=>[node,node.getAttribute("class")]);
    for (const [node] of selected) node.classList.remove("selected","selected-cell");
    let clone;
    try {
      clone = svg.cloneNode(true);
      const originals = [svg,...svg.querySelectorAll("*")];
      [clone,...clone.querySelectorAll("*")].forEach((node,i)=>{
        const original = originals[i];
        if (node.matches("script,style") || node.closest(controls)) return;
        const css = getComputedStyle(original);
        const properties = node.namespaceURI === xml ? visual : [...visual,...html];
        for (const property of properties) {
          let value = css.getPropertyValue(property);
          if (property.startsWith("marker-") && value.startsWith("url")) {
            const id = value.match(/#([^)'"]+)['"]?\)$/)?.[1];
            value = id ? `url(#${id.replace(/^(canvas-arrow-\d+)-selected$/, "$1")})` : "none";
          }
          if (value) node.style.setProperty(property,value);
        }
        for (const attr of [...node.attributes]) if (/^on/i.test(attr.name)) node.removeAttribute(attr.name);
        node.removeAttribute("tabindex");
      });
      const tables = [...svg.querySelectorAll("foreignObject.canvas-table-object")];
      clone.querySelectorAll("foreignObject.canvas-table-object").forEach((object,index)=>{
        const replacement = vectorTable(tables[index],index);
        if (replacement) object.replaceWith(replacement);
      });
    } finally {
      for (const [node,classes] of selected) node.setAttribute("class",classes);
    }
    clone.querySelectorAll(`${controls}, script, iframe, object, embed`).forEach(node=>node.remove());
    clone.removeAttribute("class");
    clone.removeAttribute("style");
    clone.setAttribute("xmlns",xml);
    clone.setAttribute("width",width);
    clone.setAttribute("height",height);
    clone.setAttribute("viewBox",`${box.x-padding} ${box.y-padding} ${width} ${height}`);
    const background = document.createElementNS(xml,"rect");
    background.setAttribute("x",box.x-padding);
    background.setAttribute("y",box.y-padding);
    background.setAttribute("width",width);
    background.setAttribute("height",height);
    const color = getComputedStyle(block).getPropertyValue("--canvas-board").trim() || getComputedStyle(document.body).backgroundColor;
    background.setAttribute("fill",color);
    clone.prepend(background);
    return {svg:new XMLSerializer().serializeToString(clone),width,height};
  };
  const install = () => document.querySelectorAll(".mermaid-block").forEach((block,index)=>{
    const bridge = window.webkit?.messageHandlers?.exportCanvas;
    const toolbar = block.querySelector(".diagram-toolbar");
    if (!bridge || !toolbar || toolbar.querySelector(".canvas-export")) return;
    const picker = document.createElement("select");
    picker.className = "canvas-export";
    picker.setAttribute("aria-label","Export diagram");
    picker.add(new Option("Export…",""));
    for (const [label,value] of [["SVG","svg"],["PDF","pdf"],["Mermaid code","mermaid"],["PNG","png"],["HTML","html"]]) {
      picker.add(new Option(label,value));
    }
    picker.addEventListener("change",()=>{
      const format = picker.value;
      picker.value = "";
      if (format) bridge.postMessage({index,format,generation:Number(document.body.dataset.previewGeneration)});
    });
    toolbar.append(picker);
  });
  document.addEventListener("agentmd-diagrams-created",install);
  install();
})();
