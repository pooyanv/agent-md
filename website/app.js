(() => {
  "use strict";

  const app = document.getElementById("web-app");
  const source = document.getElementById("source");
  const rendered = document.getElementById("rendered-document");
  const filename = document.getElementById("filename");
  const fileStatus = document.getElementById("file-status");
  const wordCount = document.getElementById("word-count");
  const fileInput = document.getElementById("file-input");
  const themeSelects = [...document.querySelectorAll("[data-theme-select]")];
  const editButton = document.getElementById("mode-editing");
  const readButton = document.getElementById("mode-reading");
  const dropZone = document.getElementById("drop-zone");
  const discardDialog = document.getElementById("discard-dialog");
  let hasUnsavedChanges = false;
  const confirmDiscard = () => new Promise((resolve) => {
    if (!hasUnsavedChanges) { resolve(true); return; }
    if (!discardDialog?.showModal) { resolve(window.confirm("Discard edits that you have not downloaded?")); return; }
    discardDialog.addEventListener("close", () => resolve(discardDialog.returnValue === "discard"), {once:true});
    discardDialog.showModal();
  });

  const sample = `# Markdown, made comfortable.

Agent MD gives your files room to breathe. Open a note, edit the source, and see the result beside it.

## A working document

- [x] Read the first draft
- [ ] Refine the useful details
- [ ] Keep the Markdown file

---

| Feature | What it does |
| --- | --- |
| Editing | Source and preview together |
| Reading | A quiet, full-width view |

### Small details matter

Use \`inline code\` for commands and **bold text** when a point needs emphasis.

\`\`\`json
{
  "name": "Agent MD",
  "free": true,
  "themes": 3
}
\`\`\`

\`\`\`mermaid
flowchart LR
  A[Open] --> B[Edit]
  B --> C[Read]
\`\`\`
`;

  const escapeHTML = (value) => String(value ?? "").replace(/[&<>"']/g, (character) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  })[character]);

  const safeURL = (raw, image = false) => {
    const value = raw.trim();
    if (/^(?:https?:\/\/|mailto:|#|\.\.?\/|\/[^/]|[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_./-]+)?(?:\.[A-Za-z0-9]+)?$)/i.test(value)) return value;
    if (image && /^data:image\/(?:png|jpeg|gif|webp);base64,/i.test(value)) return value;
    return "";
  };

  const inline = (input) => {
    const pattern = /!\[([^\]]*)\]\(([^)]+)\)|\[([^\]]+)\]\(([^)]+)\)|`([^`]+)`|\*\*([^*]+)\*\*|__([^_]+)__|\*([^*]+)\*|_([^_]+)_/g;
    let result = ""; let start = 0; let match;
    while ((match = pattern.exec(input))) {
      result += escapeHTML(input.slice(start, match.index));
      if (match[1] !== undefined) {
        const url = safeURL(match[2], true);
        result += url ? `<img src="${escapeHTML(url)}" alt="${escapeHTML(match[1])}" loading="lazy">` : escapeHTML(match[0]);
      } else if (match[3] !== undefined) {
        const url = safeURL(match[4]);
        result += url ? `<a href="${escapeHTML(url)}"${/^https?:/i.test(url) ? ' target="_blank" rel="noopener noreferrer"' : ""}>${escapeHTML(match[3])}</a>` : escapeHTML(match[3]);
      } else if (match[5] !== undefined) result += `<code>${escapeHTML(match[5])}</code>`;
      else if (match[6] !== undefined || match[7] !== undefined) result += `<strong>${escapeHTML(match[6] ?? match[7])}</strong>`;
      else result += `<em>${escapeHTML(match[8] ?? match[9])}</em>`;
      start = pattern.lastIndex;
    }
    return result + escapeHTML(input.slice(start));
  };

  const highlight = (value, language) => {
    if (!/^(?:json|javascript|js|typescript|ts|python|swift|bash|shell|sql)$/i.test(language)) return escapeHTML(value);
    const pattern = /("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`|\/\/[^\n]*|#[^\n]*|\b\d+(?:\.\d+)?\b|=>|===|!==|==|!=|&&|\|\||\b(?:true|false|null|const|let|var|return|function|if|else|import|export|from|class|async|await|def|in|SELECT|FROM|WHERE)\b)/g;
    let result = ""; let start = 0; let match;
    while ((match = pattern.exec(value))) {
      result += escapeHTML(value.slice(start, match.index));
      const token = match[0];
      const after = value.slice(pattern.lastIndex).match(/^\s*:/);
      const kind = token.startsWith("//") || token.startsWith("#") ? "comment"
        : /^["'`]/.test(token) ? (language.toLowerCase() === "json" && after ? "key" : "string")
        : /^\d/.test(token) ? "number"
        : /^(?:true|false|null)$/.test(token) ? "boolean"
        : /^(?:=>|===|!==|==|!=|&&|\|\|)$/.test(token) ? "operator" : "keyword";
      result += `<span class="token-${kind}">${escapeHTML(token)}</span>`;
      start = pattern.lastIndex;
    }
    return result + escapeHTML(value.slice(start));
  };

  let diagramCount = 0;
  const marker = (id) => `<defs><marker id="${id}" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0 0 L8 4 L0 8 Z" fill="currentColor"/></marker></defs>`;
  const svgText = (value, x, y, extraClass = "mermaid-text") => `<text class="${extraClass}" x="${x}" y="${y}" text-anchor="middle">${escapeHTML(value)}</text>`;
  const parseNode = (raw) => {
    const match = raw.trim().match(/^([A-Za-z0-9_:-]+)\s*(?:\[([^\]]*)\]|\{([^}]*)\}|\(([^)]*)\))?/);
    if (!match) return null;
    return { id: match[1], label: (match[2] ?? match[3] ?? match[4] ?? match[1]).trim(), shape: match[3] !== undefined ? "diamond" : "round" };
  };

  const renderFlowchart = (raw, id) => {
    const lines = raw.split(/\r?\n/).map((line) => line.trim()).filter((line) => line && !line.startsWith("%%"));
    const direction = lines[0].match(/^(?:flowchart|graph)\s+(LR|RL|TD|TB|BT)/i)?.[1].toUpperCase() || "LR";
    const horizontal = direction === "LR" || direction === "RL";
    const nodes = new Map(); const edges = [];
    const add = (candidate) => { const node = parseNode(candidate); if (node && !nodes.has(node.id)) nodes.set(node.id, node); return node; };
    lines.slice(1).forEach((line) => {
      const edge = line.match(/^(.+?)\s*(-->|-.->|==>|---)\s*(?:\|([^|]+)\|\s*)?(.+)$/);
      if (edge) { const from = add(edge[1]); const to = add(edge[4]); if (from && to) edges.push({ from: from.id, to: to.id, label: edge[3] || "" }); }
      else add(line);
    });
    if (!nodes.size) return "";
    const items = [...nodes.values()];
    const width = horizontal ? Math.max(520,items.length * 175 + 30) : 520;
    const height = horizontal ? 180 : Math.max(220,items.length * 110 + 40);
    const positions = new Map(items.map((node,index) => [node.id,horizontal
      ? { x: direction === "RL" ? width - 105 - index * 175 : 105 + index * 175,y:90 }
      : { x:260,y:80 + index * 110 }]));
    const linesHTML = edges.map((edge) => {
      const start = positions.get(edge.from); const end = positions.get(edge.to); if (!start || !end) return "";
      const side = end.x >= start.x ? 1 : -1;
      const x1 = horizontal ? start.x + 66 * side : start.x;
      const x2 = horizontal ? end.x - 66 * side : end.x;
      const y1 = horizontal ? start.y : start.y + 31;
      const y2 = horizontal ? end.y : end.y - 31;
      return `<line class="mermaid-line" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" marker-end="url(#${id})"/>${edge.label ? svgText(edge.label,(x1+x2)/2,(y1+y2)/2-8,"mermaid-label") : ""}`;
    }).join("");
    const shapes = items.map((node) => {
      const {x,y} = positions.get(node.id);
      const label = node.label.length > 21 ? `${node.label.slice(0,20)}…` : node.label;
      const shape = node.shape === "diamond" ? `<polygon class="mermaid-node" points="${x},${y-34} ${x+65},${y} ${x},${y+34} ${x-65},${y}"/>` : `<rect class="mermaid-node" x="${x-64}" y="${y-30}" width="128" height="60" rx="17"/>`;
      return shape + svgText(label,x,y+5);
    }).join("");
    return `<svg viewBox="0 0 ${width} ${height}" role="img" aria-label="Mermaid flowchart">${marker(id)}${linesHTML}${shapes}</svg>`;
  };

  const renderSequence = (raw,id) => {
    const participants = []; const messages = [];
    const add = (name) => { if (name && !participants.includes(name)) participants.push(name); };
    raw.split(/\r?\n/).slice(1).forEach((line) => {
      const item = line.trim();
      const participant = item.match(/^(?:participant|actor)\s+([^\s]+)/i);
      const message = item.match(/^([^\s-]+)\s*(?:-->>|->>|-->|->)\s*([^:]+):\s*(.+)$/);
      if (participant) add(participant[1]);
      else if (message) { const from = message[1].trim(); const to = message[2].trim(); add(from); add(to); messages.push({from,to,label:message[3].trim()}); }
    });
    if (!participants.length) return "";
    const width = Math.max(480,participants.length*170);
    const height = Math.max(190,messages.length*56+105);
    const x = (name) => 85+participants.indexOf(name)*155;
    const heads = participants.map((name) => `<rect class="mermaid-node" x="${x(name)-55}" y="20" width="110" height="37" rx="19"/>${svgText(name,x(name),44)}<line class="mermaid-lifeline" x1="${x(name)}" y1="57" x2="${x(name)}" y2="${height-16}"/>`).join("");
    const arrows = messages.map((message,index) => { const y=91+index*56; const from=x(message.from); const to=x(message.to); return `<line class="mermaid-line" x1="${from}" y1="${y}" x2="${to}" y2="${y}" marker-end="url(#${id})"/>${svgText(message.label,(from+to)/2,y-9,"mermaid-label")}`; }).join("");
    return `<svg viewBox="0 0 ${width} ${height}" role="img" aria-label="Mermaid sequence diagram">${marker(id)}${heads}${arrows}</svg>`;
  };

  const mermaid = (raw) => {
    const first = raw.trim().split(/\r?\n/,1)[0].toLowerCase();
    const id = `mermaid-arrow-${++diagramCount}`;
    const diagram = /^(?:flowchart|graph)\b/.test(first) ? renderFlowchart(raw,id)
      : first.startsWith("sequencediagram") ? renderSequence(raw,id) : "";
    return `<div class="mermaid-card">${diagram || `<pre class="mermaid-fallback">Diagram preview is not available for this Mermaid type.\n\n${escapeHTML(raw)}</pre>`}</div>`;
  };

  const isTableDivider = (line) => /^\s*\|?\s*:?-{3,}:?\s*(?:\|\s*:?-{3,}:?\s*)+\|?\s*$/.test(line);
  const isDivider = (line) => /^ {0,3}(?:(?:\*\s*){3,}|(?:-\s*){3,}|(?:_\s*){3,})$/.test(line);
  const cells = (line) => line.trim().replace(/^\|/,"").replace(/\|$/,"").split(/(?<!\\)\|/).map((cell) => cell.trim().replace(/\\\|/g,"|"));

  const renderMarkdown = (markdown) => {
    diagramCount = 0;
    const lines = markdown.replace(/\r\n?/g,"\n").split("\n");
    const output = [];
    let index = 0;
    while (index < lines.length) {
      const line = lines[index];
      if (!line.trim()) { index++; continue; }
      const fence = line.match(/^\s*(`{3,}|~{3,})\s*([A-Za-z0-9_+-]*)/);
      if (fence) {
        const block = []; const delimiter = fence[1][0].repeat(fence[1].length);
        index++;
        while (index < lines.length && !lines[index].trimStart().startsWith(delimiter)) block.push(lines[index++]);
        if (index < lines.length) index++;
        const code = block.join("\n"); const language = fence[2].toLowerCase();
        if (language === "mermaid") output.push(mermaid(code));
        else output.push(`<div class="code-block"><div class="code-block__head"><span>${escapeHTML(language || "plain text")}</span><button type="button" data-copy-code="${output.length}">Copy</button></div><pre data-code-id="${output.length}"><code>${highlight(code,language)}</code></pre></div>`);
        continue;
      }
      if (/^\s*\|/.test(line) && index+1 < lines.length && isTableDivider(lines[index+1])) {
        const head = cells(line); const rows = [];
        index += 2;
        while (index < lines.length && /^\s*\|/.test(lines[index])) rows.push(cells(lines[index++]));
        output.push(`<div class="table-scroll"><table><thead><tr>${head.map((cell)=>`<th>${inline(cell)}</th>`).join("")}</tr></thead><tbody>${rows.map((row)=>`<tr>${head.map((_,i)=>`<td>${inline(row[i]||"")}</td>`).join("")}</tr>`).join("")}</tbody></table></div>`);
        continue;
      }
      const heading = line.match(/^\s*(#{1,4})\s+(.+)$/);
      if (heading) { const level=heading[1].length; output.push(`<h${level}>${inline(heading[2])}</h${level}>`); index++; continue; }
      if (isDivider(line)) { output.push("<hr>"); index++; continue; }
      if (/^\s*>\s?/.test(line)) {
        const quote=[]; while (index<lines.length && /^\s*>\s?/.test(lines[index])) quote.push(lines[index++].replace(/^\s*>\s?/,""));
        output.push(`<blockquote><p>${quote.map(inline).join("<br>")}</p></blockquote>`); continue;
      }
      const task = line.match(/^\s*[-*+]\s+\[([ xX])\]\s+(.+)$/);
      if (task) {
        const items=[]; while (index<lines.length) { const item=lines[index].match(/^\s*[-*+]\s+\[([ xX])\]\s+(.+)$/); if (!item) break; items.push(`<li><input type="checkbox" disabled ${item[1].toLowerCase()==="x"?"checked":""} aria-label="${item[1].toLowerCase()==="x"?"Complete":"Incomplete"}"><span>${inline(item[2])}</span></li>`); index++; }
        output.push(`<ul class="task-list">${items.join("")}</ul>`); continue;
      }
      const bullet = line.match(/^\s*[-*+]\s+(.+)$/); const numbered = line.match(/^\s*\d+\.\s+(.+)$/);
      if (bullet || numbered) {
        const ordered=!!numbered; const items=[]; const pattern=ordered?/^\s*\d+\.\s+(.+)$/:/^\s*[-*+]\s+(.+)$/;
        while (index<lines.length) { const item=lines[index].match(pattern); if (!item) break; items.push(`<li>${inline(item[1])}</li>`); index++; }
        output.push(`<${ordered?"ol":"ul"}>${items.join("")}</${ordered?"ol":"ul"}>`); continue;
      }
      const paragraph=[line]; index++;
      while (index<lines.length && lines[index].trim() && !isDivider(lines[index]) && !/^(?:\s*#{1,4}\s|\s*>|\s*[-*+]\s|\s*\d+\.\s|\s*`{3,}|\s*~{3,}|\s*\|)/.test(lines[index])) paragraph.push(lines[index++]);
      output.push(`<p>${paragraph.map(inline).join("<br>")}</p>`);
    }
    return output.join("\n");
  };

  const renderFeature = (sourceText) => {
    const keyword = /^([ \t]*)(Feature|Rule|Background|Scenario Outline|Scenario Template|Scenario|Examples|Example|Given|When|Then|And|But|\*)(:|[ \t]+)(.*)$/i;
    let inDocString = false;
    const lines = sourceText.replace(/\r\n?/g,"\n").split("\n").map((line) => {
      const trimmed = line.trim();
      if (!line) return '<div class="gherkin-line gherkin-empty"><br></div>';
      if (trimmed.startsWith('"""') || trimmed.startsWith("```")) {
        inDocString = !inDocString;
        return `<div class="gherkin-line gherkin-docstring">${escapeHTML(line)}</div>`;
      }
      if (inDocString) return `<div class="gherkin-line gherkin-docstring">${escapeHTML(line)}</div>`;
      if (trimmed.startsWith("#")) return `<div class="gherkin-line gherkin-comment">${escapeHTML(line)}</div>`;
      if (trimmed.startsWith("@") || trimmed.startsWith("|")) return `<div class="gherkin-line ${trimmed.startsWith("@") ? "gherkin-tag" : "gherkin-table"}">${escapeHTML(line)}</div>`;
      const match = line.match(keyword);
      if (!match) return `<div class="gherkin-line">${escapeHTML(line)}</div>`;
      const label = match[2].toLowerCase();
      const kind = label === "feature" ? "gherkin-feature" : label.startsWith("scenario") || label === "rule" ? "gherkin-scenario" : "gherkin-step";
      return `<div class="gherkin-line ${kind}">${escapeHTML(match[1])}<span class="gherkin-keyword">${escapeHTML(match[2] + match[3])}</span>${escapeHTML(match[4])}</div>`;
    });
    return `<div class="gherkin-document">${lines.join("")}</div>`;
  };

  const setStatus = (label) => { fileStatus.textContent = label; };
  const render = () => {
    const feature = /\.feature$/i.test(filename.value.trim());
    rendered.innerHTML = feature ? renderFeature(source.value) : renderMarkdown(source.value);
    rendered.classList.toggle("gherkin-preview",feature);
    const sourceLabel = app.querySelector(".source-pane .pane-label span:first-child");
    if (sourceLabel) sourceLabel.textContent = feature ? "Gherkin" : "Markdown";
    source.setAttribute("aria-label",feature ? "Gherkin source editor" : "Markdown source editor");
    rendered.setAttribute("aria-label",feature ? "Gherkin reading preview" : "Rendered Markdown preview");
    document.getElementById("save-file").textContent = feature ? "Download .feature" : "Download .md";
    const words = source.value.trim().match(/\S+/g)?.length || 0;
    wordCount.textContent = `${words} ${words===1?"word":"words"}`;
    rendered.dir = /[\u0600-\u06FF]/.test(source.value) ? "rtl" : "ltr";
  };
  const setMode = (mode) => {
    const reading = mode === "reading";
    app.classList.toggle("is-reading",reading);
    editButton.classList.toggle("is-active",!reading); readButton.classList.toggle("is-active",reading);
    editButton.setAttribute("aria-pressed",String(!reading)); readButton.setAttribute("aria-pressed",String(reading));
    if (!reading) source.focus();
  };
  const normalizeName = () => {
    const clean = filename.value.trim().replace(/[\\/\0]/g,"-") || "Untitled.md";
    return /\.(?:md|markdown|feature)$/i.test(clean) ? clean : `${clean}.md`;
  };
  const download = () => {
    filename.value = normalizeName();
    const blob = new Blob([source.value],{type:/\.feature$/i.test(filename.value) ? "text/plain;charset=utf-8" : "text/markdown;charset=utf-8"});
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a"); link.href=url; link.download=filename.value;
    document.body.appendChild(link); link.click(); link.remove();
    setTimeout(()=>URL.revokeObjectURL(url),1000);
    setStatus("Downloaded a copy");
    hasUnsavedChanges = false;
  };
  const openFile = async (file) => {
    if (!file || !/\.(?:md|markdown|feature)$/i.test(file.name)) { setStatus("Choose a .md, .markdown, or .feature file"); return; }
    if (file.size > 20*1024*1024) { setStatus("File is too large for the browser demo"); return; }
    if (!await confirmDiscard()) return;
    source.value = await file.text(); filename.value=file.name; setStatus("Opened locally"); render(); setMode("editing");
    hasUnsavedChanges = false;
  };

  source.value = sample;
  render();
  let savedTheme = "housh";
  try { savedTheme = localStorage.getItem("agentmd-theme") || "housh"; } catch { /* Local file pages can block storage. */ }
  const setTheme = (value) => {
    const theme = ["housh","dreams","khesht"].includes(value) ? value : "housh";
    app.dataset.theme = theme;
    document.body.dataset.theme = theme;
    themeSelects.forEach((select) => { select.value = theme; });
    try { localStorage.setItem("agentmd-theme",theme); } catch { /* Local file pages can block storage. */ }
  };
  setTheme(savedTheme);
  source.addEventListener("input",()=>{hasUnsavedChanges=true;setStatus("Unsaved edits");render()});
  filename.addEventListener("input",()=>{hasUnsavedChanges=true;setStatus("Unsaved name");render()});
  editButton.addEventListener("click",()=>setMode("editing"));
  readButton.addEventListener("click",()=>setMode("reading"));
  themeSelects.forEach((select) => select.addEventListener("change",()=>setTheme(select.value)));
  document.getElementById("new-file").addEventListener("click",async()=>{
    if (!await confirmDiscard()) return;
    source.value="";filename.value="Untitled.md";hasUnsavedChanges=false;setStatus("New document");render();setMode("editing");
  });
  document.getElementById("open-file").addEventListener("click",()=>fileInput.click());
  document.getElementById("save-file").addEventListener("click",download);
  fileInput.addEventListener("change",async()=>{await openFile(fileInput.files?.[0]);fileInput.value=""});
  rendered.addEventListener("click",async(event)=>{
    const button=event.target.closest("[data-copy-code]"); if (!button) return;
    const pre=rendered.querySelector(`[data-code-id="${button.dataset.copyCode}"]`);
    try { await navigator.clipboard.writeText(pre?.textContent||""); button.textContent="Copied"; setTimeout(()=>button.textContent="Copy",1200); }
    catch { button.textContent="Copy failed"; setTimeout(()=>button.textContent="Copy",1500); }
  });
  let dragDepth=0;
  dropZone.addEventListener("dragenter",(event)=>{event.preventDefault();dragDepth++;app.classList.add("is-dragging")});
  dropZone.addEventListener("dragover",(event)=>event.preventDefault());
  dropZone.addEventListener("dragleave",(event)=>{event.preventDefault();dragDepth=Math.max(0,dragDepth-1);if(!dragDepth)app.classList.remove("is-dragging")});
  dropZone.addEventListener("drop",async(event)=>{event.preventDefault();dragDepth=0;app.classList.remove("is-dragging");await openFile(event.dataTransfer?.files?.[0])});
  document.addEventListener("keydown",(event)=>{
    if (!(event.metaKey||event.ctrlKey)) return;
    const key=event.key.toLowerCase();
    if (key==="s") {event.preventDefault();download()}
    else if (key==="o") {event.preventDefault();fileInput.click()}
    else if (key==="1") {event.preventDefault();setMode("editing")}
    else if (key==="2") {event.preventDefault();setMode("reading")}
  });
  window.addEventListener("beforeunload",(event)=>{if(!hasUnsavedChanges)return;event.preventDefault();event.returnValue=""});
})();
