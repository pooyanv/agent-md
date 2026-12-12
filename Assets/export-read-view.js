const pendingDiagrams = () => [...document.querySelectorAll('.mermaid-diagram[data-render-ticket]')]
  .some(diagram => !diagram.querySelector('svg') && !diagram.closest('.mermaid-error'));
for (let tries = 0; pendingDiagrams() && tries < 120; tries++) {
  await new Promise(resolve => setTimeout(resolve, 50));
}
if (pendingDiagrams()) throw new Error('Wait for the Mermaid diagram to render, then export again.');
await document.fonts.ready;

const body = document.body.cloneNode(true);
body.removeAttribute('data-document-url');
body.removeAttribute('data-preview-generation');
body.removeAttribute('data-diagram-editable');
body.querySelectorAll('script, link, style:not(svg style), .diagram-toolbar, .diagram-editor, .canvas-dock, .canvas-zoom, .canvas-tools, .canvas-options, .canvas-hint, .canvas-context-toolbar, .canvas-shape-palette, .canvas-settings-panel, .code-actions, .copy-code, .code-wrap-toggle, .json-table-toggle, .add-row, .add-column, .slash-command-menu').forEach(node => node.remove());
body.querySelectorAll('[contenteditable], [spellcheck], [tabindex]').forEach(node => {
  for (const attribute of ['contenteditable', 'spellcheck', 'tabindex']) node.removeAttribute(attribute);
});
body.querySelectorAll('.md-definition-source').forEach(node => node.remove());
body.querySelectorAll('code[data-agentmd-hex-chip="box"]').forEach(node => {
  delete node.dataset.agentmdHexChip;
  node.style.removeProperty('--hex-chip-color');
  node.style.removeProperty('--hex-chip-ink');
  if (!node.getAttribute('style')) node.removeAttribute('style');
});
body.querySelectorAll('code[data-agentmd-hex-chip="value"]').forEach(code => {
  const color = code.style.getPropertyValue('--hex-chip-color').trim();
  if (!/^#[a-f0-9]{6}$/i.test(color)) return;
  const walker = document.createTreeWalker(code, NodeFilter.SHOW_TEXT);
  while (walker.nextNode()) {
    const node = walker.currentNode;
    const match = [...node.data.matchAll(/(?<![\w#])#[a-f0-9]{6}(?!\w)/gi)].find(value => value[0] === color);
    if (!match) continue;
    const range = document.createRange();
    range.setStart(node, match.index);
    range.setEnd(node, match.index + 7);
    const value = document.createElement('span');
    value.style.backgroundColor = color;
    value.style.color = code.style.getPropertyValue('--hex-chip-ink');
    range.surroundContents(value);
    break;
  }
});
body.querySelectorAll('a[href]').forEach(link => {
  const href = link.getAttribute('href');
  const source = link.dataset.markdownHref;
  if (href.startsWith('file:')) {
    if (source && !source.startsWith('/') && !/^[\w+.-]+:/.test(source)) link.setAttribute('href', source);
    else link.removeAttribute('href');
  }
  link.removeAttribute('data-markdown-href');
});
const images = [];
body.querySelectorAll('img').forEach(image => {
  const source = image.getAttribute('src');
  image.removeAttribute('data-markdown-src');
  if (source?.startsWith('agentmd-file://local/')) {
    images.push(source);
    image.setAttribute('src', `${imageMarker}-${images.length - 1}`);
  }
});
return {
  body: body.outerHTML,
  styles: [...document.head.querySelectorAll('style')].map(style => style.textContent).join('\n'),
  images,
  un8: body.classList.contains("un8"),
  scheme: body.matches('.dark,.evening,.un8-dark') ? 'dark' : 'light'
};
