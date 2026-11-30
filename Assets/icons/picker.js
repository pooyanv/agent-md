(() => {
  const {emoji, icons} = window.agentIconCatalog;
  const grid = document.querySelector("#grid");
  const search = document.querySelector("#search");
  const style = document.querySelector("#style");
  const color = document.querySelector("#color");
  const options = document.querySelector("#options");
  const status = document.querySelector("#status");
  const emojiButton = document.querySelector("#emoji");
  const iconsButton = document.querySelector("#icons");
  let mode = "emoji";
  let matches = [];
  let shown = 0;
  const send = value => window.webkit?.messageHandlers?.iconPicked?.postMessage(value);
  function addBatch() {
    const end = Math.min(shown + 160, matches.length);
    const fragment = document.createDocumentFragment();
    for (; shown < end; shown++) {
      const item = matches[shown];
      const button = document.createElement("button");
      button.type = "button";
      button.title = mode === "emoji" ? item.name : item;
      button.setAttribute("aria-label", button.title);
      if (mode === "emoji") {
        button.textContent = item.emoji;
        button.onclick = () => send(item.emoji);
      } else {
        const codes = icons[item][style.value];
        if (!codes) continue;
        button.style.fontFamily = "ph-" + style.value;
        button.style.color = color.value;
        if (codes.length > 1) {
          const layers = document.createElement("span");
          layers.className = "duo";
          for (const [index, code] of codes.entries()) {
            const layer = document.createElement("span");
            layer.textContent = String.fromCodePoint(code);
            if (index === 0) layer.className = "back";
            layers.appendChild(layer);
          }
          button.appendChild(layers);
        } else button.textContent = String.fromCodePoint(codes[0]);
        button.onclick = () => send(`ph:${style.value}:${color.value.slice(1)}:${item}`);
      }
      fragment.appendChild(button);
    }
    grid.appendChild(fragment);
    status.textContent = `${matches.length} icons`;
  }
  function render() {
    const query = search.value.trim().toLowerCase();
    matches = mode === "emoji"
      ? emoji.filter(item => (item.name + " " + item.group).toLowerCase().includes(query))
      : Object.keys(icons).filter(name => name.includes(query) && icons[name][style.value]);
    grid.replaceChildren();
    grid.scrollTop = 0;
    shown = 0;
    addBatch();
  }
  grid.addEventListener("scroll", () => { if (grid.scrollTop + grid.clientHeight >= grid.scrollHeight - 100 && shown < matches.length) addBatch(); });
  emojiButton.onclick = () => { mode = "emoji"; emojiButton.setAttribute("aria-pressed","true"); iconsButton.setAttribute("aria-pressed","false"); options.hidden = true; render(); };
  iconsButton.onclick = () => { mode = "icons"; emojiButton.setAttribute("aria-pressed","false"); iconsButton.setAttribute("aria-pressed","true"); options.hidden = false; render(); };
  search.addEventListener("input",render);
  style.addEventListener("change",render);
  color.addEventListener("input",render);
  document.querySelector("#reset").onclick = () => send("");
  render();
})();
