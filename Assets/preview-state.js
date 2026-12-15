(() => {
  const source = () => JSON.parse(document.getElementById('agentmd-source')?.textContent || '[""]')[0];
  const textNodes = () => {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    const result = []; let node; let cursor = 0; const raw = source();
    const hiddenRanges = [];
    for (const match of raw.matchAll(/\[[^\]]*\]\(([^ )]*)\)/g)) {
      const start = match.index + match[0].indexOf('](') + 2;
      hiddenRanges.push({start,end:start+match[1].length,code:false});
    }
    if (!document.body.classList.contains('gherkin-preview')) for (const match of raw.matchAll(/^```[^\n]*\n[\s\S]*?^```[ \t]*$/gm)) hiddenRanges.push({start:match.index,end:match.index+match[0].length,code:true});
    while ((node = walker.nextNode())) {
      if (node.parentElement.closest('script,style,button,select,textarea,.code-line-gutter,.mermaid-block,.inline-json-grid,.slash-command-menu')) continue;
      const value = node.nodeValue;
      if (!value.length) continue;
      let offset = raw.indexOf(value, cursor);
      while (offset >= 0) {
        const hidden = hiddenRanges.find(r => offset >= r.start && offset < r.end && (!r.code || !node.parentElement.closest('pre')));
        if (!hidden) break;
        offset = raw.indexOf(value,hidden.end);
      }
      if (offset < 0) continue;
      result.push({node, offset}); cursor = offset + value.length;
    }
    return result;
  };
  const selectionState = () => {
    const selection = getSelection();
    if (!selection?.rangeCount) return null;
    if (selection.isCollapsed) { const nodes = textNodes(); const entry = nodes.find(e => e.node === selection.anchorNode); return entry ? {location:entry.offset + selection.anchorOffset, length:0, text:''} : null; }
    const range = selection.getRangeAt(0); const nodes = textNodes();
    let first; let last;
    for (const entry of nodes) {
      if (!range.intersectsNode(entry.node)) continue;
      const start = range.startContainer === entry.node ? range.startOffset : 0;
      const end = range.endContainer === entry.node ? range.endOffset : entry.node.length;
      if (end <= start) continue;
      first ??= entry.offset + start; last = entry.offset + end;
    }
    return first === undefined ? null : {location:first, length:last-first, text:source().slice(first,last)};
  };
  const publishSelection = () => {
    const state = selectionState();
    const generation = Number(document.body.dataset.previewGeneration);
    if (state && Number.isSafeInteger(generation)) {
      window.webkit?.messageHandlers?.previewSelection?.postMessage({...state, generation});
    }
  };
  document.addEventListener('selectionchange', publishSelection);
  window.agentMDRefreshSelectionSource = (generation, markdown) => {
    if (Number(document.body.dataset.previewGeneration) !== generation) return;
    const sourceNode = document.getElementById('agentmd-source');
    if (!sourceNode) return;
    sourceNode.textContent = JSON.stringify([markdown]);
    if (getSelection()?.isCollapsed === false) publishSelection();
  };
  const anchorText = (element) => (element?.matches(".code-wrap") ? element.querySelector("pre") : element)?.textContent.slice(0,160);
  window.agentMDViewState = () => {
    const elements = [...document.body.children].filter(el => !el.matches('script'));
    const anchor = elements.find(el => el.getBoundingClientRect().bottom > 0);
    const codeWrap = [...document.querySelectorAll(".code-wrap")].map(block => ({code:block.dataset.wrap, table:block.dataset.tableWrap}));
    return {x:scrollX, y:scrollY, anchor:anchorText(anchor), offset:anchor?.getBoundingClientRect().top, selection:selectionState(), codeWrap};
  };
  window.agentMDRestoreView = state => {
    document.querySelectorAll(".code-wrap").forEach((block, index) => {
      const mode = state.codeWrap?.[index];
      if (!mode) return;
      if (mode.code) block.dataset.wrap = mode.code;
      if (mode.table) block.dataset.tableWrap = mode.table;
      block.dispatchEvent(new Event("agentmd-wrap-restored"));
    });
    const restore = () => {
      const anchor = [...document.body.children].find(el => state.anchor && !el.matches('script') && anchorText(el) === state.anchor);
      window.scrollTo(state.x || 0, anchor ? scrollY + anchor.getBoundingClientRect().top - state.offset : state.y || 0);
    };
    restore(); document.fonts.ready.then(restore);
    if (Number.isInteger(state.sourceLocation)) {
      const entries = textNodes();
      const entry = entries.find(e => state.sourceLocation >= e.offset && state.sourceLocation <= e.offset + e.node.length) || entries.reduce((best,e) => Math.abs(e.offset-state.sourceLocation) < Math.abs((best?.offset ?? Infinity)-state.sourceLocation) ? e : best, null);
      if (entry) { const rect = entry.node.parentElement.getBoundingClientRect(); if (rect.top < 40 || rect.bottom > innerHeight - 40) entry.node.parentElement.scrollIntoView({block:'center'}); }
    }
    if (state.selection) {
      const entries = textNodes();
      if (state.selection.length === 0) {
        const caret = entries.find(entry => state.selection.location >= entry.offset &&
          state.selection.location <= entry.offset + entry.node.length);
        if (caret) getSelection().collapse(caret.node, state.selection.location - caret.offset);
        return;
      } const from = entries.find(e => state.selection.location >= e.offset && state.selection.location < e.offset + e.node.length);
      const end = state.selection.location + state.selection.length;
      const to = entries.find(e => end > e.offset && end <= e.offset + e.node.length);
      if (from && to) { const range = document.createRange(); range.setStart(from.node,state.selection.location-from.offset); range.setEnd(to.node,end-to.offset); getSelection().removeAllRanges(); getSelection().addRange(range); }
    }
  };

  let speechNodes = [];
  let speechRange;
  let speechMarks = [];
  const clearSpeechMarks = () => {
    speechMarks.forEach(mark => mark.remove());
    speechMarks = [];
  };
  window.agentMDClearSpokenWord = () => {
    speechRange = null;
    clearSpeechMarks();
  };
  window.agentMDPrepareSpeech = () => {
    window.agentMDClearSpokenWord();
    speechNodes = [];
    if (!document.body.classList.contains("preview-reader")) return "";
    const selection = getSelection();
    const startPoint = selection?.rangeCount && !selection.isCollapsed ? selection.getRangeAt(0).cloneRange() : null;
    startPoint?.collapse(true);
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    let output = "";
    let previousBlock;
    let node;
    while ((node = walker.nextNode())) {
      const parent = node.parentElement;
      if (parent.closest("script,style,button,select,textarea,pre,.code-wrap,.mermaid-block,[hidden],[aria-hidden=true]") ||
          !parent.getClientRects().length || (startPoint && startPoint.comparePoint(node, node.length) < 0)) continue;
      const start = startPoint?.startContainer === node ? startPoint.startOffset : 0;
      const value = node.data.slice(start);
      if (!value.length) continue;
      const block = parent.closest("p,h1,h2,h3,h4,h5,h6,li,th,td,blockquote,div") || document.body;
      if (previousBlock && previousBlock !== block) output += "\n";
      speechNodes.push({node, offset:output.length, start, length:value.length});
      output += value;
      previousBlock = block;
    }
    if (output.trim() && startPoint) selection.removeAllRanges();
    return output.trim() ? output : "";
  };
  const paintSpeech = (follow = false) => {
    clearSpeechMarks();
    if (!speechRange?.startContainer.isConnected) return;
    const box = speechRange.getBoundingClientRect();
    if (follow && (box.top < 0 || box.bottom > innerHeight)) {
      window.scrollBy(0, box.top - innerHeight / 3);
    }
    for (const rect of speechRange.getClientRects()) {
      if (!rect.width || !rect.height) continue;
      const mark = document.createElement("span");
      mark.className = "read-word-highlight";
      mark.setAttribute("aria-hidden", "true");
      Object.assign(mark.style, {left:rect.left+"px",top:rect.top+"px",width:rect.width+"px",height:rect.height+"px"});
      document.body.append(mark);
      speechMarks.push(mark);
    }
  };
  window.agentMDHighlightSpokenWord = (offset, length) => {
    const end = offset + length;
    const first = speechNodes.find(entry => offset >= entry.offset && offset < entry.offset + entry.length);
    const last = speechNodes.find(entry => end > entry.offset && end <= entry.offset + entry.length);
    if (!first?.node.isConnected || !last?.node.isConnected) return;
    const range = document.createRange();
    range.setStart(first.node, first.start + offset - first.offset);
    range.setEnd(last.node, last.start + end - last.offset);
    speechRange = range;
    paintSpeech(true);
  };
  addEventListener("scroll", () => { if (speechRange) paintSpeech(); }, {passive:true});
  addEventListener("resize", () => { if (speechRange) paintSpeech(); });
})();

// Keep selection controls outside the editable body and the Markdown serializer.
(() => {
  const handler = window.webkit?.messageHandlers?.agentUI;
  if (!handler) return;
  const ask = document.createElement('button');
  ask.textContent = '@ Ask';
  ask.type = 'button';
  ask.hidden = true;
  ask.setAttribute('aria-label','Ask an agent about selected text');
  ask.style.cssText = 'position:fixed;z-index:2147483646;background:#265bc5;color:white;font:600 13px -apple-system;padding:6px 12px;border:1px solid #ffffff44;border-radius:9px;box-shadow:0 3px 12px #0002;cursor:pointer;user-select:none';
  document.documentElement.append(ask);
  ask.onmousedown = e => e.preventDefault();
  ask.onclick = () => {
    ask.hidden = true;
    handler.postMessage({ask:true,generation:Number(document.body.dataset.previewGeneration)});
  };
  let frame;
  const refresh = () => {
    clearTimeout(frame);
    frame = setTimeout(() => {
      const sel = getSelection();
      ask.hidden = true;
      if (!sel?.rangeCount || sel.isCollapsed || !String(sel).trim() || !document.body.contains(sel.anchorNode)) return;
      const rect = sel.getRangeAt(0).getClientRects()[0];
      if (!rect || rect.bottom < 0 || rect.top > innerHeight) return;
      ask.style.left = Math.max(6,Math.min(innerWidth-76,rect.left))+'px';
      ask.style.top = (rect.top>40 ? rect.top-36 : Math.min(innerHeight-34,rect.bottom+5))+'px';
      ask.hidden = false;
    });
  };
  document.addEventListener('selectionchange',refresh);
  window.addEventListener('scroll',refresh,true);
  window.addEventListener('resize',refresh);
})();
