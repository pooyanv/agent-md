(() => {
  const portable = document.body.classList.contains("portable-markdown");
  const bridge = (markdown, original) => {
    const payload = {updated:markdown, generation:Number(document.body.dataset.previewGeneration)};
    if (original !== undefined) payload.original = original;
    window.webkit?.messageHandlers?.previewEdited?.postMessage(payload);
    const source = document.getElementById("agentmd-source");
    if (source) source.textContent = JSON.stringify([markdown]);
  };
  const escapeHTML = (value) => String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
  const refreshCanvasLayout = () => {
    if (!document.body.querySelector(":scope > .mermaid-block")) {
      document.body.classList.remove("standalone-canvas");
      return;
    }
    const content = [...document.body.childNodes].filter(node => {
      if (node.nodeType === Node.TEXT_NODE) return node.textContent.trim().length > 0;
      if (node.nodeType !== Node.ELEMENT_NODE || node.matches('script, style, link, .slash-command-menu')) return false;
      return !node.matches('p, div, br') || node.matches('.mermaid-block') ||
        node.textContent.trim().length > 0 || Boolean(node.querySelector('img, hr, table'));
    });
    document.body.classList.toggle('standalone-canvas', content.length === 1 && Boolean(content[0].matches?.('.mermaid-block')));
  };
  let diagramSerial = 0;
  const mermaid = window.mermaid;
  mermaid?.initialize({
    startOnLoad: false,
    securityLevel: 'strict',
    suppressErrorRendering: true,
    maxTextSize: 500000,
    theme: document.body.matches('.dark,.evening,.un8-dark') ? 'dark' : 'default'
  });
  const renderMermaidBlocks = (onlyBlock, afterRender) => {
    if (!onlyBlock) refreshCanvasLayout();
    (onlyBlock ? [onlyBlock] : document.querySelectorAll(".mermaid-block")).forEach(async (block) => {
      if (block.dataset.visualCanvas === 'true') return;
      const source = block.querySelector(".mermaid-source")?.textContent.trim();
      const target = block.querySelector(".mermaid-diagram");
      if (source === undefined || !target) return;
      const ticket = String(++diagramSerial);
      target.dataset.renderTicket = ticket;
      const current = () => target.isConnected && target.dataset.renderTicket === ticket &&
        block.dataset.visualCanvas !== 'true';
      block.classList.remove("mermaid-error");
      target.replaceChildren();
      try {
        if (!mermaid) throw new Error("Mermaid renderer is unavailable.");
        const {svg} = await mermaid.render(`agentmd-diagram-${ticket}`, source);
        if (!current()) return;
        target.innerHTML = svg;
        target.querySelector("svg").classList.add("mermaid-svg");
        afterRender?.();
        target.dispatchEvent(new Event('agentmd-mermaid-rendered'));
      } catch (error) {
        if (!current()) return;
        target.textContent = `Cannot render this diagram: ${error.message || error}`;
        block.classList.add("mermaid-error");
      }
    });
  };
  const pendingDiagrams = new Map();
  const installDiagramControls = () => {
    document.querySelectorAll(".mermaid-block").forEach((block, index) => {
      if (block.querySelector(".diagram-toolbar")) return;
      const diagram = block.querySelector(".mermaid-diagram");
      const original = block.querySelector(".mermaid-source");
      const bar = document.createElement("div");
      bar.className = "diagram-toolbar";
      bar.contentEditable = "false";
      const label = document.createElement("span"); label.textContent = "Mermaid"; bar.appendChild(label);
      const button = (title, action) => {
        const control = document.createElement("button"); control.type = "button"; control.textContent = title;
        control.setAttribute("aria-label", title); control.addEventListener("click", action); bar.appendChild(control); return control;
      };
      const area = document.createElement("textarea");
      area.className = "diagram-editor"; area.value = original.textContent.trimEnd(); area.hidden = true;
      area.setAttribute("aria-label", "Mermaid source"); area.spellcheck = false;
      let scale = 1;
      const zoom = () => { const svg = diagram.querySelector("svg"); if (svg) { svg.style.width = `${scale * 100}%`; svg.style.maxWidth = "none"; } };
      diagram.contentEditable='false';
      let spacePan=false,panGesture=null;
      const ordinary=()=>block.dataset.visualCanvas!=='true' && Boolean(diagram.querySelector('svg'));
      const zoomAt=(factor,point)=>{
        const rect=diagram.getBoundingClientRect(),old=scale;
        const x=diagram.scrollLeft+point.x-rect.left,y=diagram.scrollTop+point.y-rect.top;
        scale=Math.max(.1,Math.min(64,scale*factor));zoom();
        diagram.scrollLeft=x*scale/old-point.x+rect.left;
        diagram.scrollTop=y*scale/old-point.y+rect.top;
      };
      const actualSize=()=>{
        const svg=diagram.querySelector('svg');if(!svg)return;
        scale=Math.max(.1,Math.min(64,svg.viewBox.baseVal.width/Math.max(1,diagram.clientWidth)));zoom();
      };
      window.agentMDInstallCanvasNavigation?.(diagram,{
        enabled:ordinary,pan:(x,y)=>{diagram.scrollLeft+=x;diagram.scrollTop+=y;},zoom:zoomAt,
        reset:actualSize,fit:()=>{scale=1;zoom();diagram.scrollLeft=0;diagram.scrollTop=0;},
        arrowPan:()=>true,space:value=>{spacePan=value;}
      });
      diagram.addEventListener('pointerdown',event=>{
        if(!ordinary())return;diagram.focus({preventScroll:true});
        if(!spacePan&&event.button!==1)return;
        event.preventDefault();panGesture={x:event.clientX,y:event.clientY,left:diagram.scrollLeft,top:diagram.scrollTop};
        diagram.dataset.panning='true';diagram.setPointerCapture(event.pointerId);
      });
      diagram.addEventListener('pointermove',event=>{
        if(!panGesture)return;
        diagram.scrollLeft=panGesture.left+panGesture.x-event.clientX;
        diagram.scrollTop=panGesture.top+panGesture.y-event.clientY;
      });
      const stopPan=()=>{panGesture=null;delete diagram.dataset.panning;};
      diagram.addEventListener('pointerup',stopPan);diagram.addEventListener('pointercancel',stopPan);
      diagram.addEventListener('lostpointercapture',stopPan);
      diagram.addEventListener('auxclick',event=>{if(ordinary()&&event.button===1)event.preventDefault();});
      button("−", () => { scale = Math.max(.1, scale / 1.5); zoom(); });
      button("+", () => { scale = Math.min(64, scale * 1.5); zoom(); });
      button("Fit", () => { scale = 1; zoom(); });
      button("Actual size", () => {
        const svg=diagram.querySelector('svg');
        if(svg){scale=Math.max(1,svg.viewBox.baseVal.width/Math.max(1,diagram.clientWidth));zoom();}
      });
      const edit = button((document.body.isContentEditable || document.body.dataset.diagramEditable === "true") ? "Edit source" : "View source", () => { area.hidden = !area.hidden; edit.setAttribute("aria-expanded", String(!area.hidden)); if (!area.hidden) area.focus(); });
      edit.setAttribute("aria-expanded", "false");
      area.readOnly = !(document.body.isContentEditable || document.body.dataset.diagramEditable === "true");
      area.addEventListener("keydown", (event) => { event.stopPropagation(); });
      area.addEventListener("input", (event) => {
        event.stopPropagation();
        original.textContent = area.value + "\n";
        // Let the canvas decide whether this source is still visually editable.
        queueMicrotask(() => renderMermaidBlocks(block, zoom));
        const edit = {index, source:area.value, generation:Number(document.body.dataset.previewGeneration)}; pendingDiagrams.set(index, edit);
        clearTimeout(area.syncTimer);
        if (document.body.dataset.rapidNotes === "true") {
          window.webkit?.messageHandlers?.mermaidEdited?.postMessage(edit);
          pendingDiagrams.delete(index);
        } else {
          area.syncTimer = setTimeout(() => {
            window.webkit?.messageHandlers?.mermaidEdited?.postMessage(edit);
            pendingDiagrams.delete(index);
          }, 160);
        }
      });
      block.prepend(bar); block.appendChild(area);
    });
  };
  const codeLanguages = {
    json: "JSON", html: "HTML", htm: "HTML", xml: "XML",
    python: "Python", py: "Python",
    javascript: "JavaScript", js: "JavaScript", jsx: "JSX", mjs: "JavaScript", cjs: "JavaScript",
    typescript: "TypeScript", ts: "TypeScript", tsx: "TSX",
    swift: "Swift", bash: "Bash", shell: "Shell", sql: "SQL"
  };
  const codeToken = (type, value) => `<span class="code-token-${type}">${escapeHTML(value)}</span>`;
  const highlightTokens = (source, pattern) => {
    let offset = 0;
    const output = [];
    for (const match of source.matchAll(pattern)) {
      const type = Object.keys(match.groups).find((name) => match.groups[name] !== undefined);
      output.push(escapeHTML(source.slice(offset, match.index)), codeToken(type, match[0]));
      offset = match.index + match[0].length;
    }
    output.push(escapeHTML(source.slice(offset)));
    return output.join("");
  };
  const jsonTokens = /(?<key>"(?:\\.|[^"\\])*"(?=\s*:))|(?<string>"(?:\\.|[^"\\])*")|(?<number>-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|(?<literal>\b(?:true|false|null)\b)|(?<punctuation>[{}\[\],:])/g;
  const pythonTokens = /(?<comment>#[^\n]*)|(?<string>(?:\b(?:fr|rf|br|rb|[rubf]))?(?:"""(?:\\[\s\S]|(?!""")[^\\])*"""|'''(?:\\[\s\S]|(?!''')[^\\])*'''|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'))|(?<number>\b(?:0[xob][\da-f_]+|\d[\d_]*(?:\.[\d_]*)?(?:e[+-]?[\d_]+)?j?)\b)|(?<keyword>\b(?:and|as|assert|async|await|break|class|continue|def|del|elif|else|except|False|finally|for|from|global|if|import|in|is|lambda|None|nonlocal|not|or|pass|raise|return|True|try|while|with|yield)\b)|(?<name>\b[A-Za-z_]\w*(?=\s*\())|(?<operator>[+*/%<>=!&|^~@-]+)|(?<punctuation>[{}()[\].,:;])/g;
  const scriptTokens = /(?<comment>\/\/[^\n]*|\/\*[\s\S]*?(?:\*\/|$))|(?<string>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\[\s\S]|[^`\\])*`)|(?<number>\b(?:0[xX][\da-fA-F_]+|0[bBoO][\d_]+|\d[\d_]*(?:\.[\d_]*)?(?:[eE][+-]?[\d_]+)?n?)\b)|(?<keyword>\b(?:async|await|break|case|catch|class|const|continue|debugger|default|delete|do|else|export|extends|false|finally|for|from|function|if|import|in|instanceof|let|new|null|of|return|static|super|switch|this|throw|true|try|typeof|undefined|var|void|while|with|yield|interface|type|enum|public|private|readonly)\b)|(?<name>\b[A-Za-z_$][\w$]*(?=\s*\())|(?<operator>[+*/%<>=!?&|^~-]+)|(?<punctuation>[{}()[\].,:;])/g;
  const otherCodeTokens = /(?<comment>\/\/[^\n]*|#[^\n]*)|(?<string>"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')|(?<number>\b\d+(?:\.\d+)?\b)|(?<keyword>\b(?:let|var|func|return|if|else|for|while|class|import|select|from|where|echo)\b)|(?<operator>[+*/%<>=!&|^~-]+)|(?<punctuation>[{}()[\].,:;])/gi;
  const highlightMarkup = (source) => {
    const nodes = /<!--[\s\S]*?(?:-->|$)|<!DOCTYPE\b[^>]*>|<\/?[A-Za-z][\w:.-]*(?:"[^"]*"|'[^']*'|[^'">])*>|&(?:#x?[0-9a-f]+|[a-z][\w]*);/gi;
    const tagTokens = /(?<name>^<\/?[\w:.-]+)|(?<string>"[^"]*"|'[^']*'|(?<==)[^\s"'=<>\x60]+)|(?<key>[^\s"'=<>/]+)|(?<punctuation>\/?[>]|=)/g;
    let offset = 0;
    const output = [];
    for (const match of source.matchAll(nodes)) {
      const tag = match[0];
      output.push(escapeHTML(source.slice(offset, match.index)));
      if (tag.startsWith("<!")) output.push(codeToken(tag.startsWith("<!--") ? "comment" : "keyword", tag));
      else if (tag.startsWith("&")) output.push(codeToken("string", tag));
      else output.push(highlightTokens(tag, tagTokens));
      offset = match.index + tag.length;
    }
    output.push(escapeHTML(source.slice(offset)));
    return output.join("");
  };
  const codeLanguage = (pre) => [...pre.classList].find((name) => name.startsWith("language-"))?.slice(9) || "";
  const detectCodeLanguage = source => {
    const value = source.trim();
    if (/^[{\[]/.test(value)) {
      try { JSON.parse(value); return "json"; } catch {}
    }
    if (/^(?:<!doctype html|<!--|<[a-z][\w:-]*(?:\s[^<>]*|)\s*\/?>)/i.test(value)) return "html";
    if (/^\s*(?:def\s+\w+\s*\(|from\s+[\w.]+\s+import\s|(?:if|for|while|class)\s+[^\n]+:\s*$)/m.test(value)) return "python";
    if (/^\s*(?:import SwiftUI\b|(?:public\s+)?struct\s+\w+\s*:\s*View\b)/m.test(value)) return "swift";
    if (/^#![^\n]*\b(?:bash|zsh|sh)\b/.test(value)) return "bash";
    if (/^(?:SELECT\s+[\s\S]+?\s+FROM\s|INSERT\s+INTO\s|CREATE\s+TABLE\s|UPDATE\s+\S+\s+SET\s)/i.test(value)) return "sql";
    if (/^\s*(?:export\s+)?(?:interface\s+\w+\s*\{|type\s+\w+\s*=)/m.test(value)) return "typescript";
    if (/=>|^\s*(?:(?:export\s+)?(?:async\s+)?function\s+\w+\s*\(|(?:const|let|var)\s+[\w$]+\s*=)|\bconsole\.log\s*\(/m.test(value)) return "javascript";
    return "";
  };
  const displayedCodeLanguage = pre => codeLanguage(pre) || pre.dataset.detectedLanguage || "";
  const highlightedCode = (language, source) => {
    if (["html", "htm", "xml"].includes(language)) return highlightMarkup(source);
    if (language === "json") return highlightTokens(source, jsonTokens);
    if (["py", "python"].includes(language)) return highlightTokens(source, pythonTokens);
    if (["js", "javascript", "jsx", "mjs", "cjs", "ts", "typescript", "tsx"].includes(language)) return highlightTokens(source, scriptTokens);
    if (codeLanguages[language]) return highlightTokens(source, otherCodeTokens);
    return escapeHTML(source);
  };
  const highlightCode = (pre, language, source) => {
    pre.dataset.detectedLanguage = language ? "" : detectCodeLanguage(source);
    language ||= pre.dataset.detectedLanguage;
    pre.parentElement.dataset.codeLanguage = codeLanguages[language] || "Plain text";
    if (codeLanguages[language]) pre.innerHTML = highlightedCode(language, source);
    else pre.textContent = source;
  };
  const codeLayoutObserver = new ResizeObserver(entries => {
    for (const {target} of entries) updateCodeLineNumbers(target);
  });
  const updateCodeLineNumbers = pre => {
    const gutter = pre.parentElement.querySelector(".code-line-gutter");
    if (!gutter || pre.hidden) return;
    const frame = pre.getBoundingClientRect();
    const card = pre.parentElement.getBoundingClientRect();
    const style = getComputedStyle(pre);
    const lineHeight = parseFloat(style.lineHeight);
    const origin = frame.top - card.top - pre.parentElement.clientTop + parseFloat(style.paddingTop);
    if (!lineHeight || !frame.width) return;
    const lines = codeSource(pre).split("\n").length;
    const offsets = [origin];
    if (style.whiteSpace !== "pre") {
      const range = document.createRange();
      const walk = document.createTreeWalker(pre, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
      const lineTop = rect => {
        if (!rect) return offsets.at(-1);
        const row = Math.round((rect.top - frame.top - parseFloat(style.paddingTop)) / lineHeight);
        return Math.max(offsets.at(-1), origin + row * lineHeight);
      };
      const measure = (node, start) => {
        range.setStart(node, start);
        range.setEnd(node, start + 1);
        return lineTop(range.getClientRects()[0]);
      };
      let atStart = true;
      for (let node; (node = walk.nextNode());) {
        if (node.nodeName === "BR") {
          offsets.push(lineTop(node.getClientRects()[0]) + lineHeight);
          atStart = true;
          continue;
        }
        if (node.nodeType !== Node.TEXT_NODE) continue;
        for (let start = 0; start < node.length;) {
          const end = node.data.indexOf("\n", start);
          if (atStart) offsets[offsets.length - 1] = measure(node, start);
          atStart = end >= 0;
          if (!atStart) break;
          const previous = end > start ? measure(node, end - 1) : offsets.at(-1);
          offsets.push(previous + lineHeight);
          start = end + 1;
        }
      }
    }
    offsets.length = Math.min(offsets.length, lines);
    while (offsets.length < lines) offsets.push(offsets.at(-1) + lineHeight);
    const layout = offsets.join(",") + ":" + lineHeight;
    if (layout === gutter.dataset.layout) return;
    gutter.dataset.layout = layout;
    pre.parentElement.style.setProperty("--line-digits", String(lines).length);
    const fragment = document.createDocumentFragment();
    for (const [index, y] of offsets.entries()) {
      const label = document.createElement("span");
      label.textContent = index + 1;
      label.style.top = `${y}px`;
      label.style.lineHeight = `${lineHeight}px`;
      fragment.append(label);
    }
    gutter.replaceChildren(fragment);
  };
  const installCodeControls = pre => {
    const card = pre.parentElement;
    if (card.querySelector(".code-line-gutter")) return;
    card.contentEditable = "false";
    if (editable()) pre.contentEditable = "plaintext-only";
    const gutter = document.createElement("div");
    gutter.className = "code-line-gutter";
    gutter.contentEditable = "false";
    gutter.setAttribute("aria-hidden", "true");
    const toolbar = document.createElement("div");
    toolbar.className = "code-actions";
    toolbar.contentEditable = "false";
    const copy = card.querySelector(".copy-code");
    const wrap = document.createElement("button");
    wrap.type = "button";
    wrap.contentEditable = "false";
    wrap.className = "code-wrap-toggle";
    wrap.textContent = "Wrap";
    wrap.setAttribute("aria-label", "Wrap code in this block");
    const wrapped = () => card.dataset.wrap ? card.dataset.wrap === "on" : document.body.classList.contains("code-soft-wrap");
    const refresh = () => {
      const table = card.querySelector(".inline-json-grid");
      wrap.setAttribute("aria-pressed", String(table ? table.classList.contains("wrap") : wrapped()));
      wrap.setAttribute("aria-label", table ? "Wrap text in this table" : "Wrap code in this block");
    };
    card.addEventListener("agentmd-wrap-restored", refresh);
    wrap.addEventListener("mousedown", event => event.preventDefault());
    wrap.addEventListener("click", () => {
      const table = card.querySelector(".inline-json-grid");
      if (table) card.dataset.tableWrap = table.classList.toggle("wrap") ? "on" : "off";
      else {
        card.dataset.wrap = wrapped() ? "off" : "on";
        updateCodeLineNumbers(pre);
      }
      refresh();
    });
    refresh();
    toolbar.append(wrap, copy);
    card.append(toolbar, gutter);
    codeLayoutObserver.observe(pre);
  };
  const installCodeLanguageMenu = (pre) => {
    if (!editable() || pre.parentElement.querySelector(".code-language-menu")) return;
    const select = document.createElement("select");
    select.className = "code-language-menu";
    select.contentEditable = "false";
    select.setAttribute("aria-label", "Code block language");
    const language = codeLanguage(pre);
    const canonical = Object.keys(codeLanguages).find((key) => codeLanguages[key] === codeLanguages[language]) || "text";
    const options = ["auto", "text", "html", "javascript", "python", "json"];
    if (!options.includes(canonical)) options.push(canonical);
    for (const value of options) select.add(new Option(value === "auto"
      ? (pre.dataset.detectedLanguage ? "Auto · " + codeLanguages[pre.dataset.detectedLanguage] : "Auto")
      : codeLanguages[value] || "Plain text", value));
    select.value = language ? canonical : "auto";
    pre.before(select);
  };
  const codeFenceLine = (lines, blockIndex) => {
    let inside = false;
    for (let index = 0; index < lines.length; index++) {
      const line = lines[index];
      if (!line.startsWith("```") && !line.startsWith("[code]") && !line.startsWith("[/code]")) continue;
      if (!inside && !["mermaid", "gherkin", "feature"].includes(line.slice(3).trim().toLowerCase()) && blockIndex-- === 0) return index;
      inside = !inside;
    }
    return -1;
  };
  const text = (node) => node.textContent.replace(/\u00a0/g, " ").trim();
  const editorInfrastructure = "script, style, link, .slash-command-menu, .agentmd-hex-picker";
  const inline = (node) => {
    if (node.nodeType === Node.TEXT_NODE) return node.parentElement?.matches("[data-agentmd-caret]") ? node.nodeValue.replaceAll("\u200b", "") : node.nodeValue;
    if (node.matches?.(editorInfrastructure) || node.matches?.(".table-select-row,.table-select-column,.table-column-resize")) return "";
    if (node.dataset?.mdSource !== undefined) return node.dataset.mdSource;
    const value = [...node.childNodes].map(inline).join("");
    if (node.tagName === "IMG" || node.tagName === "A") {
      const image = node.tagName === "IMG";
      const label = image ? node.getAttribute("alt") ?? "" : value;
      const url = (image ? node.dataset.markdownSrc ?? node.getAttribute("src") :
        node.dataset.markdownHref ?? node.getAttribute("href")) || "";
      const destination = /\s/.test(url) ? `<${url}>` : url;
      const title = node.getAttribute("title");
      const suffix = title ? (title.includes('"') && !title.includes("'") ? ` '${title}'` : ` "${title}"`) : "";
      return `${image ? "!" : ""}[${label}](${destination}${suffix})`;
    }
    if (node.hasAttribute?.("data-md-literal-tag")) {
      const tag = node.tagName.toLowerCase();
      return `<${tag}>${value}</${tag}>`;
    }
    if (node.tagName === "DEL" || node.tagName === "S") return `~~${value}~~`;
    if (node.tagName === "MARK") return `==${value}==`;
    if (node.tagName === "SUB") return `~${value}~`;
    if (node.tagName === "SUP") return `^${value}^`;
    if (node.tagName === "STRONG" || node.tagName === "B") return `**${value}**`;
    if (node.tagName === "EM" || node.tagName === "I") return `_${value}_`;
    if (node.tagName === "CODE") return `\`${text(node)}\``;
    if (node.tagName === "BR") return "\n";
    return value;
  };
  const featureMarkup = (source) => {
    let docFence = "";
    const lines = source.split("\n").map(line => {
      const trimmed = line.trimStart();
      const fence = trimmed.match(/^(?:"""|```)/)?.[0];
      let kind = "";
      let value = escapeHTML(line);
      if (docFence || fence) {
        kind = "gherkin-docstring";
        if (docFence === fence) docFence = "";
        else if (!docFence && fence) docFence = fence;
      } else if (trimmed.startsWith("|")) kind = "gherkin-table";
      else if (trimmed.startsWith("#")) kind = "gherkin-comment";
      else if (trimmed.startsWith("@")) kind = "gherkin-tag";
      else {
        const match = line.match(/^([ \t]*)((?:Feature|Rule|Background|Scenario Outline|Scenario Template|Scenario|Examples|Example):|(?:Given|When|Then|And|But|\*)[ \t]+)(.*)$/i);
        if (match) {
          kind = /^feature:/i.test(match[2]) ? "gherkin-feature" : /^(scenario|rule|example:)/i.test(match[2]) ? "gherkin-scenario" : "gherkin-step";
          value = escapeHTML(match[1]) + '<span class="gherkin-keyword">' + escapeHTML(match[2]) + "</span>" + escapeHTML(match[3]);
        }
      }
      return `<div class="gherkin-line ${kind}">${value || "<br>"}</div>`;
    });
    return `<div class="gherkin-document">${lines.join("")}</div>`;
  };
  const formatFeatureAttachments = (feature) => {
    for (const line of [...feature.children]) {
      if (!line.isConnected) continue;
      if (line.matches(".gherkin-table")) {
        const table = document.createElement("table");
        table.className = "gherkin-grid";
        line.before(table);
        let cursor = line;
        while (cursor?.matches(".gherkin-table")) {
          const next = cursor.nextElementSibling;
          const raw = cursor.textContent;
          const match = raw.match(/^([ \t]*\|)(.*)(\|[ \t]*)$/);
          if (!match) break;
          const row = table.insertRow();
          row.dataset.prefix = match[1];
          row.dataset.suffix = match[3];
          const cells = match[2].split(/((?<!\\)(?:\\\\)*)\|/);
          for (let index = 0; index < cells.length; index += 2) {
            row.insertCell().textContent = cells[index] + (cells[index + 1] || "");
          }
          cursor.remove();
          cursor = next;
        }
        if (!table.rows.length) table.remove();
      } else if (line.matches(".gherkin-docstring")) {
        const pre = document.createElement("pre");
        pre.className = "gherkin-attachment";
        line.before(pre);
        const lines = [];
        let cursor = line;
        while (cursor?.matches(".gherkin-docstring") || cursor?.matches(".gherkin-empty") && cursor.nextElementSibling?.matches(".gherkin-docstring")) {
          const next = cursor.nextElementSibling;
          lines.push(cursor.textContent);
          cursor.remove();
          cursor = next;
        }
        pre.textContent = lines.join("\n");
      }
    }
  };
  const featureSource = (feature) => [...feature.childNodes].map(node => {
    if (node.nodeType === Node.TEXT_NODE) return node.nodeValue;
    if (node.matches(".gherkin-grid")) {
      return [...node.rows].map(row => row.dataset.prefix +
        [...row.cells].map(cell => cell.textContent.replace(/\n/g, " ").replace(/((?<!\\)(?:\\\\)*)\|/g, "$1\\|")).join("|") +
        row.dataset.suffix).join("\n");
    }
    if (node.matches("br") || (node.childNodes.length === 1 && node.firstChild.nodeName === "BR")) return "";
    return node.innerText;
  }).join("\n");
  const inlineJSONSource = new WeakMap();
  const codeSource = pre => inlineJSONSource.get(pre) ?? (pre.childNodes.length === 1 && pre.firstChild.nodeName === "BR" ? "" : pre.innerText);
  const closeJSONTable = wrapper => {
    wrapper.querySelector(".inline-json-grid")?.remove();
    wrapper.classList.remove("show-json-grid");
    const pre = wrapper.querySelector("pre");
    inlineJSONSource.delete(pre);
    pre.hidden = false;
    const toggle = wrapper.querySelector(".json-table-toggle");
    if (toggle) { toggle.textContent = "Table"; toggle.setAttribute("aria-expanded", "false"); }
    wrapper.dispatchEvent(new Event("agentmd-wrap-restored"));
  };
  const installLinkedJSON = pre => {
    if (portable) return;
    const card = pre.parentElement;
    const toolbar = card.querySelector(".code-actions");
    const handler = window.webkit?.messageHandlers?.openLinkedJSON;
    if (!toolbar || !handler) return;
    let button = toolbar.querySelector(".json-tool-open");
    const source = displayedCodeLanguage(pre) === "json" ? codeSource(pre) : "";
    const large = source.length >= 4096 || source.split("\n", 40).length === 40;
    let valid = false;
    if (large) {
      try { JSON.parse(source); valid = true; } catch {}
    }
    if (!valid) { button?.remove(); return; }
    if (button) return;
    button = document.createElement("button");
    button.type = "button";
    button.className = "json-tool-open";
    button.textContent = "Open";
    button.title = "Open in JSON to Table";
    button.setAttribute("aria-label", button.title);
    button.addEventListener("mousedown", event => event.preventDefault());
    button.addEventListener("click", () => {
      const raw = timer ? markdown() : JSON.parse(document.getElementById("agentmd-source").textContent)[0];
      const index = [...document.querySelectorAll(".code-wrap")].indexOf(card);
      const line = codeFenceLine(raw.split("\n"), index);
      if (line < 0) return;
      handler.postMessage({line, source:codeSource(pre), generation:Number(document.body.dataset.previewGeneration)});
    });
    toolbar.querySelector(".copy-code").before(button);
  };
  const installJSONToggle = pre => {
    if (portable) return;
    const wrapper = pre.parentElement;
    const existing = wrapper.querySelector(".json-table-toggle");
    if (displayedCodeLanguage(pre) !== "json") { if (existing) { closeJSONTable(wrapper); existing.remove(); } return; }
    if (existing) return;
    const button = document.createElement("button");
    button.type = "button";
    button.className = "json-table-toggle";
    button.contentEditable = "false";
    button.textContent = "Table";
    button.setAttribute("aria-expanded", "false");
    button.addEventListener("click", () => {
      if (wrapper.classList.contains("show-json-grid")) { closeJSONTable(wrapper); return; }
      const source = codeSource(pre);
      const panel = document.createElement("div");
      panel.className = "inline-json-grid";
      panel.classList.toggle("wrap", wrapper.dataset.tableWrap !== "off");
      panel.contentEditable = "false";
      const render = value => {
        panel.replaceChildren(window.agentMDJSONGrid(value, "", editable() ? updated => {
          const next = JSON.stringify(updated, null, 2);
          inlineJSONSource.set(pre, next);
          highlightCode(pre, codeLanguage(pre), next);
          render(updated);
          installLinkedJSON(pre);
          sync();
        } : undefined));
      };
      try { render(JSON.parse(source)); }
      catch (error) { panel.textContent = "Cannot display JSON. " + error.message; }
      inlineJSONSource.set(pre, source);
      pre.hidden = true;
      pre.after(panel);
      wrapper.classList.add("show-json-grid");
      button.textContent = "Code";
      button.setAttribute("aria-expanded", "true");
      wrapper.dispatchEvent(new Event("agentmd-wrap-restored"));
    });
    const toolbar = wrapper.querySelector(".code-actions");
    toolbar.querySelector(".code-wrap-toggle").after(button);
  };
  const preparePastedBlocks = () => {
    document.querySelectorAll(".code-wrap pre").forEach(pre => {
      if (!portable && ["gherkin", "feature"].includes(codeLanguage(pre))) {
        const feature = document.createElement("div");
        feature.className = "gherkin-block";
        feature.dataset.language = codeLanguage(pre);
        feature.innerHTML = featureMarkup(pre.textContent.replace(/\n$/, ""));
        pre.parentElement.replaceWith(feature);
      } else {
        if (!pre.parentElement.querySelector(".code-line-gutter")) {
          const content = pre.textContent;
          highlightCode(pre, codeLanguage(pre), pre.parentElement.hasAttribute("data-code-language") ? content : content.replace(/\n$/, ""));
        }
        installCodeLanguageMenu(pre);
        installCodeControls(pre);
        installJSONToggle(pre);
        installLinkedJSON(pre);
      }
    });
    document.querySelectorAll(".gherkin-document").forEach(formatFeatureAttachments);
  };
  const tableWidths = node => {
    const widths = (node.dataset.columnWidths || "").split(",").map(Number);
    return widths.length === node.rows[0]?.cells.length && widths.every(width => Number.isInteger(width) && width > 0) &&
      widths.reduce((total, width) => total + width, 0) === 10000 ? widths : [];
  };
  const applyTableWidths = (node, widths) => {
    let group = node.querySelector("colgroup");
    if (!group) {
      group = document.createElement("colgroup");
      group.contentEditable = "false";
      node.prepend(group);
    }
    group.replaceChildren(...widths.map(width => {
      const col = document.createElement("col");
      col.style.width = `${width / 100}%`;
      return col;
    }));
    node.dataset.columnWidths = widths.join(",");
  };
  let activeTable, openTableSettings;
  const tableRefresh = new WeakMap();
  const hasHeaderRow = table => !table.matches("[data-vertical-headers],[data-no-headers]");
  const hasHeaderColumn = table => table.matches("[data-vertical-headers],[data-row-headers]");
  const updateTableHeaders = (table, headerRow, headerColumn) => {
    table.toggleAttribute("data-row-headers", headerRow && headerColumn);
    table.toggleAttribute("data-vertical-headers", !headerRow && headerColumn);
    table.toggleAttribute("data-no-headers", !headerRow && !headerColumn);
    for (const row of table.rows) {
      for (const cell of [...row.cells]) {
        const scope = row.rowIndex === 0 && headerRow ? "col" : cell.cellIndex === 0 && headerColumn ? "row" : "";
        let updated = cell;
        const tag = scope ? "TH" : "TD";
        if (cell.tagName !== tag) {
          updated = document.createElement(tag);
          for (const {name, value} of cell.attributes) updated.setAttribute(name, value);
          updated.append(...cell.childNodes);
          cell.replaceWith(updated);
        }
        if (scope) updated.scope = scope;
        else updated.removeAttribute("scope");
      }
    }
  };
  document.addEventListener("pointerdown", event => {
    if (openTableSettings && !openTableSettings.contains(event.target)) openTableSettings.open = false;
    if (activeTable && !activeTable.tools.contains(event.target) &&
        !activeTable.wrapper.contains(event.target.closest(".table-select-row,.table-select-column")))
      activeTable.dismiss();
  });
  document.addEventListener("keydown", event => {
    if (event.key === "Escape" && openTableSettings?.open) {
      openTableSettings.open = false;
      openTableSettings.querySelector("summary").focus();
      event.preventDefault();
    }
    if (event.key === "Escape" && activeTable) {
      activeTable.dismiss();
      event.preventDefault();
    }
  });
  const installTableControls = node => {
    if (editable() && tableRefresh.has(node)) return;
    const widths = tableWidths(node);
    if (widths.length && !node.querySelector("colgroup")) applyTableWidths(node, widths);
    if (!editable()) return;
    for (const row of node.rows) {
      for (const cell of row.cells) {
        if (!cell.hasChildNodes()) cell.append(document.createElement("br"));
      }
    }
    const wrapper = node.closest(".notion-table");
    if (wrapper && !wrapper.querySelector(".table-manage")) {
      const tools = document.createElement("div");
      tools.className = "table-manage";
      tools.contentEditable = "false";
      const label = document.createElement("span");
      const remove = document.createElement("button");
      remove.type = "button";
      remove.className = "table-delete";
      remove.setAttribute("aria-label", "Delete selected row or column");
      remove.title = "Delete selected row or column";
      remove.textContent = "🗑";
      tools.hidden = true;
      tools.append(label, remove);
      wrapper.append(tools);
      const settings = document.createElement("details");
      settings.className = "table-settings";
      settings.contentEditable = "false";
      settings.innerHTML = '<summary title="Table settings">Table settings</summary><div class="table-settings-menu">' +
        '<label>Header row <input type="checkbox" role="switch" name="header-row"></label>' +
        '<label>Header column <input type="checkbox" role="switch" name="header-column"></label>' +
        '<label>Cell alignment <select name="cell-align"><option value="top">Top</option><option value="middle">Middle</option></select></label>' +
        '<label>Direction <select name="table-direction"><option value="auto">Document</option><option value="ltr">LTR</option><option value="rtl">RTL</option></select></label></div>';
      const rowSwitch = settings.querySelector('[name="header-row"]');
      const columnSwitch = settings.querySelector('[name="header-column"]');
      const alignment = settings.querySelector('[name="cell-align"]');
      const direction = settings.querySelector('[name="table-direction"]');
      direction.value = node.getAttribute("dir") || "auto";
      rowSwitch.checked = hasHeaderRow(node);
      columnSwitch.checked = hasHeaderColumn(node);
      alignment.value = node.dataset.cellAlign || "top";
      settings.addEventListener("change", event => {
        if (event.target === direction) {
          if (direction.value === "auto") node.removeAttribute("dir");
          else node.setAttribute("dir", direction.value);
          refresh();
        } else if (event.target === alignment) {
          if (alignment.value === "middle") node.dataset.cellAlign = "middle";
          else delete node.dataset.cellAlign;
        } else {
          updateTableHeaders(node, rowSwitch.checked, columnSwitch.checked);
          refresh();
        }
        sync();
      });
      settings.addEventListener("toggle", () => {
        if (settings.open) {
          if (openTableSettings && openTableSettings !== settings) openTableSettings.open = false;
          openTableSettings = settings;
        } else if (openTableSettings === settings) openTableSettings = null;
      });
      wrapper.append(settings);
      const outline = document.createElement("span");
      const guide = document.createElement("span");
      for (const [element, name] of [[outline, "table-range"], [guide, "table-drop-guide"]]) {
        element.className = name;
        element.hidden = true;
        element.contentEditable = "false";
        element.setAttribute("aria-hidden", "true");
        tools.before(element);
      }
      let selection;
      let hoveredHandles = [];
      const showHandles = (row, column) => {
        hoveredHandles.forEach(handle => handle.classList.remove("table-handle-hover"));
        hoveredHandles = [node.rows[row]?.cells[0]?.querySelector(".table-select-row"),
          node.rows[0].cells[column]?.querySelector(".table-select-column")].filter(Boolean);
        hoveredHandles.forEach(handle => handle.classList.add("table-handle-hover"));
      };
      wrapper.addEventListener("pointerover", event => {
        if (event.target.closest(".table-select-row,.table-select-column")) return;
        const cell = event.target.closest("td,th");
        if (cell?.closest("table") === node) showHandles(cell.parentElement.rowIndex,cell.cellIndex);
        else showHandles(-1,-1);
      });
      wrapper.addEventListener("pointerleave", () => showHandles(-1,-1));
      const place = (element, left, top, width, height) => {
        const origin = wrapper.getBoundingClientRect();
        Object.assign(element.style, {
          left: (left - origin.left - wrapper.clientLeft) + "px",
          top: (top - origin.top - wrapper.clientTop) + "px",
          width: width + "px",
          height: height + "px"
        });
        element.hidden = false;
      };
      const measure = () => {
        if (!selection || !wrapper.isConnected) return;
        const {kind, index} = selection;
        const bounds = node.getBoundingClientRect();
        const strip = (kind === "row" ? node.rows[index] : node.rows[0].cells[index])?.getBoundingClientRect();
        if (!strip) return;
        if (kind === "row") place(outline,bounds.left,strip.top,bounds.width,strip.height);
        else place(outline,strip.left,bounds.top,strip.width,bounds.height);
      };
      const observer = new ResizeObserver(measure);
      const dismiss = () => {
        selection = null;
        outline.classList.remove("is-dragging");
        outline.style.transform = "";
        outline.hidden = guide.hidden = tools.hidden = true;
        observer.disconnect();
        wrapper.querySelector('[aria-pressed="true"]')?.setAttribute("aria-pressed","false");
        if (activeTable?.wrapper === wrapper) activeTable = null;
      };
      const select = (kind, index, handle) => {
        activeTable?.dismiss();
        selection = {kind,index};
        activeTable = {wrapper,tools,dismiss};
        handle.setAttribute("aria-pressed","true");
        label.textContent = kind === "row" ? "Row " + index : "Column " + (index + 1);
        remove.disabled = kind === "column" && node.rows[0].cells.length === 1;
        tools.hidden = false;
        measure();
        observer.observe(node);
      };
      const move = (kind, from, to) => {
        const animate = !matchMedia("(prefers-reduced-motion: reduce)").matches;
        const first = Math.min(from,to), last = Math.max(from,to) + 1;
        const cells = !animate ? [] : kind === "row"
          ? [...node.rows].slice(first,last).flatMap(row => [...row.cells])
          : [...node.rows].flatMap(row => [...row.cells].slice(first,last));
        const previous = cells.map(cell => cell.getBoundingClientRect());
        if (kind === "row") {
          const rows = [...node.rows];
          if (from < to) rows[to].after(rows[from]); else rows[to].before(rows[from]);
        } else {
          const widths = tableWidths(node);
          for (const row of node.rows) {
            while (row.cells.length < node.rows[0].cells.length) row.insertCell();
            const cells = [...row.cells];
            if (from < to) cells[to].after(cells[from]); else cells[to].before(cells[from]);
          }
          if (widths.length) {
            const [moved] = widths.splice(from,1);
            widths.splice(to,0,moved);
            applyTableWidths(node,widths);
          }
          updateTableHeaders(node, rowSwitch.checked, columnSwitch.checked);
        }
        refresh();
        const current = cells.map(cell => cell.getBoundingClientRect());
        cells.forEach((cell, index) => {
          const x = previous[index].left - current[index].left;
          const y = previous[index].top - current[index].top;
          if (cell.isConnected && (x || y)) cell.animate([{transform:`translate(${x}px,${y}px)`},{transform:"none"}],
            {duration:180,easing:"ease-out"});
        });
        sync();
      };
      const addHandle = (cell, kind, index) => {
        if (!cell) return;
        const handle = document.createElement("button");
        handle.type = "button";
        handle.className = "table-select-" + kind;
        handle.contentEditable = "false";
        handle.setAttribute("aria-label", "Select " + kind + " " + (kind === "row" ? index : index + 1));
        handle.setAttribute("aria-pressed","false");
        handle.title = "Select or drag " + kind;
        let start, target, dragged;
        handle.addEventListener("click", event => {
          event.preventDefault();
          event.stopPropagation();
          if (dragged && event.detail) return;
          if (selection?.kind === kind && selection.index === index) dismiss();
          else select(kind,index,handle);
        });
        handle.addEventListener("pointerdown", event => {
          if (event.button !== 0) return;
          start = {id:event.pointerId,x:event.clientX,y:event.clientY};
          target = index;
          dragged = false;
          if (event.isTrusted) handle.setPointerCapture(event.pointerId);
          event.preventDefault();
        });
        handle.addEventListener("pointermove", event => {
          if (start?.id !== event.pointerId) return;
          if (!dragged && Math.hypot(event.clientX - start.x,event.clientY - start.y) < 5) return;
          if (!dragged) {
            select(kind,index,handle);
            outline.classList.add("is-dragging");
            handle.classList.add("table-handle-dragging");
          }
          dragged = true;
          const horizontal = kind === "column";
          const strips = horizontal ? [...node.rows[0].cells] : [...node.rows].slice(1);
          const origin = horizontal ? 0 : 1;
          const coordinate = horizontal ? event.clientX : event.clientY;
          const rtl = horizontal && getComputedStyle(node).direction === "rtl";
          const bounds = node.getBoundingClientRect();
          const offset = coordinate - (horizontal ? start.x : start.y);
          outline.style.transform = horizontal ? `translateX(${offset}px)` : `translateY(${offset}px)`;
          let closest = Infinity;
          strips.forEach((strip, position) => {
            const rect = strip.getBoundingClientRect();
            const center = horizontal ? rect.left + rect.width / 2 : rect.top + rect.height / 2;
            if (Math.abs(coordinate - center) < closest) {
              closest = Math.abs(coordinate - center);
              target = position + origin;
            }
          });
          guide.hidden = target === index;
          if (guide.hidden) return;
          const rect = strips[target - origin].getBoundingClientRect();
          const after = target > index;
          if (horizontal) place(guide,(after !== rtl ? rect.right : rect.left) - 1,bounds.top,2,bounds.height);
          else place(guide,bounds.left,(after ? rect.bottom : rect.top) - 1,bounds.width,2);
        });
        const endDrag = () => {
          start = null;
          guide.hidden = true;
          outline.classList.remove("is-dragging");
          outline.style.transform = "";
          handle.classList.remove("table-handle-dragging");
        };
        handle.addEventListener("pointerup", event => {
          if (start?.id !== event.pointerId) return;
          endDrag();
          if (dragged && target !== index) move(kind,index,target);
        });
        handle.addEventListener("lostpointercapture", endDrag);
        handle.addEventListener("pointercancel", endDrag);
        cell.append(handle);
      };
      const refresh = () => {
        dismiss();
        showHandles(-1,-1);
        node.querySelectorAll(".table-select-row,.table-select-column,.table-column-resize").forEach(item => item.remove());
        [...node.rows].forEach((row,index) => { if (index > 0) addHandle(row.cells[0],"row",index); });
        [...node.rows[0].cells].forEach((cell,index) => addHandle(cell,"column",index));
        installColumnResizers(node);
      };
      remove.addEventListener("click", () => {
        if (!selection) return;
        if (selection.kind === "row") node.rows[selection.index].remove();
        else {
          if (node.rows[0].cells.length <= 1) return;
          const widths = tableWidths(node);
          for (const row of node.rows) row.cells[selection.index]?.remove();
          if (widths.length) {
            widths.splice(selection.index,1);
            const sum = widths.reduce((a,b) => a+b,0);
            const scaled = widths.map(width => Math.max(1,Math.floor(width * 10000 / sum)));
            scaled[scaled.length-1] += 10000-scaled.reduce((a,b) => a+b,0);
            applyTableWidths(node,scaled);
          }
        }
        updateTableHeaders(node, rowSwitch.checked, columnSwitch.checked);
        refresh();
        sync();
      });
      tableRefresh.set(node, refresh);
      refresh();
      return;
    }
    installColumnResizers(node);
  };
  const installColumnResizers = node => {
    const cells = [...(node.rows[0]?.cells || [])];
    for (const [index, cell] of cells.slice(0, -1).entries()) {
      if (cell.querySelector(".table-column-resize")) continue;
      const handle = document.createElement("span");
      handle.className = "table-column-resize";
      handle.contentEditable = "false";
      handle.title = "Drag to resize columns";
      handle.setAttribute("aria-hidden", "true");
      cell.append(handle);
      handle.addEventListener("pointerdown", event => {
        if (event.button !== 0 || !event.isPrimary) return;
        event.preventDefault();
        const pixels = cells.map(cell => cell.getBoundingClientRect().width);
        const width = pixels.reduce((sum, size) => sum + size, 0);
        if (!width) return;
        const shares = pixels.map(size => Math.round(size / width * 10000));
        shares[shares.length - 1] += 10000 - shares.reduce((sum, share) => sum + share, 0);
        const minimum = Math.min(Math.round(44 / width * 10000), shares[index], shares[index + 1]);
        const direction = getComputedStyle(node).direction === "rtl" ? -1 : 1;
        const previous = tableWidths(node);
        const input = new AbortController();
        const options = {signal:input.signal};
        let changed = false;
        const cancel = () => {
          input.abort();
          if (!changed) return;
          if (previous.length) applyTableWidths(node, previous);
          else {
            node.querySelector("colgroup")?.remove();
            delete node.dataset.columnWidths;
          }
        };
        window.addEventListener("pointermove", move => {
          if (move.pointerId !== event.pointerId) return;
          const delta = Math.round(direction * (move.clientX - event.clientX) / width * 10000);
          const shift = Math.max(minimum - shares[index], Math.min(shares[index + 1] - minimum, delta));
          if (!shift && !changed) return;
          const next = [...shares];
          next[index] += shift;
          next[index + 1] -= shift;
          applyTableWidths(node, next);
          changed = true;
        }, options);
        window.addEventListener("pointerup", up => {
          if (up.pointerId !== event.pointerId) return;
          input.abort();
          if (changed) sync();
        }, options);
        window.addEventListener("pointercancel", cancel, options);
        window.addEventListener("blur", cancel, options);
      });
    }
  };
  const table = (tableNode) => {
    const rows = [...tableNode.rows];
    if (!rows.length) return "";
    const cells = row => [...row.cells].map(cell => {
      if (cell.childNodes.length === 1 && cell.firstChild.tagName === "BR" && !cell.firstChild.dataset.mdSource) return "";
      return [...cell.childNodes].map(inline).join("").trim().replaceAll("|", "\\|").replaceAll("\n", "<br>");
    });
    const headers = cells(rows[0]);
    const markers = {left:":---", center:":---:", right:"---:"};
    const output = [`| ${headers.join(" | ")} |`,
      `| ${Array.from(rows[0].cells, cell => markers[cell.dataset.mdAlign] || "---").join(" | ")} |`];
    rows.slice(1).forEach((row) => output.push(`| ${cells(row).join(" | ")} |`));
    const widths = tableWidths(tableNode);
    const metadata = widths.length ? `<!-- agentmd-column-widths: ${widths.join(",")} -->\n` : "";
    const headersMode = tableNode.hasAttribute("data-vertical-headers") ? "<!-- agentmd-vertical-headers -->\n" :
      tableNode.hasAttribute("data-row-headers") ? "<!-- agentmd-row-headers -->\n" :
      tableNode.hasAttribute("data-no-headers") ? "<!-- agentmd-no-headers -->\n" : "";
    const alignment = tableNode.dataset.cellAlign === "middle" ? "<!-- agentmd-cell-align: middle -->\n" : "";
    const direction = ["ltr", "rtl"].includes(tableNode.dir) ? `<!-- agentmd-table-direction: ${tableNode.dir} -->\n` : "";
    return metadata + headersMode + alignment + direction + output.join("\n");
  };
  const block = (node) => {
    if (node.nodeType === Node.TEXT_NODE) return node.nodeValue.trim();
    if (node.nodeType !== Node.ELEMENT_NODE || node.matches(editorInfrastructure)) return "";
    if (node.dataset.mdSource !== undefined) return node.dataset.mdSource;
    if (node.matches(".agent-inline-draft")) return node.dataset.agentMarker || draftMarkdown(node);
    if (node.matches(".md-footnotes")) return "";
    if (node.matches?.(".gherkin-block")) {
      return "```" + node.dataset.language + "\n" + featureSource(node.querySelector(".gherkin-document")) + "\n```";
    }
    if (node.matches?.(".code-wrap")) {
      const pre = node.querySelector("pre");
      const language = codeLanguage(pre);
      return `\`\`\`${language}\n${codeSource(pre)}\n\`\`\``;
    }
    if (node.matches?.(".mermaid-block")) {
      const source = node.querySelector(".mermaid-source")?.textContent.trimEnd() || "";
      return `\`\`\`mermaid\n${source}\n\`\`\``;
    }
    if (node.matches?.(".notion-table")) return table(node.querySelector("table"));
    if (node.tagName === "TABLE") return table(node);
    if (node.tagName === "UL" || node.tagName === "OL") {
      return [...node.children].map((item, index) => {
        const content = [...item.childNodes].filter(child => !child.matches?.("ol,ul")).map(inline).join("").trim();
        const checked = item.querySelector(':scope > input[type="checkbox"]')?.checked || content.startsWith("☑");
        const marker = node.tagName === "OL" ? `${node.start + index}. ` :
          node.classList.contains("task-list") ? `- [${checked ? "x" : " "}] ` : "- ";
        const indentation = " ".repeat(node.tagName === "OL" ? marker.length : 2);
        const nested = [...item.children].filter(child => child.matches("ol,ul")).map(child =>
          block(child).split("\n").map(line => indentation + line).join("\n"));
        return [marker + content.replace(/^[☐☑]\s*/, ""), ...nested].join("\n");
      }).join("\n");
    }
    if (node.matches(".md-details")) {
      return [node.dataset.mdOpening || "<details>", ...[...node.children].map(block).filter(Boolean), "</details>"].join("\n\n");
    }
    const value = [...node.childNodes].map(inline).join("").trim();
    if (node.tagName === "HR") return "---";
    if (/^H[1-6]$/.test(node.tagName)) {
      return value ? `${"#".repeat(Number(node.tagName[1]))} ${value}` : "";
    }
    if (node.matches(".md-structured-quote, .md-callout[data-md-callout]")) {
      const body = [...node.childNodes].filter(child => !child.matches?.(".md-callout-title")).map(block).filter(Boolean).join("\n\n");
      return [node.dataset.mdCallout, body].filter(Boolean).join("\n").split("\n").map(line => line ? `> ${line}` : ">").join("\n");
    }
    if (node.tagName === "BLOCKQUOTE") return value ? value.split("\n").map((line) => `> ${line}`).join("\n") : "";
    if (node.tagName === 'DIV' && [...node.children].some(child=>child.matches('p,div,h1,h2,h3,h4,ul,ol,blockquote'))) {
      return [...node.childNodes].map(block).filter(Boolean).join('\n\n');
    }
    if (node.tagName === "P" || node.tagName === "DIV") return value;
    return value;
  };
  const markdown = () => document.body.classList.contains("gherkin-preview")
    ? featureSource(document.body.querySelector(".gherkin-document") || document.body)
    : [...document.body.childNodes]
    .map(block)
    .filter(Boolean)
    .join("\n\n");
  let timer;
  const sync = () => {
    refreshCanvasLayout();
    clearTimeout(timer);
    if (document.body.dataset.rapidNotes === "true") {
      timer = null;
      bridge(markdown());
      return;
    }
    timer = setTimeout(() => { timer = null; bridge(markdown()); }, 160);
  };
  window.agentMDFlush = () => {
    if (document.activeElement?.matches('.canvas-inline-label')) document.activeElement.blur();
    const value = {markdown: timer ? markdown() : null, diagrams:[...pendingDiagrams.values()]};
    clearTimeout(timer); timer = null;
    pendingDiagrams.clear();
    return value;
  };

  const commands = [
    ["Heading 1", "h1"], ["Heading 2", "h2"], ["Bulleted list", "bulleted"], ["Checklist", "task"],
    ["Insert table", "table"], ["Code block", "code"], [portable ? "Blockquote" : "Callout", "callout"],
    ["Link", "link"], ["Divider", "divider"], ["Heading 3", "h3"], ["Heading 4", "h4"],
    ["Agent callout", "agent"], ["Ask agent", "ask-agent"], ["Diagram Canvas", "mermaid"],
    ["Subpage", "page"], ["Attach files", "attachment"]
  ];
  let slashMenu;
  let savedRange;
  let savedSlashLength=1;
  const editable = () => document.body.isContentEditable;
  const selectionElement = () => {
    const node = window.getSelection()?.focusNode;
    return node?.nodeType === Node.ELEMENT_NODE ? node : node?.parentElement;
  };
  const installHexSwatches = () => {
    const pattern = /(?<![\w#])#[0-9a-f]{6}(?!\w)/gi;
    const excluded = "pre, script, style, a, .gherkin-document, [contenteditable=false]";
    const colors = new Map();
    const cacheColors = node => {
      if (!node.isConnected || node.parentElement?.closest(excluded)) {
        colors.delete(node);
        return;
      }
      const matches = node.data.includes("#") ? [...node.data.matchAll(pattern)] : [];
      if (matches.length) colors.set(node, matches);
      else colors.delete(node);
    };
    const scan = root => {
      if (root.nodeType === Node.TEXT_NODE) { cacheColors(root); return; }
      if (root.nodeType !== Node.ELEMENT_NODE || root.closest(excluded)) return;
      const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
      while (walker.nextNode()) cacheColors(walker.currentNode);
    };
    const layer = document.createElement("div");
    layer.className = "agentmd-hex-layer";
    if (!editable()) layer.setAttribute("aria-hidden", "true");
    document.documentElement.append(layer);
    const highlightStyle = document.createElement("style");
    document.head.append(highlightStyle);
    const registeredHighlights = new Set();
    const targets = new WeakMap();
    let decorated = new Set();
    let picker, input, sampleButton, preview, current;
    const focusMarker = target => {
      if (!target) return;
      const marker = [...layer.querySelectorAll("button")].find(button => {
        const candidate = targets.get(button);
        return candidate.node === target.node && candidate.start === target.start;
      });
      marker?.focus({preventScroll:true});
    };
    const closePicker = (restoreFocus = true) => {
      if (!picker?.open) return false;
      const target = current;
      current = null;
      picker.close();
      picker.remove();
      if (restoreFocus) focusMarker(target);
      return true;
    };
    window.agentMDCloseHexPicker = () => closePicker();
    const hex = value => {
      const match = value.trim().match(/^#?([0-9a-f]{6})$/i);
      return match ? "#" + match[1] : "";
    };
    const updateSample = () => {
      const value = hex(input.value);
      input.setCustomValidity(value ? "" : "Enter a six-digit hex color.");
      preview.style.backgroundColor = value;
      for (const swatch of picker.querySelectorAll("button[data-color]"))
        swatch.setAttribute("aria-pressed", String(value.toLowerCase() === swatch.dataset.color));
    };
    const showPicker = target => {
      if (picker?.open) return;
      dismissSlashMenu();
      if (!picker) {
        picker = document.createElement("dialog");
        picker.className = "canvas-palette agentmd-hex-picker";
        picker.contentEditable = "false";
        picker.setAttribute("aria-label", "Edit hex color");
        picker.addEventListener("keydown", event => {
          event.stopPropagation();
          if (event.key !== "Escape" || event.isComposing) return;
          event.preventDefault();
          closePicker();
        });
        picker.addEventListener("cancel", event => {
          event.preventDefault();
          closePicker();
        });
        picker.innerHTML = '<header><strong>Edit hex color</strong><button type="button" class="hex-cancel">Cancel</button></header>' +
          '<form class="hex-picker-form"><label>Hex color <input name="hex" maxlength="7" spellcheck="false" required></label>' +
          '<span class="hex-picker-preview" aria-hidden="true"></span><button type="button" class="hex-sample">Eyedropper</button>' +
          '<button type="submit">Apply</button><span class="hex-picker-status" role="status"></span></form>';
        const groups = window.AgentMDColorPalette?.makeGroups();
        if (groups) picker.append(groups);
        input = picker.querySelector("input");
        preview = picker.querySelector(".hex-picker-preview");
        sampleButton = picker.querySelector(".hex-sample");
        const status = picker.querySelector(".hex-picker-status");
        const sampler = window.webkit?.messageHandlers?.sampleHexColor;
        sampleButton.hidden = !sampler;
        sampleButton.addEventListener("click", async () => {
          const editing = current;
          sampleButton.disabled = true;
          status.textContent = "";
          try {
            const value = await sampler.postMessage(Number(document.body.dataset.previewGeneration));
            if (picker.open && current === editing && typeof value === "string") {
              input.value = value;
              updateSample();
            }
          } catch {
            if (picker.open && current === editing) status.textContent = "Could not sample a color.";
          } finally {
            sampleButton.disabled = false;
          }
        });
        picker.querySelector(".hex-cancel").addEventListener("click", () => closePicker());
        picker.addEventListener("click", event => {
          const color = event.target.closest("button[data-color]")?.dataset.color;
          if (!color) return;
          input.value = color;
          updateSample();
        });
        input.addEventListener("input", updateSample);
        picker.querySelector("form").addEventListener("submit", event => {
          event.preventDefault();
          const value = hex(input.value);
          if (!value) return;
          const {node, start, color} = current;
          if (!node.isConnected || ![...node.data.matchAll(pattern)].some(match => match.index === start && match[0] === color)) {
            status.textContent = "The original color changed. Close this picker and select it again.";
            return;
          }
          closePicker(value === color);
          if (value === color) return;
          document.body.focus();
          getSelection().setBaseAndExtent(node,start,node,start + color.length);
          if (document.execCommand("insertText",false,value)) sync();
        });
      }
      current = target;
      input.value = target.color;
      picker.querySelector(".hex-picker-status").textContent = "";
      updateSample();
      document.body.append(picker);
      picker.showModal();
      input.select();
    };
    layer.addEventListener("click", event => {
      const target = targets.get(event.target);
      if (target) showPicker(target);
    });
    const createMarker = (target, x, y, width, height, editOnly, ink) => {
      const marker = document.createElement(editable() ? "button" : "span");
      marker.dataset.hexColor = target.color;
      if (editable()) {
        marker.type = "button";
        marker.title = "Edit " + target.color;
        marker.setAttribute("aria-label", marker.title);
        targets.set(marker,target);
      }
      if (editOnly) marker.className = "hex-chip-edit";
      Object.assign(marker.style,{
        left:(x + window.scrollX) + "px", top:(y + window.scrollY) + "px",
        width:width + "px", height:height + "px", color:ink || "",
        backgroundColor:editOnly ? "transparent" : target.color
      });
      return marker;
    };
    const paint = () => {
      const background = document.body.dataset.hexColorDisplay === "background";
      const codeColors = new Map(), tokens = [];
      for (const [node, matches] of colors) {
        if (!node.isConnected) { colors.delete(node); continue; }
        const code = node.parentElement.closest("code");
        for (const match of matches) {
          const token = {node, start:match.index, color:match[0], code};
          tokens.push(token);
          if (code) codeColors.set(code,codeColors.has(code) ? null : token);
        }
      }
      const next = new Set();
      const highlights = new Map();
      for (const [code, token] of codeColors) {
        if (!token) continue;
        next.add(code);
        const compact = background && code.closest("td, th") && CSS.highlights && typeof Highlight === "function";
        code.dataset.agentmdHexChip = compact ? "value" : background ? "background" : "box";
        code.style.setProperty("--hex-chip-color",token.color);
        const ink = window.AgentMDColorPalette?.contrastingInk(token.color) || "#111";
        code.style.setProperty("--hex-chip-ink",ink);
        if (compact) {
          const color = token.color.toLowerCase(), name = "agentmd-hex-" + color.slice(1);
          if (!highlights.has(name)) highlights.set(name,{ranges:new Highlight(),color,ink});
          const selection = document.createRange();
          selection.setStart(token.node,token.start);
          selection.setEnd(token.node,token.start + 7);
          highlights.get(name).ranges.add(selection);
        }
      }
      for (const name of registeredHighlights) {
        if (!highlights.has(name)) { CSS.highlights.delete(name); registeredHighlights.delete(name); }
      }
      const rules = [];
      for (const [name, {ranges,color,ink}] of highlights) {
        CSS.highlights.set(name,ranges);
        registeredHighlights.add(name);
        rules.push(`::highlight(${name}){background-color:${color};color:${ink}}`);
      }
      const css = rules.join("\n");
      if (highlightStyle.textContent !== css) highlightStyle.textContent = css;
      for (const code of decorated) {
        if (next.has(code)) continue;
        delete code.dataset.agentmdHexChip;
        code.style.removeProperty("--hex-chip-color");
        code.style.removeProperty("--hex-chip-ink");
      }
      decorated = next;
      const markers = document.createDocumentFragment(), range = document.createRange();
      for (const token of tokens) {
        const {node, start, code} = token;
        const rtl = getComputedStyle(code || node.parentElement).direction === "rtl";
        const size = 18;
        if (codeColors.get(code) === token) {
          if (background && !editable()) continue;
          if (code.dataset.agentmdHexChip === "value") {
            range.setStart(node,start);
            range.setEnd(node,start + 7);
            for (const rect of range.getClientRects()) {
              const marker = createMarker(token,rect.left,rect.top,rect.width,rect.height,true,
                code.style.getPropertyValue("--hex-chip-ink"));
              marker.classList.add("hex-value-edit");
              markers.append(marker);
            }
            continue;
          }
          const rect = code.getBoundingClientRect();
          if (!rect.width || !rect.height) continue;
          const edge = rtl ? rect.left + 5 : rect.right - size - 5;
          const ink = code.style.getPropertyValue("--hex-chip-ink");
          range.setStart(node,start + 6);
          range.setEnd(node,start + 7);
          const glyph = range.getBoundingClientRect();
          markers.append(createMarker(token,edge,glyph.top + (glyph.height - size) / 2,size,size,background,ink));
          continue;
        }
        range.setStart(node,start + 6);
        range.setEnd(node,start + 7);
        const rect = range.getBoundingClientRect();
        if (!rect.width || !rect.height) continue;
        const bounds = node.parentElement.closest("td, th")?.getBoundingClientRect();
        const edge = rtl ? rect.left : rect.right;
        let space = bounds ? (rtl ? edge - bounds.left : bounds.right - edge) : size + 8;
        const end = start + 7;
        const sibling = node.nextSibling || node.parentElement.nextSibling;
        const nextNode = /\S/.test(node.data.slice(end)) ? node : sibling?.nodeType === Node.TEXT_NODE ? sibling : null;
        const offset = nextNode === node ? end : 0;
        const nextCharacter = nextNode?.data.slice(offset).search(/\S/) ?? -1;
        if (nextCharacter >= 0) {
          range.setStart(nextNode,offset + nextCharacter);
          range.setEnd(nextNode,offset + nextCharacter + 1);
          const following = range.getBoundingClientRect();
          if (rect.top < following.bottom && following.top < rect.bottom)
            space = Math.min(space,Math.abs(edge - (rtl ? following.right : following.left)));
        }
        // Prose has no chip padding. Use a short color underline where a box would cover text.
        if (space < size + 5) {
          range.setStart(node,start);
          const first = range.getBoundingClientRect();
          markers.append(createMarker(token,first.left,first.bottom - 1,first.width,3,false));
        } else {
          markers.append(createMarker(token,rtl ? edge - size - 4 : edge + 4,
            rect.top + (rect.height - size) / 2,size,size,false));
        }
      }
      const focused = targets.get(document.activeElement);
      layer.replaceChildren(markers);
      focusMarker(focused);
    };
    let frame = 0;
    const redraw = () => {
      cancelAnimationFrame(frame);
      if (document.hidden) paint();
      else frame = requestAnimationFrame(paint);
    };
    scan(document.body);
    redraw();
    new ResizeObserver(redraw).observe(document.body);
    document.fonts.ready.then(redraw);
    document.addEventListener("DOMContentLoaded",redraw,{once:true});
    window.addEventListener("scroll",event => { if (event.target !== document) redraw(); },true);
    new MutationObserver(records => {
      for (const record of records) {
        if (record.type === "characterData") cacheColors(record.target);
        else record.addedNodes.forEach(scan);
      }
      if (colors.size || layer.childElementCount) redraw();
    }).observe(document.body,{childList:true,subtree:true,characterData:true,
      attributeFilter:["dir","data-hex-color-display","data-column-widths"]});
  };
  window.agentMDDeletePreviousWord = () => {
    const field = document.activeElement;
    if (field?.matches('textarea,input[type=text],input:not([type])')) {
      if (field.readOnly || field.disabled) return false;
      const {selectionStart, selectionEnd} = field;
      if (selectionStart === selectionEnd) {
        const words = new Intl.Segmenter(undefined, {granularity:'word'}).segment(field.value);
        let start = selectionStart;
        while (start > 0) {
          const part = words.containing(start - 1);
          if (!part) break;
          start = part.index;
          if (!/^\s+$/.test(part.segment)) break;
        }
        if (start === selectionEnd) return false;
        field.setSelectionRange(start, selectionEnd);
      }
      return document.execCommand('delete');
    }
    if (!editable() || !field?.isContentEditable || !selectionElement()?.isContentEditable) return false;
    const selection = window.getSelection();
    if (!selection?.rangeCount) return false;
    if (selection.isCollapsed) {
      const original = selection.getRangeAt(0).cloneRange();
      selection.modify('extend', 'backward', 'word');
      if (!selectionElement()?.isContentEditable) {
        selection.removeAllRanges();
        selection.addRange(original);
        return false;
      }
    }
    return document.execCommand('delete');
  };
  window.agentMDPastePlainText = value => {
    if (!editable()) return false;
    const field = document.activeElement;
    if (field?.matches('textarea,input')) {
      field.setRangeText(value,field.selectionStart,field.selectionEnd,'end');
      field.dispatchEvent(new Event('input',{bubbles:true}));
    } else document.execCommand('insertText',false,value);
    return true;
  };
  const pasteTags = new Set("p div h1 h2 h3 h4 ul ol li blockquote table thead tbody tfoot tr th td strong b em i code br hr".split(" "));
  const ignoredPasteTags = new Set("script style iframe object embed svg math template link meta head".split(" "));
  const pasteMarkup = (node) => {
    if (node.nodeType === Node.TEXT_NODE) return escapeHTML(node.nodeValue);
    if (node.nodeType !== Node.ELEMENT_NODE) return "";
    const tag = node.localName;
    if (ignoredPasteTags.has(tag) || node.matches("button,select,input,.table-settings,.table-manage,.table-range,.table-drop-guide,.code-line-gutter,.code-actions,.agentmd-hex-layer,[data-editor-ui]")) return "";
    if (tag === "img") return escapeHTML(node.getAttribute("alt") || "");
    if (tag === "pre") {
      return `<div class="code-wrap" data-code-language="Plain text"><button contenteditable="false" class="copy-code">Copy</button><pre class="language-">\n${escapeHTML(node.textContent)}</pre></div>`;
    }
    let children = [...node.childNodes].map(pasteMarkup).join("");
    if (tag === "a") {
      const href = node.getAttribute("href")?.trim() || "";
      if (/^(?:https?:\/\/|mailto:)[^\s()<>]+$/i.test(href)) return `<a href="${escapeHTML(href)}">${children}</a>`;
      return children;
    }
    const weight = node.style?.fontWeight;
    if (!["em", "i"].includes(tag) && /^(?:italic|oblique)/.test(node.style?.fontStyle || "")) children = `<em>${children}</em>`;
    if (!["strong", "b"].includes(tag) && (weight === "bold" || Number(weight) >= 600)) children = `<strong>${children}</strong>`;
    if (tag === "table") return tableMarkup(children);
    if (node.matches(".notion-table,.table-grid")) return children;
    if (tag === "br" || tag === "hr") return `<${tag}>`;
    if (tag === "h5" || tag === "h6") return `<h4>${children}</h4>`;
    return pasteTags.has(tag) ? `<${tag}>${children}</${tag}>` : children;
  };
  const markdownInline = text => {
    const tokens = /<br[ \t]*\/?>|`([^`]+)`|\*\*([^*]+)\*\*|__([^_]+)__|\*([^*]+)\*|_([^_]+)_|\[([^\]]+)\]\(((?:https?:\/\/|mailto:)[^\s()<>]+)\)/g;
    const output = [];
    let offset = 0;
    for (const match of text.matchAll(tokens)) {
      output.push(escapeHTML(text.slice(offset, match.index)));
      if (/^<br/i.test(match[0])) output.push("<br>");
      else if (match[1]) output.push(`<code>${escapeHTML(match[1])}</code>`);
      else if (match[2] || match[3]) output.push(`<strong>${escapeHTML(match[2] || match[3])}</strong>`);
      else if (match[4] || match[5]) output.push(`<em>${escapeHTML(match[4] || match[5])}</em>`);
      else output.push(`<a href="${escapeHTML(match[7])}">${escapeHTML(match[6])}</a>`);
      offset = match.index + match[0].length;
    }
    output.push(escapeHTML(text.slice(offset)));
    return output.join("");
  };
  const tableAddControls = ["column", "row"].map(axis =>
    `<button contenteditable="false" class="add-${axis}" aria-label="Add table ${axis}"><span class="table-add-glyph" aria-hidden="true">+</span></button>`
  ).join("");
  const tableMarkup = (rows, attributes = "") =>
    `<div class="notion-table"><div class="table-grid"><table${attributes}>${rows}</table></div>${tableAddControls}</div>`;
  const pastedMarkdown = (text) => {
    const lines = text.replace(/\r\n?/g, "\n").split("\n");
    const output = [];
    let recognized = false;
    for (let index = 0; index < lines.length; index++) {
      let line = lines[index];
      let tableIndex = index, widths = "", headerMode = "", cellAlign = "", tableDirection = "";
      while (tableIndex < lines.length) {
        const marker = lines[tableIndex];
        const widthMatch = marker.match(/^<!-- agentmd-column-widths: ((?:[1-9]\d{0,3},)*[1-9]\d{0,3}) -->$/);
        const header = marker.match(/^<!-- agentmd-(row|vertical|no)-headers -->$/);
        if (widthMatch) widths = widthMatch[1];
        else if (header) headerMode = header[1];
        else if (marker === "<!-- agentmd-cell-align: middle -->") cellAlign = "middle";
        else if (/^<!-- agentmd-table-direction: (rtl|ltr) -->$/.test(marker)) tableDirection = marker.includes("rtl") ? "rtl" : "ltr";
        else break;
        tableIndex++;
      }
      const tableDivider = /^\|(?:[ \t]*:?-{3,}:?[ \t]*\|)+[ \t]*$/;
      if (tableIndex > index && /^\|.*\|[ \t]*$/.test(lines[tableIndex] || "") && tableDivider.test(lines[tableIndex + 1] || "")) {
        index = tableIndex;
        line = lines[index];
      } else {
        widths = headerMode = cellAlign = tableDirection = "";
      }
      const headerRow = headerMode !== "vertical" && headerMode !== "no";
      const headerColumn = headerMode === "row" || headerMode === "vertical";
      const fence = line.match(/^```([a-z][\w-]*)?[ \t]*$/i);
      const end = fence ? lines.findIndex((candidate, offset) => offset > index && /^```[ \t]*$/.test(candidate)) : -1;
      if (end >= 0) {
        const language = fence[1]?.toLowerCase() || "";
        const code = lines.slice(index + 1, end).join("\n").replaceAll("\u00a0", " ");
        if (language === "mermaid") {
          output.push(mermaidMarkup(code));
          index = end;
          recognized = true;
          continue;
        }
        const label = codeLanguages[language] || "Plain text";
        output.push(`<div class="code-wrap" data-code-language="${label}"><button contenteditable="false" class="copy-code" aria-label="Copy code">Copy</button><pre spellcheck="false" class="language-${language}">${highlightedCode(language, code)}</pre></div>`);
        index = end;
        recognized = true;
        continue;
      }
      const heading = line.match(/^(#{1,4})[ \t]+(.+)$/);
      if (heading) {
        const level = heading[1].length;
        output.push(`<h${level}>${markdownInline(heading[2])}</h${level}>`);
        recognized = true;
      } else if (/^\|.*\|[ \t]*$/.test(line) && tableDivider.test(lines[index + 1] || "")) {
        const markers = lines[index + 1].trim().slice(1,-1).split("|").map(value => value.trim());
        const row = (value, top) => "<tr>" + value.trim().slice(1, -1).split(/(?<!\\)\|/).map((cell, column) => {
          const scope = top && headerRow ? "col" : (column === 0 && headerColumn ? "row" : "");
          const tag = scope ? "th" : "td";
          const marker = markers[column] || "";
          const align = marker.startsWith(":") ? (marker.endsWith(":") ? "center" : "left") : (marker.endsWith(":") ? "right" : "");
          return `<${tag}${scope ? ` scope="${scope}"` : ""}${align ? ` data-md-align="${align}"` : ""}>${markdownInline(cell.trim().replaceAll("\\|", "|"))}</${tag}>`;
        }).join("") + "</tr>";
        const rows = [row(line, true)];
        index++;
        while (/^\|.*\|[ \t]*$/.test(lines[index + 1] || "")) rows.push(row(lines[++index], false));
        const attributes = (headerMode ? ` data-${headerMode}-headers` : "") +
          (widths ? ` data-column-widths="${widths}"` : "") + (cellAlign ? ' data-cell-align="middle"' : "") + (tableDirection ? ` dir="${tableDirection}"` : "");
        output.push(tableMarkup(rows.join(""), attributes));
        recognized = true;
      } else if (/^(?:[-*+]|\d+[.)]) +/.test(line)) {
        const numbered = /^\d/.test(line);
        const task = /^[-*+] +\[[ xX]\](?: |$)/.test(line);
        const pattern = task ? /^[-*+] +\[([ xX])\](?: |$)(.*)$/ : numbered ? /^\d+[.)] +(.*)$/ : /^[-*+] (?! *\[[ xX]\](?: |$))(.*)$/;
        const items = [line.match(pattern)];
        while (pattern.test(lines[index + 1] || "")) items.push(lines[++index].match(pattern));
        const tag = numbered ? "ol" : "ul";
        const markup = items.map(item => task
          ? `<li><input type="checkbox" contenteditable="false" aria-label="Completed"${item[1] === " " ? "" : " checked"}><span class="task-text">${markdownInline(item[2]) || "<br>"}</span></li>`
          : `<li>${markdownInline(item[1]) || "<br>"}</li>`).join("");
        output.push(`<${tag}${task ? ' class="task-list"' : ""}>${markup}</${tag}>`);
        recognized = true;
      } else if (line.startsWith("> ")) {
        output.push(`<blockquote>${markdownInline(line.slice(2))}</blockquote>`);
        recognized = true;
      } else if (line.trim()) {
        const inline = markdownInline(line);
        recognized ||= inline !== escapeHTML(line);
        output.push(`<p>${inline}</p>`);
      }
    }
    return recognized ? output.join("") : "";
  };
  const mermaidMarkup = source => `<div class="mermaid-block" contenteditable="false"><pre class="mermaid-source">\n${escapeHTML(source)}\n</pre><div class="mermaid-diagram" aria-label="Mermaid diagram"></div></div>`;
  const renderMarkdownMath = () => {
    if (!window.temml) return;
    document.querySelectorAll(".md-math[data-md-tex]:not(:has(math))").forEach(node => {
      const tex = node.dataset.mdTex;
      if (tex.length > 12000) return;
      try {
        node.innerHTML = window.temml.renderToString(tex, {
          displayMode:node.classList.contains("md-math-display"), trust:false,
          strict:true, throwOnError:true, maxExpand:250, maxSize:[20,20],
        });
      } catch {
        // Keep the original Markdown visible when a formula cannot render.
      }
    });
  };
  const needsSharedMarkdownRenderer = source => {
    const text = source.replace(/^```[^\n]*\n[\s\S]*?^```[ \t]*$/gm, "");
    return /^(?: {0,3}(?:-{3,}|_{3,}|\*{3,})[ \t]*$|[ \t]+(?:[-+*]|\d+[.)]) |#{5,6} |>|!!! | {0,3}\[[^\]\n]+\]:|:[ \t]+|    \S|\$\$[ \t]*$)|\[[^\]\n]+\]\[|(?:~~|==|~|\^)[^\s\n]+|\$[^$\s][^$\n]*\$|<(?:https?:\/\/|\/?(?:details|summary|mark|kbd|div|br|sup|sub)\b)|<[^\s<>]+@[^\s<>]+>|!\[[^\]\n]*\]\(|\]\([^\n)]* [\x22']|:[a-z0-9_+-]+:|^\|.*\|[ \t]*:?-+:|^\|[ \t]*:-/im.test(text);
  };
  const insertRenderedPaste = (plain, markup) => {
    const selection = getSelection();
    if (!selection?.rangeCount || !document.body.contains(selection.getRangeAt(0).commonAncestorContainer)) {
      document.body.focus();
      selection?.collapse(document.body, document.body.childNodes.length);
    }
    const inserted = markup ? document.execCommand("insertHTML", false, markup) : document.execCommand("insertText", false, plain);
    if (!inserted) {
      // WebKit can reject a rich insertion at an empty or complex selection.
      if (!selection?.rangeCount) return false;
      const range = selection.getRangeAt(0);
      if (!document.body.contains(range.commonAncestorContainer)) return false;
      const fragment = document.createElement("template");
      if (markup) fragment.innerHTML = markup;
      else fragment.content.append(document.createTextNode(plain));
      const last = fragment.content.lastChild;
      if (!last) return false;
      range.deleteContents();
      range.insertNode(fragment.content);
      range.setStartAfter(last);
      range.collapse(true);
      selection.removeAllRanges();
      selection.addRange(range);
    }
    renderMarkdownMath();
    enableTaskCheckboxes();
    preparePastedBlocks();
    document.querySelectorAll(".notion-table table").forEach(installTableControls);
    if (document.querySelector(".mermaid-block:not(:has(.diagram-toolbar))")) {
      renderMermaidBlocks();
      installDiagramControls();
      document.dispatchEvent(new Event("agentmd-diagrams-created"));
    }
    sync();
    return true;
  };
  const pasteRendered = (plain, html, extension = "") => {
    const element = selectionElement();
    if (element?.closest(".table-grid :is(td,th)") && !element.closest("pre,code")) {
      const markup = escapeHTML(plain).replace(/&lt;br[ \t]*\/?&gt;|\r\n?|\n/gi, '<br data-md-source="&lt;br&gt;">');
      insertRenderedPaste(plain, markup);
      return;
    }
    if (element?.closest("pre, .gherkin-grid, .table-grid :is(td,th)")) {
      window.agentMDPastePlainText(plain);
      return;
    }
    const isFeature = document.body.classList.contains("gherkin-preview");
    let markup;
    if (!isFeature && /^[\s]*[\[{]/.test(plain)) {
      try {
        const value = JSON.parse(plain);
        if (value && typeof value === "object") {
          insertRenderedPaste(plain, `<div class="code-wrap" data-code-language="JSON"><button contenteditable="false" class="copy-code" aria-label="Copy code">Copy</button><pre spellcheck="false" class="language-json">${escapeHTML(plain.trim())}</pre></div>`);
          return;
        }
      } catch {}
    }
    if (isFeature && !plain.includes("\n")) {
      window.agentMDPastePlainText(plain);
      return;
    }
    if (!portable && (isFeature || extension === "feature" || /^(?:[ \t]*[@#][^\n]*\n|\s)*Feature:/i.test(plain))) {
      const formatted = featureMarkup(plain.replace(/\r\n?/g, "\n"));
      markup = isFeature ? formatted : `<div class="gherkin-block" data-language="gherkin">${formatted}</div>`;
      if (isFeature) {
        const template = document.createElement("template");
        template.innerHTML = markup;
        markup = template.content.firstElementChild.innerHTML;
      }
    } else if (!portable && (extension === "mmd" || /^(?:flowchart|graph)\s+(?:TB|TD|BT|RL|LR)\b|^(?:sequenceDiagram|classDiagram|stateDiagram(?:-v2)?|erDiagram)\b/i.test(plain.trimStart()))) {
      markup = mermaidMarkup(plain);
    }
    const renderer = window.webkit?.messageHandlers?.renderMarkdownPaste;
    if (!markup && renderer && plain.length <= 1_000_000 &&
        (portable || (!html || /^(?:#{1,6} |>|!!! | {0,3}(?:-{3,}|_{3,}|\*{3,})[ \t]*$)/m.test(plain)) &&
        needsSharedMarkdownRenderer(plain))) {
      const selection = getSelection();
      if (selection.rangeCount) {
        const range = selection.getRangeAt(0).cloneRange();
        renderer.postMessage({source:plain,generation:Number(document.body.dataset.previewGeneration)}).then(rendered => {
          if (!editable() || !range.startContainer.isConnected || !range.endContainer.isConnected) return;
          selection.removeAllRanges();
          selection.addRange(range);
          insertRenderedPaste(plain, rendered);
        }).catch(() => {
          if (editable() && range.startContainer.isConnected && range.endContainer.isConnected) {
            selection.removeAllRanges();
            selection.addRange(range);
            insertRenderedPaste(plain, "");
          }
        });
        return;
      }
    }
    if (!portable && !markup && (!html || /^(?:#{1,6} +|```)/m.test(plain))) markup = pastedMarkdown(plain);
    if (!portable && !markup && html) {
      const template = document.createElement("template");
      template.innerHTML = html;
      markup = [...template.content.childNodes].map(pasteMarkup).join("").trim();
    }
    insertRenderedPaste(plain, markup);
  };
  window.agentMDPasteClipboard = (plain, html, extension = "") => {
    if (!editable() || !document.body.matches(".live-editor") ||
        document.activeElement?.closest("input, textarea, select, button")) return false;
    if (!plain && !html) return false;
    if (!getSelection()?.rangeCount) {
      document.body.focus();
      getSelection().collapse(document.body, document.body.childNodes.length);
    }
    pasteRendered(plain, html, extension);
    return true;
  };
  window.agentMDPasteDocument = (source, extension) => window.agentMDPasteClipboard(source, "", extension);
  document.body.addEventListener("paste", (event) => {
    if (!editable() || !document.body.matches(".live-editor") ||
        event.target.closest("input, textarea, select, button") || !event.target.isContentEditable) return;
    const clipboard = event.clipboardData;
    const file = [...(clipboard?.files || [])].find(item => /\.(?:feature|md|markdown|mmd)$/i.test(item.name));
    const plain = clipboard?.getData("text/plain") || "";
    const html = clipboard?.getData("text/html");
    if (!file && !plain && !html) return;
    event.preventDefault();
    if (!file) { pasteRendered(plain, html); return; }
    const selection = getSelection();
    const range = selection.rangeCount ? selection.getRangeAt(0).cloneRange() : null;
    file.text().then(source => {
      if (!range || !document.body.contains(range.commonAncestorContainer)) return;
      selection.removeAllRanges();
      selection.addRange(range);
      pasteRendered(source, "", file.name.split(".").pop().toLowerCase());
    }).catch(() => { if (plain) pasteRendered(plain, html); });
  });
  let formattingRange;
  document.addEventListener("selectionchange", () => {
    const selection = window.getSelection();
    if (!editable() || !selection?.rangeCount) return;
    const range = selection.getRangeAt(0);
    if (document.body.contains(range.commonAncestorContainer)) formattingRange = range.cloneRange();
  });
  window.agentMDFormat = (kind, argument = "") => {
    if (!editable() || document.activeElement?.matches('textarea,input')) return false;
    const selection = window.getSelection();
    const range = selection?.rangeCount ? selection.getRangeAt(0) : formattingRange;
    if (!range || !document.body.contains(range.commonAncestorContainer)) return false;
    selection.removeAllRanges();
    selection.addRange(range);
    dismissSlashMenu();
    const before = document.body.innerHTML;
    document.execCommand("styleWithCSS", false, false);
    if (kind === "bold" || kind === "italic") {
      document.execCommand(kind, false);
    } else if (kind === "link") {
      if (!argument) return false;
      if (range.collapsed) document.execCommand("insertHTML", false, `<a href="${escapeHTML(argument)}">link text</a>`);
      else document.execCommand("createLink", false, argument);
      document.querySelectorAll('a').forEach(link=>{
        if(link.getAttribute('href')===argument)link.dataset.markdownHref=argument;
      });
    } else if (kind === "inlineCode" || kind === "codeBlock") {
      const container = range.commonAncestorContainer.nodeType === Node.ELEMENT_NODE ? range.commonAncestorContainer : range.commonAncestorContainer.parentElement;
      const code = kind === "inlineCode" ? container.closest("code") : null;
      if (code) {
        range.selectNode(code);
        selection.removeAllRanges();
        selection.addRange(range);
        document.execCommand("insertHTML", false, escapeHTML(code.textContent));
      } else {
        const value = escapeHTML(selection.toString() || "code");
        const markup = kind === "inlineCode"
          ? `<code data-agentmd-insertion="true">${value}</code>`
          : `<div class="code-wrap" data-code-language="Plain text"><button type="button" contenteditable="false" class="copy-code" aria-label="Copy code">Copy</button><pre class="language-" data-agentmd-insertion="true">${value}</pre></div>`;
        document.execCommand("insertHTML", false, markup);
        const inserted = document.querySelector("[data-agentmd-insertion]");
        if (inserted) {
          inserted.removeAttribute("data-agentmd-insertion");
          if (kind === "codeBlock") {
            installCodeLanguageMenu(inserted);
            installCodeControls(inserted);
          }
          const next = document.createRange();
          next.selectNodeContents(inserted);
          selection.removeAllRanges();
          selection.addRange(next);
        }
      }
    } else return false;
    if (document.body.innerHTML !== before) sync();
    return true;
  };
  let resourceRange;
  window.agentMDRememberResourceSelection = () => {
    const selection=window.getSelection();
    if(selection?.rangeCount && document.body.contains(selection.anchorNode)) resourceRange=selection.getRangeAt(0).cloneRange();
  };
  window.agentMDInsertLink = (href,label) => {
    if(!editable())return false;
    const selection=window.getSelection();
    if(resourceRange && document.body.contains(resourceRange.commonAncestorContainer)){
      selection.removeAllRanges();selection.addRange(resourceRange);
    }
    document.execCommand('insertHTML',false,`<a href="${escapeHTML(new URL(href,document.body.dataset.documentUrl || location.href).href)}" data-markdown-href="${escapeHTML(href)}">${escapeHTML(label)}</a>`);
    resourceRange=null;sync();return true;
  };
  window.agentMDInsertAttachments = markdown => {
    if(!editable())return false;
    const selection=window.getSelection();
    if(resourceRange && document.body.contains(resourceRange.commonAncestorContainer)){
      selection.removeAllRanges();selection.addRange(resourceRange);
    }
    const markup=markdown.split('\n\n').map(line=>{
      const match=line.match(/^(!?)\[(.*)\]\(([^)]+)\)$/);
      if(!match)return escapeHTML(line);
      const label=match[2].replace(/\\([\\\[\]])/g,'$1');
      const href=match[3];
      return match[1]?`<p><img src="${escapeHTML(new URL(href,document.body.dataset.documentUrl).href.replace(/^file:\/\//,'agentmd-file://local'))}" data-markdown-src="${escapeHTML(href)}" alt="${escapeHTML(label)}"></p>`
        :`<p><a href="${escapeHTML(new URL(href,document.body.dataset.documentUrl).href)}" data-markdown-href="${escapeHTML(href)}">${escapeHTML(label)}</a></p>`;
    }).join('');
    document.execCommand('insertHTML',false,markup);resourceRange=null;sync();return true;
  };
  const selectionRange = () => {
    const selection = window.getSelection();
    if (!selection || !selection.rangeCount || !selection.isCollapsed) return null;
    const range = selection.getRangeAt(0);
    return range.startContainer?.nodeType === Node.TEXT_NODE ? range : null;
  };
  const dismissSlashMenu = () => { slashMenu?.remove(); slashMenu = null; savedRange = null; };
  const placeCaret = (target, atStart = false) => {
    if (!target.childNodes.length) target.appendChild(document.createElement("br"));
    (target.matches(".code-wrap pre") ? target : document.body).focus({preventScroll:true});
    const range = document.createRange();
    if (target.firstChild?.nodeName === "BR") range.setStart(target, 0);
    else {
      range.selectNodeContents(target);
      range.collapse(atStart);
    }
    const selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
  };
  const escapableBlocks = ".code-wrap,blockquote,.md-callout,.notion-table,table,.mermaid-block,.gherkin-block,.md-indented-code,.md-details";
  const atBlockEdge = (block, element, above) => {
    const selection = getSelection();
    if (!element.isContentEditable || element.closest(".inline-json-grid") ||
        !selection?.rangeCount || !selection.isCollapsed) return false;
    let edge = block;
    if (block.matches(".code-wrap")) edge = element.closest("pre");
    if (block.matches("table")) {
      const row = block.rows[above ? 0 : block.rows.length-1];
      edge = row?.cells[above ? 0 : row.cells.length-1];
    }
    const rest = selection.getRangeAt(0).cloneRange();
    if (!edge?.contains(rest.startContainer)) return false;
    if (above) rest.setStart(edge,0);
    else rest.setEnd(edge,edge.childNodes.length);
    const fragment = rest.cloneContents();
    fragment.querySelectorAll(".md-callout-title,button,.code-line-gutter").forEach(n=>n.remove());
    if (fragment.textContent.replaceAll("\u200b","").length || fragment.querySelector("img,hr,table")) return false;
    // A final BR can be the editor's placeholder for an empty line.
    const breaks = fragment.querySelectorAll("br");
    return !breaks.length || (breaks.length===1 && (!above || !edge.textContent));
  };
  const exitBlock = (wrapper, above=false) => {
    if (wrapper.matches("table")) wrapper = wrapper.closest(".notion-table") || wrapper;
    let paragraph = above ? wrapper.previousElementSibling : wrapper.nextElementSibling;
    if (!paragraph?.matches("p,div:not([class])") || !paragraph.isContentEditable ||
        paragraph.querySelector("img,table,hr")) {
      paragraph=document.createElement("p");
      if (above) wrapper.before(paragraph); else wrapper.after(paragraph);
    }
    placeCaret(paragraph,!above);
    paragraph.scrollIntoView({block:"nearest"});
  };
  const listItem = (task, checked = false) => {
    const item = document.createElement("li");
    if (!task) return item;
    const checkbox = document.createElement("input");
    checkbox.type = "checkbox";
    checkbox.checked = checked;
    checkbox.contentEditable = "false";
    checkbox.setAttribute("aria-label", "Completed");
    const label = document.createElement("span");
    label.className = "task-text";
    item.append(checkbox, label);
    return item;
  };
  const openAgentAt = (range, length, agent) => {
    const handler = window.webkit?.messageHandlers?.agentUI;
    if (!handler) return;
    const rect = range.getBoundingClientRect();
    const node = range.startContainer, offset = range.startOffset;
    const original = node.data;
    const token = original.slice(offset-length,offset);
    // Locate the exact occurrence even if the same mention appears on other lines.
    const marker = "agentmd" + crypto.getRandomValues(new Uint32Array(4)).join("");
    dismissSlashMenu();
    const saved = getSelection();
    let marked;
    try {
      node.replaceData(offset-length,length,marker);
      marked = markdown();
    } finally {
      node.data = original;
      saved.collapse(node,offset);
    }
    const source = markdown(), location = marked.indexOf(marker);
    if (location < 0 || !source.startsWith(token.trimEnd(),location)) return;
    clearTimeout(timer); timer=null;
    bridge(source);
    handler.postMessage({generation:Number(document.body.dataset.previewGeneration),
      location, token:source.slice(location,location+token.length).trimEnd(), agent, x:rect.left,y:rect.top});
  };
  const supportedMentions = ["@codex", "@claude"];
  const draftPrompt = draft => draft.querySelector(".agent-inline-prompt").innerText
    .replaceAll("\u200b", "").replace(/\s+/g, " ").trim();
  const draftMarkdown = draft => [draft.dataset.agent, draftPrompt(draft)].filter(Boolean).join(" ");
  const agentMessage = message => window.webkit.messageHandlers.agentUI.postMessage({
    generation: Number(document.body.dataset.previewGeneration), ...message
  });
  const flushAgentDraft = () => {
    clearTimeout(timer);
    timer = null;
    bridge(markdown());
  };
  window.agentMDInlineStatus = (id, message) => {
    const draft = [...document.querySelectorAll(".agent-inline-draft")].find(node => node.dataset.requestId === id);
    if (!draft) return;
    draft.querySelector(".agent-inline-status").textContent = message;
    draft.querySelectorAll("button,input").forEach(control => { control.disabled = false; });
    draft.querySelector(".agent-inline-prompt").contentEditable = "true";
    delete draft.dataset.requestId;
  };
  const submitAgentDraft = draft => {
    const prompt = draftPrompt(draft);
    if (!prompt || draft.dataset.requestId) return;
    const token = draftMarkdown(draft);
    const id = "agentmd" + crypto.getRandomValues(new Uint32Array(4)).join("");
    draft.dataset.agentMarker = id;
    const location = markdown().indexOf(id);
    delete draft.dataset.agentMarker;
    if (location < 0) return;
    const source = markdown();
    if (source.slice(location, location + token.length) !== token) return;
    draft.dataset.requestId = id;
    draft.querySelector(".agent-inline-status").textContent = "Waiting for " + draft.dataset.agent + "…";
    draft.querySelectorAll("button,input").forEach(control => { control.disabled = true; });
    draft.querySelector(".agent-inline-prompt").contentEditable = "false";
    flushAgentDraft();
    agentMessage({inline: true, id, location, token, agent: draft.dataset.agent, prompt,
      callout: draft.querySelector("input").checked});
  };
  const makeAgentDraft = (paragraph, agent, request = "", focus = true) => {
    const draft = document.createElement("div");
    draft.className = "agent-inline-draft";
    draft.dataset.agent = agent;
    draft.contentEditable = "false";
    const line = document.createElement("div");
    line.className = "agent-inline-line";
    const chip = document.createElement("button");
    chip.type = "button";
    chip.className = "agent-inline-chip";
    chip.textContent = agent;
    chip.title = "Open agent window";
    chip.onclick = () => {
      flushAgentDraft();
      agentMessage({direct: agent, prefill: draftPrompt(draft)});
    };
    const prompt = document.createElement("span");
    prompt.className = "agent-inline-prompt";
    prompt.contentEditable = "true";
    prompt.setAttribute("role", "textbox");
    prompt.setAttribute("aria-label", "Agent prompt");
    prompt.textContent = request ? " " + request : " \u200b";
    line.append(chip, prompt);
    const footer = document.createElement("div");
    footer.className = "agent-inline-footer";
    const status = document.createElement("span");
    status.className = "agent-inline-status";
    status.setAttribute("role", "status");
    const actions = document.createElement("span");
    actions.className = "agent-inline-actions";
    const callout = document.createElement("label");
    const checkbox = document.createElement("input");
    checkbox.type = "checkbox";
    const checkmark = document.createElement("span");
    checkmark.className = "agent-inline-checkmark";
    checkmark.setAttribute("aria-hidden", "true");
    callout.append(checkbox, checkmark, "callout");
    const send = document.createElement("button");
    send.type = "button";
    send.setAttribute("aria-label", "Send");
    send.title = "Send (Return)";
    send.onclick = () => submitAgentDraft(draft);
    actions.append(callout, send);
    footer.append(status, actions);
    draft.append(line, footer);
    const refresh = () => { draft.classList.toggle("composing", !!draftPrompt(draft)); };
    prompt.addEventListener("input", () => { refresh(); sync(); });
    prompt.addEventListener("keydown", event => {
      if (event.isComposing) return;
      if (event.key === "Enter" && !event.shiftKey && draftPrompt(draft)) {
        event.preventDefault();
        event.stopPropagation();
        submitAgentDraft(draft);
      } else if (event.key === "Backspace" && !draftPrompt(draft)) {
        event.preventDefault();
        event.stopPropagation();
        const plain = document.createElement("p");
        plain.textContent = agent.slice(0, -1);
        draft.replaceWith(plain);
        placeCaret(plain);
        sync();
      }
    });
    paragraph.replaceWith(draft);
    refresh();
    if (focus) {
      dismissSlashMenu();
      prompt.focus({preventScroll: true});
      getSelection().collapse(prompt.firstChild, request ? prompt.textContent.length : 1);
      sync();
    }
  };
  const topLevelAgentLine = node => {
    const paragraph = node?.parentElement?.closest("p,div");
    return paragraph?.parentElement === document.body && paragraph.matches("p,div:not([class])") &&
      !paragraph.children.length ? paragraph : null;
  };
  const recognizeAgentDraft = (node, completion = null) => {
    const paragraph = node?.parentElement === document.body ? node : topLevelAgentLine(node);
    if (!paragraph) return false;
    const match = paragraph.textContent.match(/^(@(?:codex|claude))(?:[ \t]+(.*))?$/i);
    if (!completion && !match) return false;
    makeAgentDraft(paragraph, completion || match[1].toLowerCase(), completion ? "" : match[2] || "");
    return true;
  };

  const insertElement = (kind, language = "") => {
    if (!savedRange) return;
    const range = savedRange.cloneRange();
    const node = range.startContainer;
    const offset = range.startOffset;
    if (node.nodeType !== Node.TEXT_NODE || offset < 1) return;
    const blockNode = node.parentElement?.closest("p,h1,h2,h3,h4,li,blockquote,div");
    if (kind === "agent") return openAgentAt(range,savedSlashLength,"");
    if (supportedMentions.includes(kind)) {
      if (!recognizeAgentDraft(node, kind)) {
        const start = offset - savedSlashLength;
        node.replaceData(start, savedSlashLength, kind);
        getSelection().collapse(node, start + kind.length);
        dismissSlashMenu();
        sync();
      }
      return;
    }
    if (kind === "ask-agent" || kind.startsWith("@")) {
      const token=node.data.slice(offset-savedSlashLength,offset);
      if (!token.startsWith("@") && !token.startsWith("/")) return dismissSlashMenu();
      dismissSlashMenu();
      node.deleteData(offset-savedSlashLength,savedSlashLength);
      getSelection().collapse(node,offset-savedSlashLength);
      clearTimeout(timer); timer=null;
      bridge(markdown());
      window.webkit.messageHandlers.agentUI.postMessage({generation:Number(document.body.dataset.previewGeneration),direct:kind});
      return;
    }
    range.setStart(node, offset - savedSlashLength);
    range.deleteContents();
    if(['page','attachment','link'].includes(kind)){
      const selection=window.getSelection();selection.removeAllRanges();selection.addRange(range);
      window.agentMDRememberResourceSelection();
      clearTimeout(timer);timer=null;bridge(markdown());
      dismissSlashMenu();
      window.webkit?.messageHandlers?.resourceAction?.postMessage(kind);
      return;
    }
    let element;
    if (/^h[1-4]$/.test(kind)) {
      element = document.createElement(kind);
    } else if (kind === "bulleted" || kind === "numbered" || kind === "task") {
      const list = document.createElement(kind === "numbered" ? "ol" : "ul");
      if (kind === "task") list.className = "task-list";
      list.append(listItem(kind === "task"));
      element = list;
    } else if (kind === "table") {
      const template = document.createElement("template");
      template.innerHTML = tableMarkup("<tr><th scope='col'>Column 1</th><th scope='col'>Column 2</th><th scope='col'>Column 3</th></tr>" +
        "<tr><td></td><td></td><td></td></tr>".repeat(2));
      element = template.content.firstElementChild;
    } else if (kind === "link") {
      element = document.createElement("p");
      element.innerHTML = `<a href="https://">link text</a>`;
    } else if (kind === "callout") {
      element = document.createElement("blockquote");
    } else if (kind === "divider") {
      element = document.createElement("hr");
      element.className = "markdown-divider";
    } else if (kind === "mermaid") {
      element = document.createElement("div"); element.className = "mermaid-block"; element.contentEditable = "false";
      element.innerHTML = '<pre class="mermaid-source">flowchart LR\n  A[Start] --&gt; B[Work]\n</pre><div class="mermaid-diagram" aria-label="Mermaid diagram"></div>';
    } else {
      element = document.createElement("div");
      element.className = "code-wrap";
      element.dataset.codeLanguage = codeLanguages[language] || "Plain text";
      element.innerHTML = `<button contenteditable="false" class="copy-code" aria-label="Copy code">Copy</button><pre spellcheck="false"></pre>`;
      element.querySelector("pre").classList.add("language-" + language);
    }
    if (blockNode && blockNode !== document.body && blockNode.parentElement) {
      if (element.matches("h1,h2,h3,h4,.code-wrap,blockquote,ul,ol") && blockNode.matches("p,div:not([class]),h1,h2,h3,h4") &&
          !blockNode.textContent.trim() && !blockNode.querySelector("img,hr,table")) blockNode.replaceWith(element);
      else blockNode.after(element);
    } else range.insertNode(element);
    if (element.matches(".code-wrap")) {
      const pre = element.querySelector("pre");
      installCodeLanguageMenu(pre);
      installCodeControls(pre);
      installJSONToggle(pre);
      installLinkedJSON(pre);
    }
    if (element.matches(".notion-table")) installTableControls(element.querySelector("table"));
    let target = element.querySelector(".task-text") || element.querySelector("li,a,pre,td") || element;
    if (kind === "divider") {
      const paragraph = document.createElement("p");
      paragraph.appendChild(document.createElement("br"));
      element.after(paragraph);
      target = paragraph;
    }
    dismissSlashMenu();
    placeCaret(target);
    if (kind === "mermaid") { renderMermaidBlocks(); installDiagramControls(); document.dispatchEvent(new Event('agentmd-diagrams-created')); }
    sync();
  };
  const showSlashMenu = (range,query="",mentions=false) => {
    dismissSlashMenu();
    savedRange = range.cloneRange();
    savedSlashLength=query.length+1;
    slashMenu = document.createElement("div");
    slashMenu.className = "slash-command-menu";
    slashMenu.setAttribute("role", "menu");
    const queryText = query.toLowerCase();
    const rapidNotes = document.body.dataset.rapidNotes === "true";
    const options = mentions ? [
      ...(window.agentMDInstalledAgents || []).filter(name=>name.startsWith("@"+queryText)).map(name=>[name,name]),
      ["MCP Setup…","@setup"]
    ] : commands;
    if (mentions) {
      slashMenu.classList.add("agent-mentions");
      slashMenu.contentEditable="false";
    }
    options.filter(([label, kind]) =>
      (!["agent","ask-agent"].includes(kind) || !!window.webkit?.messageHandlers?.agentUI) &&
      (!portable || !["task", "table", "mermaid"].includes(kind)) &&
      (!rapidNotes || !["page", "attachment", "link"].includes(kind)) &&
      (mentions || label.toLowerCase().includes(queryText) || kind.startsWith(queryText) || (kind === "task" && "task list".startsWith(queryText)))
    ).forEach(([label, kind]) => {
      const button = document.createElement("button");
      button.type = "button";
      button.textContent = label;
      button.addEventListener("mousedown", (event) => event.preventDefault());
      button.addEventListener("click", () => insertElement(kind));
      slashMenu.appendChild(button);
    });
    document.body.appendChild(slashMenu);
    const rect = range.getBoundingClientRect();
    const availableHeight = Math.max(32, window.innerHeight - 16);
    const menuHeight = Math.min(mentions ? slashMenu.offsetHeight : 310, availableHeight);
    const top = Math.max(8, Math.min(rect.bottom + 6, window.innerHeight - menuHeight - 8));
    slashMenu.style.left = `${Math.max(8, Math.min(rect.left, window.innerWidth - slashMenu.offsetWidth - 8))}px`;
    slashMenu.style.top = `${top}px`;
    slashMenu.style.boxSizing = "border-box";
    slashMenu.style.maxHeight = `${Math.max(32, window.innerHeight - top - 8)}px`;
  };
  const checkSlash = () => {
    if (!editable() || document.body.classList.contains("gherkin-preview") ||
        selectionElement()?.closest("pre,code,.code-wrap,td,th")) return dismissSlashMenu();
    const range = selectionRange();
    if (!range) return dismissSlashMenu();
    const before = range.startContainer.nodeValue.slice(0, range.startOffset);
    const mention=before.match(/(?:^|\s)@([a-z]*)$/i);
    if (window.webkit?.messageHandlers?.agentUI && range.startOffset === range.startContainer.length &&
        recognizeAgentDraft(range.startContainer)) return;
    if (mention && window.webkit?.messageHandlers?.agentUI && !selectionElement()?.closest("[contenteditable=false],a")) {
      return showSlashMenu(range,mention[1],true);
    }
    const command=before.match(/(?:^|\s)\/([a-z]*)$/i);
    if (command) showSlashMenu(range,command[1]);
    else if (slashMenu) dismissSlashMenu();
  };

  const dirtyCodeBlocks = new WeakSet();
  document.body.addEventListener("input", event => {
    if (event.target.closest?.(".diagram-editor, .code-language-menu, .inline-json-grid, .agentmd-hex-picker, .agent-inline-draft")) return;
    const pre = event.target.closest?.(".code-wrap pre") || selectionElement()?.closest(".code-wrap pre");
    if (pre) {
      dirtyCodeBlocks.add(pre);
      updateCodeLineNumbers(pre);
      installLinkedJSON(pre);
    }
    sync();
    checkSlash();
  });
  const applySpaceShortcut = event => {
    if (!editable() || !event.cancelable || event.isComposing || document.body.classList.contains("gherkin-preview") ||
        event.target.closest?.("input,textarea,select,button,[contenteditable=false]")) return false;
    const selection = window.getSelection();
    if (!selection?.isCollapsed || !selection.rangeCount) return false;
    const range = selection.getRangeAt(0).cloneRange();
    let node = range.startContainer;
    if (node.nodeType === Node.ELEMENT_NODE) {
      node = node.childNodes[range.startOffset - 1];
      if (node?.nodeType !== Node.TEXT_NODE) return false;
      range.setStart(node, node.length);
      range.collapse(true);
    }
    if (node.nodeType !== Node.TEXT_NODE ||
        node.parentElement.closest("pre,code,td,th,.mermaid-block,.inline-json-grid")) return false;
    const marker = node.nodeValue.slice(0, range.startOffset);
    const paragraph = node.parentElement.closest("p,div:not([class]),h1,h2,h3,h4");
    if (paragraph ? paragraph.textContent !== marker : node.parentElement !== document.body || node.nodeValue !== marker) return false;
    const headings = marker.match(/^(#{1,4})$/);
    const kind = headings ? "h" + headings[1].length : marker === ">" ? "callout" :
      /^[-*+]$/.test(marker) ? "bulleted" : /^\d+[.)]$/.test(marker) ? "numbered" : null;
    if (!kind) return false;
    event.preventDefault();
    savedRange = range;
    savedSlashLength = marker.length;
    insertElement(kind);
    return true;
  };
  document.body.addEventListener('beforeinput', event => {
    if (!editable() || !event.cancelable || event.isComposing || document.body.classList.contains("gherkin-preview")) return;
    if (event.target.closest?.(".agentmd-hex-picker")) return;
    if (event.inputType === "insertText" && (event.data === " " || event.data === "\u00a0") && applySpaceShortcut(event)) return;
    const selection = window.getSelection();
    if (!selection?.isCollapsed || !selection.rangeCount || selection.anchorNode?.nodeType !== Node.TEXT_NODE) return;
    const node = selection.anchorNode;
    const offset = selection.anchorOffset;
    const before = node.nodeValue.slice(0, offset);
    let container = node.parentElement?.closest("p,div,h1,h2,h3,h4,li,blockquote,pre");
    if (!container && node.parentElement === document.body) container = document.body;
    if (!container || node.parentElement?.closest("pre,code,td,th,.mermaid-block,.diagram-editor,.inline-json-grid")) return;
    const entireBlock = container === document.body ? node.nodeValue === before : container.textContent === before;

    if (event.inputType === "insertText" && (event.data === "`" || event.data === "*")) {
      const pattern = event.data === "`" ? /(?:^|[^`])(`([^`\n]+))$/ : /(?:^|[^*])(\*\*([^*\n]+)\*)$/;
      const match = before.match(pattern);
      if (!match) return;
      const marker = match[1];
      const text = match[2];
      const range = document.createRange();
      range.setStart(node, offset - marker.length);
      range.setEnd(node, offset);
      selection.removeAllRanges();
      selection.addRange(range);
      event.preventDefault();
      document.execCommand("insertHTML", false, event.data === "`" ? `<code>${escapeHTML(text)}</code><span data-agentmd-caret>&#8203;</span>` : `<strong>${escapeHTML(text)}</strong><span data-agentmd-caret>&#8203;</span>`);
      sync();
      return;
    }
    if (event.inputType === "insertParagraph" && /^```[a-z0-9_-]*$/i.test(before) && entireBlock) {
      event.preventDefault();
      savedRange = selection.getRangeAt(0).cloneRange();
      savedSlashLength = before.length;
      insertElement("code", before.slice(3).toLowerCase());
    }
  });
  document.body.addEventListener('beforeinput', event => {
    if (event.defaultPrevented || event.inputType !== 'insertParagraph' || !event.cancelable || event.isComposing) return;
    const block = selectionElement()?.closest(".code-wrap pre,blockquote,.md-callout,td,th");
    if (!block?.isContentEditable) return;
    event.preventDefault();
    document.execCommand('insertLineBreak');
  });
  document.body.addEventListener("beforeinput", event => {
    if (!editable() || event.defaultPrevented || !event.cancelable || event.isComposing ||
        !["insertParagraph", "deleteContentBackward", "deleteContentForward"].includes(event.inputType)) return;
    const item = selectionElement()?.closest("li");
    const list = item?.parentElement;
    if (!list?.matches("ul,ol")) return;
    const task = list.classList.contains("task-list");
    const content = task ? item.querySelector(".task-text") : item;
    const selection = getSelection();
    if (!content || !selection.rangeCount) return;
    const range = selection.getRangeAt(0);
    if (!content.contains(range.startContainer) || !content.contains(range.endContainer)) return;
    if (event.inputType === "insertParagraph") {
      event.preventDefault();
      range.deleteContents();
      const nested = content === item ? item.querySelector(":scope > :is(ul,ol)") : null;
      if (nested) range.setEndBefore(nested);
      else range.setEnd(content, content.childNodes.length);
      const next = listItem(task);
      const target = task ? next.querySelector(".task-text") : next;
      target.append(range.extractContents());
      item.after(next);
      placeCaret(target, true);
    } else {
      if (!range.collapsed) return;
      const before = range.cloneRange();
      before.setStart(content, 0);
      if (event.inputType === "deleteContentForward" ? content.textContent.trim() :
          before.toString().length || before.cloneContents().querySelector("img")) return;
      event.preventDefault();
      const paragraph = document.createElement("p");
      paragraph.append(...content.childNodes);
      const remainder = list.cloneNode(false);
      while (item.nextElementSibling) remainder.append(item.nextElementSibling);
      list.after(paragraph, remainder);
      item.remove();
      if (!list.children.length) list.remove();
      if (!remainder.children.length) remainder.remove();
      placeCaret(paragraph, true);
    }
    sync();
  });
  let selectedCode;
  let selectedDocumentRange;
  window.agentMDSelectCode = () => {
    const selection = getSelection();
    const pre = selectionElement()?.closest(".code-wrap pre");
    if (!editable() || !selection?.rangeCount ||
        document.activeElement?.closest("input,textarea,select,button")) return false;
    const current = selection.getRangeAt(0);
    const code = document.createRange();
    const previousCode = selectedCode?.isConnected && !current.collapsed && selectedCode.contains(current.commonAncestorContainer);
    const target = pre || (previousCode ? selectedCode : null);
    if (!target) return false;
    code.selectNodeContents(target);
    const secondPress = selectedCode === target && !current.collapsed && current.toString() === code.toString();
    if (secondPress) {
      selectedCode = null;
      return false;
    }
    selection.removeAllRanges();
    selection.addRange(code);
    selectedCode = target;
    selectedDocumentRange = null;
    return true;
  };
  window.agentMDSelectAll = () => {
    if (!editable() || document.activeElement?.closest("input,textarea,select,button")) return false;
    if (window.agentMDSelectCode()) return true;
    const selection = getSelection();
    const nodes = [...document.body.childNodes].filter(node => !node.matches?.(editorInfrastructure) && !node.matches?.(".agentmd-hex-layer,[data-editor-ui]"));
    if (!nodes.length) return false;
    const range = document.createRange();
    range.setStartBefore(nodes[0]);
    range.setEndAfter(nodes[nodes.length - 1]);
    selection.removeAllRanges();
    selection.addRange(range);
    selectedDocumentRange = selection.getRangeAt(0).cloneRange();
    return true;
  };
  window.agentMDCopyWholeDocument = () => {
    const selection = getSelection();
    if (!selectedDocumentRange || !selection?.rangeCount || selection.isCollapsed) return null;
    const range = selection.getRangeAt(0);
    if (range.compareBoundaryPoints(Range.START_TO_START, selectedDocumentRange) !== 0 ||
        range.compareBoundaryPoints(Range.END_TO_END, selectedDocumentRange) !== 0) return null;
    const source = document.getElementById("agentmd-source");
    return timer ? markdown() : source ? JSON.parse(source.textContent)[0] : markdown();
  };
  document.body.addEventListener("copy", event => {
    const value = window.agentMDCopyWholeDocument();
    if (value === null || !event.clipboardData) return;
    event.clipboardData.setData("text/plain", value);
    event.preventDefault();
  });
  document.body.addEventListener("keydown", event => {
    if (event.isComposing) return;
    if (editable() && window.webkit?.messageHandlers?.agentUI && !event.metaKey && !event.ctrlKey && !event.altKey && !event.shiftKey &&
        !document.body.matches(".gherkin-preview") && !selectionElement()?.closest("pre,code,table,a,.code-wrap,[contenteditable=false]")) {
      const r=selectionRange();
      const mention=r?.startContainer.nodeValue?.slice(0,r.startOffset).match(/(?:^|\s)(@[a-z]*)$/i);
      if (mention && event.key === "Tab") {
        const name=mention[1].toLowerCase();
        const match=(window.agentMDInstalledAgents||[]).find(agent=>agent.startsWith(name)) || supportedMentions.find(agent=>agent.startsWith(name));
        if (match) {
          event.preventDefault();
          savedRange=r.cloneRange();savedSlashLength=name.length;
          insertElement(match);
          return;
        }
        if (slashMenu?.classList.contains("agent-mentions")) { dismissSlashMenu(); return; }
      }
    }
    if (event.key === " " && !event.metaKey && !event.altKey && !event.ctrlKey && applySpaceShortcut(event)) return;
    const element = selectionElement();
    if (editable() && event.metaKey && !event.altKey && !event.ctrlKey && !event.shiftKey &&
        event.key.toLowerCase() === "a" && window.agentMDSelectAll()) {
      event.preventDefault();
      return;
    }
    selectedCode = null;
    const block = element?.closest(escapableBlocks);
    if (editable() && block && event.key === "Enter" && event.metaKey) {
      event.preventDefault();
      exitBlock(block);
      return;
    }
    if (!slashMenu && editable() && block && ["ArrowUp","ArrowDown"].includes(event.key) &&
        !event.shiftKey && !event.altKey && !event.metaKey && !event.ctrlKey &&
        !event.target.closest("button,input,textarea,select") && atBlockEdge(block, element, event.key==="ArrowUp")) {
      event.preventDefault();
      exitBlock(block,event.key==="ArrowUp");
      return;
    }
    if (!slashMenu) return;
    const buttons=[...slashMenu.querySelectorAll('button')];
    if(!buttons.length)return;
    if(event.key==='Enter'||(event.key==='Tab'&&slashMenu.classList.contains('agent-mentions'))){event.preventDefault();(slashMenu.contains(document.activeElement)?document.activeElement:buttons[0]).click();}
    else if(event.key==='ArrowDown'||event.key==='ArrowUp'){
      event.preventDefault();const index=buttons.indexOf(document.activeElement),delta=event.key==='ArrowDown'?1:-1;
      buttons[(index+delta+buttons.length)%buttons.length].focus();
    }
  });
  document.body.addEventListener("keyup", (event) => { if (event.key === "Escape") dismissSlashMenu(); else if(!slashMenu?.contains(document.activeElement)) checkSlash(); });
  document.addEventListener("mousedown", event => {
    if (!editable() || ![document.body,document.documentElement].includes(event.target) ||
        event.button!==0 || event.shiftKey || event.metaKey || event.ctrlKey) return;
    let before, after;
    for (const child of document.body.children) {
      if (child.matches(editorInfrastructure) || !child.offsetHeight || getComputedStyle(child).position==="fixed") continue;
      const rect=child.getBoundingClientRect();
      if (rect.bottom<=event.clientY) before=child;
      else if (rect.top>=event.clientY) { after=child;break; }
      else return;
    }
    const up=after?.matches(escapableBlocks), down=before?.matches(escapableBlocks);
    if (!up && !down) return;
    const above=up && (!down || after.getBoundingClientRect().top-event.clientY < event.clientY-before.getBoundingClientRect().bottom);
    event.preventDefault();
    exitBlock(above?after:before,above);
  });
  document.body.addEventListener("click", (event) => {
    if (slashMenu && !event.target.closest(".slash-command-menu")) dismissSlashMenu();
    const link=event.target.closest('a');
    if(link){
      const target = link.getAttribute("href");
      if (target?.startsWith("#")) {
        event.preventDefault();
        const id = target.slice(1);
        let decoded = id;
        try { decoded = decodeURIComponent(id); } catch {}
        const destination = document.getElementById(decoded);
        if (destination) {
          for (let parent = destination.parentElement; parent; parent = parent.parentElement) {
            if (parent.tagName === "DETAILS") parent.open = true;
          }
          destination.scrollIntoView();
        }
        return;
      }
      if (event.altKey && editable()) { event.preventDefault(); return; }
      const bridge=window.webkit?.messageHandlers?.openLink;
      if(bridge){event.preventDefault();bridge.postMessage(link.getAttribute('href')||link.dataset.markdownHref||'');return;}
    }
    const copy = event.target.closest(".copy-code");
    if (copy) {
      event.preventDefault();
      window.webkit?.messageHandlers?.copyCode?.postMessage(codeSource(copy.closest(".code-wrap").querySelector("pre")));
      copy.textContent = "Copied";
      setTimeout(() => { copy.textContent = "Copy"; }, 1200);
      return;
    }
    const button = event.target.closest(".add-row, .add-column");
    if (!button) return;
    event.preventDefault();
    const tableNode = button.closest(".notion-table").querySelector("table");
    if (button.classList.contains("add-row")) {
      const count = tableNode.rows[0].cells.length;
      const row = tableNode.insertRow();
      for (let index = 0; index < count; index++) {
        if (index === 0 && tableNode.matches("[data-row-headers],[data-vertical-headers]")) {
          const header = document.createElement("th");
          header.scope = "row";
          header.textContent = `Row ${tableNode.rows.length - 1}`;
          row.append(header);
        } else row.insertCell().append(document.createElement("br"));
      }
    } else {
      const widths = tableWidths(tableNode);
      tableNode.querySelectorAll(".table-column-resize").forEach(handle => handle.remove());
      const columnNumber = tableNode.rows[0].cells.length + 1;
      [...tableNode.rows].forEach((row, index) => {
        const heading = index === 0 && hasHeaderRow(tableNode);
        const cell = document.createElement(heading ? "th" : "td");
        if (heading) {
          cell.scope = "col";
          cell.textContent = `Column ${columnNumber}`;
        }
        if (!heading) cell.append(document.createElement("br"));
        row.appendChild(cell);
      });
      if (widths.length) {
        const scaled = widths.map(width => Math.round(width * (columnNumber - 1) / columnNumber));
        scaled.push(10000 - scaled.reduce((sum, width) => sum + width, 0));
        applyTableWidths(tableNode, scaled);
      }
    }
    tableRefresh.get(tableNode)?.();
    sync();
  });
  const enableTaskCheckboxes = () => {
    if (!editable()) return;
    document.querySelectorAll('.task-list input[type=checkbox]').forEach(input=>{
      input.disabled = false;
      input.contentEditable = "false";
      input.setAttribute("aria-label", "Completed");
    });
  };
  enableTaskCheckboxes();
  renderMarkdownMath();
  document.body.addEventListener("change", (event) => {
    if (editable() && event.target.matches('.task-list input[type="checkbox"]')) sync();
  });
  renderMermaidBlocks();
  installDiagramControls();
  const refreshEditedCode = pre => {
    if (!pre?.matches(".code-wrap pre") || pre.hidden || !dirtyCodeBlocks.delete(pre)) return;
    highlightCode(pre, codeLanguage(pre), codeSource(pre));
    const select = pre.parentElement.querySelector(".code-language-menu");
    if (select) select.options[0].textContent = pre.dataset.detectedLanguage ? "Auto · " + codeLanguages[pre.dataset.detectedLanguage] : "Auto";
    installJSONToggle(pre);
    installLinkedJSON(pre);
    updateCodeLineNumbers(pre);
  };
  document.body.addEventListener("focusout", event => {
    const pre = event.target.closest?.(".code-wrap pre");
    if (pre && !pre.contains(event.relatedTarget)) refreshEditedCode(pre);
  });
  let previousCodeBlock;
  document.addEventListener("selectionchange", () => {
    const current = selectionElement()?.closest(".code-wrap pre");
    const previous = previousCodeBlock;
    previousCodeBlock = current;
    if (previous?.isConnected && previous !== current) refreshEditedCode(previous);
  });
  preparePastedBlocks();
  if (editable() && window.webkit?.messageHandlers?.agentUI && !document.body.matches(".gherkin-preview")) {
    for (const paragraph of document.body.querySelectorAll(":scope > p")) {
      const match = !paragraph.children.length && paragraph.textContent.match(/^(@(?:codex|claude))(?:[ \t]+(.*))?$/i);
      if (match) makeAgentDraft(paragraph, match[1].toLowerCase(), match[2] || "", false);
    }
  }
  installHexSwatches();
  document.querySelectorAll(".notion-table table").forEach(installTableControls);
  document.body.addEventListener("change", (event) => {
    const select = event.target;
    if (!select.matches(".code-language-menu") || !editable()) return;
    const wrapper = select.closest(".code-wrap");
    const pre = wrapper.querySelector("pre");
    const sourceNode = document.getElementById("agentmd-source");
    const original = timer ? markdown() : JSON.parse(sourceNode.textContent)[0];
    const lines = original.split("\n");
    const index = codeFenceLine(lines, [...document.querySelectorAll(".code-wrap")].indexOf(wrapper));
    if (index < 0) { select.value = codeLanguage(pre) || "auto"; return; }
    if (timer) { clearTimeout(timer); timer = null; bridge(original); }
    const language = select.value === "auto" ? "" : select.value;
    const fence = (line, info = "") => "```" + info + (line.endsWith("\r") ? "\r" : "");
    if (!lines[index].startsWith("```")) {
      const closing = lines.findIndex((line, offset) => offset > index && /^(?:```|\[\/?code\])/.test(line));
      if (closing >= 0 && !lines[closing].startsWith("```")) lines[closing] = fence(lines[closing]);
    }
    lines[index] = fence(lines[index], language);
    const updated = lines.join("\n");
    const source = codeSource(pre);
    if (wrapper.classList.contains("show-json-grid")) closeJSONTable(wrapper);
    pre.classList.remove("language-" + codeLanguage(pre));
    pre.classList.add("language-" + language);
    highlightCode(pre, language, source);
    select.options[0].textContent = pre.dataset.detectedLanguage ? "Auto · " + codeLanguages[pre.dataset.detectedLanguage] : "Auto";
    installJSONToggle(pre);
    installLinkedJSON(pre);
    updateCodeLineNumbers(pre);
    bridge(updated, original);
  });
})();
