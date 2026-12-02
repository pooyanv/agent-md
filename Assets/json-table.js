(() => {
  const record = value => value !== null && typeof value === "object" && !Array.isArray(value);
  const addCell = (row, tag, text) => {
    const cell = row.appendChild(document.createElement(tag));
    cell.textContent = text;
    return cell;
  };
  const compound = value => record(value) || Array.isArray(value);
  const nonempty = value => compound(value) && Object.keys(value).length > 0;
  const setProperty = (object, key, value) => Object.defineProperty(object, key, {
    value, enumerable: true, configurable: true, writable: true
  });
  const renameKey = (objects, oldKey, newKey) => {
    if (oldKey === newKey) return false;
    if (objects.some(object => Object.hasOwn(object, newKey))) throw Error("This key already exists.");
    for (const object of objects) {
      const entries = Object.entries(object);
      for (const [key] of entries) delete object[key];
      for (const [key, value] of entries) setProperty(object, key === oldKey ? newKey : key, value);
    }
    return true;
  };
  const validateNumbers = value => {
    const pending = [value];
    while (pending.length) {
      const item = pending.pop();
      if (compound(item)) for (const child of Object.values(item)) pending.push(child);
      else if (typeof item === "number" && (!Number.isFinite(item) || Number.isInteger(item) && !Number.isSafeInteger(item))) {
        throw Error("This JSON has a number too large to edit safely in the table. Edit the source instead.");
      }
    }
  };
  function enableEdit(host, label, initial, kind, change, editor) {
    if (!editor) return;
    const button = document.createElement("button");
    button.type = "button";
    button.className = "json-cell-edit";
    button.textContent = label || (kind === "key" ? '""' : "—");
    button.setAttribute("aria-label", "Edit JSON " + kind);
    host.replaceChildren(button);
    button.addEventListener("click", event => {
      event.preventDefault();
      event.stopPropagation();
      const input = document.createElement("input");
      input.className = "json-cell-input";
      input.value = initial;
      input.spellcheck = false;
      input.setAttribute("aria-label", kind === "key" ? "JSON key" : "JSON value");
      const message = document.createElement("span");
      message.className = "json-cell-error";
      message.setAttribute("role", "alert");
      host.replaceChildren(input, message);
      const cancel = () => { if (input.isConnected) host.replaceChildren(button); };
      input.addEventListener("blur", cancel);
      input.addEventListener("click", event => event.stopPropagation());
      input.addEventListener("keydown", event => {
        if (event.key !== "Enter" && event.key !== "Escape") return;
        event.preventDefault();
        event.stopPropagation();
        if (event.key === "Escape") { cancel(); button.focus(); return; }
        try {
          const value = kind === "value" ? JSON.parse(input.value) : input.value;
          validateNumbers(editor.root);
          if (kind === "value") validateNumbers(value);
          if (change(value) !== false) editor.commit(editor.root);
          else { cancel(); button.focus(); }
        } catch (error) { message.textContent = error.message; input.setAttribute("aria-invalid", "true"); }
      });
      input.focus();
      input.select();
    });
  }
  const nestedTable = value => nonempty(value) && (!Array.isArray(value) || value.some(compound));
  function addValue(row, value, change, editor, pending, path) {
    const text = value === undefined ? "—" : nestedTable(value) ? "" :
      Array.isArray(value) ? (value.length ? value.map(item => JSON.stringify(item)).join(", ") : "[]") :
      record(value) ? "{}" : String(value);
    const cell = addCell(row, "td", text);
    cell.dataset.kind = value === undefined ? "missing" : typeof value;
    if (nestedTable(value)) {
      cell.classList.add("json-nested-cell");
      const details = cell.appendChild(document.createElement("details"));
      details.open = true;
      const summary = details.appendChild(document.createElement("summary"));
      const count = Array.isArray(value) ? value.length : Object.keys(value).length;
      summary.textContent = Array.isArray(value) ? `${count} items` : `${count} fields`;
      pending.push({container: details, value, path});
    } else if (value !== undefined) {
      enableEdit(cell, text || '""', JSON.stringify(value), "value", change, editor);
    }
  }
  const includesQuery = (value, query) => {
    const pending = [value];
    while (pending.length) {
      const item = pending.pop();
      if (record(item) || Array.isArray(item)) {
        for (const [key, child] of Object.entries(item)) {
          if (!Array.isArray(item) && key.toLowerCase().includes(query)) return true;
          pending.push(child);
        }
      } else if (String(item).toLowerCase().includes(query)) return true;
    }
    return false;
  };
  function resizeHandle(host, axis, resize) {
    const handle = document.createElement("button");
    handle.type = "button";
    handle.className = "json-resize json-resize-" + axis;
    handle.setAttribute("aria-label", axis === "column" ? "Resize column" : "Resize row");
    host.append(handle);
    handle.addEventListener("pointerdown", event => {
      if (event.button !== 0) return;
      event.preventDefault();
      handle.setPointerCapture(event.pointerId);
      const start = axis === "column" ? event.clientX : event.clientY;
      const apply = resize();
      handle.onpointermove = move => apply((axis === "column" ? move.clientX : move.clientY) - start);
      handle.onlostpointercapture = () => { handle.onpointermove = null; };
    });
    handle.addEventListener("keydown", event => {
      const forward = axis === "column" ? "ArrowRight" : "ArrowDown";
      const back = axis === "column" ? "ArrowLeft" : "ArrowUp";
      if (event.key !== forward && event.key !== back) return;
      event.preventDefault();
      resize()(event.key === forward ? 8 : -8);
    });
  }
  function setColumnWidths(table, widths) {
    const columns = table.querySelector(":scope > colgroup") || table.insertBefore(document.createElement("colgroup"), table.tHead);
    widths.forEach((width, index) => {
      const column = columns.children[index] || columns.appendChild(document.createElement("col"));
      column.style.width = width + "px";
    });
    table.style.width = widths.reduce((total, width) => total + width, 0) + "px";
    table.classList.add("json-sized-table");
  }
  function makeTable(value, query, pending, editor, sizes, path) {
    const records = Array.isArray(value) && value.length && value.every(record);
    const keys = records ? [...new Set(value.flatMap(Object.keys))] : record(value) ? Object.keys(value) : [];
    const container = document.createElement("div");
    container.className = "json-grid";
    const table = container.appendChild(document.createElement("table"));
    table.dataset.shape = Array.isArray(value) ? "array" : record(value) ? "object" : "scalar";
    if (records && keys.length) table.style.setProperty("--json-record-width", (keys.length * 100 + 36) + "px");
    if (record(value)) {
      const columns = table.appendChild(document.createElement("colgroup"));
      const keyColumn = columns.appendChild(document.createElement("col"));
      keyColumn.className = "json-key-column";
      const keyLength = keys.reduce((longest, key) => Math.max(longest, key.length), 0);
      keyColumn.style.width = Math.max(76, Math.min(138, keyLength * 7 + 22)) + "px";
      columns.appendChild(document.createElement("col"));
    } else if (records && keys.length) {
      const columns = table.appendChild(document.createElement("colgroup"));
      const index = columns.appendChild(document.createElement("col"));
      index.style.width = "4%";
      const weights = keys.map(key => {
        let length = key.length;
        for (const row of value) {
          if (!Object.hasOwn(row, key)) continue;
          const cell = row[key];
          const size = nestedTable(cell) ? 40 : Array.isArray(cell) ? cell.join(", ").length : String(cell).length;
          length = Math.max(length, size);
        }
        return Math.max(12, Math.min(44, length));
      });
      const total = weights.reduce((sum, weight) => sum + weight, 0);
      for (const weight of weights) columns.appendChild(document.createElement("col")).style.width = (96 * weight / total) + "%";
    }
    const header = table.createTHead().insertRow();
    const headings = records ? ["#", ...keys] : record(value) ? ["Key", "Value"] : Array.isArray(value) ? ["#", "Value"] : ["Value"];
    headings.forEach((title, index) => {
      const heading = addCell(header, "th", title);
      heading.scope = "col";
      if (records && index > 0) enableEdit(heading, title, title, "key", next => {
        if (next !== title && value.some(entry => Object.hasOwn(entry, next))) throw Error("This column already exists.");
        return renameKey(value.filter(entry => Object.hasOwn(entry, title)), title, next);
      }, editor);
    });
    const columnKey = JSON.stringify([path, headings]);
    if (sizes) {
      const saved = sizes.columns.get(columnKey);
      if (saved) setColumnWidths(table, saved);
      [...header.cells].forEach((cell, index) => resizeHandle(cell, "column", () => {
        const widths = [...header.cells].map(item => Math.round(item.getBoundingClientRect().width));
        const start = widths[index];
        return delta => {
          widths[index] = Math.max(40, start + Math.round(delta));
          setColumnWidths(table, widths);
          sizes.columns.set(columnKey, widths);
        };
      }));
    }
    const body = table.createTBody();
    const rows = Array.isArray(value) ? value : record(value) ? keys : [value];
    const entries = [];
    rows.forEach((entry, index) => {
      const matches = !query || (record(value)
        ? entry.toLowerCase().includes(query) || includesQuery(value[entry], query)
        : includesQuery(entry, query));
      if (matches) entries.push({entry, index});
    });
    if (!entries.length) addCell(body.insertRow(), "td", query ? "No matching rows" : "No entries").colSpan = headings.length;
    for (const {entry, index} of entries) {
      const row = body.insertRow();
      if (Array.isArray(value)) addCell(row, "td", index + 1);
      if (records) {
        for (const key of keys) addValue(row, Object.hasOwn(entry, key) ? entry[key] : undefined, next => setProperty(entry, key, next), editor, pending, [...path, index, key]);
      } else {
        const child = record(value) ? value[entry] : entry;
        if (record(value)) {
          const heading = addCell(row, "th", entry);
          heading.scope = "row";
          enableEdit(heading, entry, entry, "key", next => renameKey([value], entry, next), editor);
        }
        addValue(row, child, next => {
          if (compound(value)) setProperty(value, record(value) ? entry : index, next);
          else editor.root = next;
        }, editor, pending, [...path, record(value) ? entry : index]);
      }
      if (sizes) {
        const rowKey = JSON.stringify([path, record(value) ? entry : index]);
        if (sizes.rows.has(rowKey)) row.style.height = sizes.rows.get(rowKey) + "px";
        resizeHandle(row.cells[0], "row", () => {
          const start = Math.round(row.getBoundingClientRect().height);
          return delta => {
            const height = Math.max(22, start + Math.round(delta));
            row.style.height = height + "px";
            sizes.rows.set(rowKey, height);
          };
        });
      }
    }
    return container;
  }
  window.agentMDJSONGrid = (value, query = "", commit, sizes) => {
    const pending = [];
    const editor = commit ? {root:value, commit} : null;
    const root = makeTable(value, query, pending, editor, sizes, []);
    while (pending.length) {
      const nested = pending.pop();
      nested.container.append(makeTable(nested.value, "", pending, editor, sizes, nested.path));
    }
    return root;
  };
  const source = document.querySelector("#source");
  const result = document.querySelector("#result");
  const status = document.querySelector("#status");
  const filePicker = document.querySelector("#file");
  const filter = document.querySelector("#filter");
  const sample = document.querySelector("#sample");
  if (!source || !result) return;
  const sizes = {columns:new Map(), rows:new Map()};
  const exportButton = document.querySelector("#export-html");
  const linkedStatus = document.querySelector("#linked-status");
  let link;
  const sendLinkedDraft = () => {
    if (!link || link.sending || link.stale || link.draft === null) return;
    link.sending = true;
    const draft = link.draft;
    link.draft = null;
    linkedStatus.textContent = "Updating Markdown…";
    window.webkit.messageHandlers.writeLinkedJSON.postMessage({token:link.token, source:draft});
  };
  const publishLinkedDraft = () => {
    if (!link) return;
    link.draft = source.value;
    sendLinkedDraft();
  };
  window.agentMDLinkJSON = ({token, name, source:initial}) => {
    link = {token, draft:null, sending:false, stale:false};
    clearTimeout(timer);
    inputVersion++;
    source.value = initial;
    filter.value = "";
    sizes.columns.clear();
    sizes.rows.clear();
    sample.hidden = true;
    filePicker.closest(".file-button").hidden = true;
    linkedStatus.hidden = false;
    linkedStatus.textContent = `Linked to ${name}. Edits update the Markdown block.`;
    render();
  };
  window.agentMDLinkedJSONResult = ({token, error}) => {
    if (link?.token !== token) return;
    link.sending = false;
    link.stale = Boolean(error);
    linkedStatus.textContent = error || "Updated the Markdown block.";
    sendLinkedDraft();
  };
  function render() {
    exportButton.disabled = true;
    status.classList.remove("error");
    status.textContent = "";
    result.replaceChildren();
    sample.disabled = Boolean(source.value.trim());
    if (!sample.disabled) { status.textContent = "Paste JSON or open a file."; return; }
    let value;
    try { value = JSON.parse(source.value); }
    catch (error) {
      status.textContent = "Invalid JSON. " + error.message;
      status.classList.add("error");
      return;
    }
    exportButton.disabled = false;
    result.append(window.agentMDJSONGrid(value, filter.value.trim().toLowerCase(), updated => {
      inputVersion++;
      clearTimeout(timer);
      source.value = JSON.stringify(updated, null, 2);
      render();
      publishLinkedDraft();
    }, sizes));
  }
  let timer;
  let inputVersion = 0;
  source.addEventListener("input", () => {
    inputVersion++;
    clearTimeout(timer);
    timer = setTimeout(render, 140);
  });
  source.addEventListener("change", () => {
    if (!link) return;
    try { JSON.parse(source.value); } catch { return; }
    publishLinkedDraft();
  });
  filePicker.addEventListener("change", async () => {
    const file = filePicker.files[0];
    filePicker.value = "";
    if (!file) return;
    const version = ++inputVersion;
    try {
      const input = await file.text();
      if (version !== inputVersion) return;
      clearTimeout(timer);
      sizes.columns.clear();
      sizes.rows.clear();
      source.value = input;
      render();
    } catch {
      if (version !== inputVersion) return;
      clearTimeout(timer);
      status.textContent = "Could not read this file.";
      status.classList.add("error");
    }
  });
  filter.addEventListener("input", () => {
    clearTimeout(timer);
    timer = setTimeout(render, 140);
  });
  sample.addEventListener("click", () => {
    if (source.value.trim()) return;
    inputVersion++;
    source.value = JSON.stringify([
      { name: "Notebook", price: 12, stock: { available: true, quantity: 20 } },
      { name: "Pencil", price: 2, stock: { available: false, quantity: 0 } }
    ], null, 2);
    render();
  });
  const pane = document.querySelector("#input-pane");
  const toggle = document.querySelector("#toggle-source");
  const wrap = document.querySelector("#wrap");
  const storePreference = (key, value) => window.webkit?.messageHandlers?.jsonTablePreferences?.postMessage({[key]: value});
  const showSource = (visible) => {
    pane.hidden = !visible;
    document.querySelector("main").classList.toggle("table-only", pane.hidden);
    toggle.textContent = pane.hidden ? "Show JSON" : "Hide JSON";
    toggle.setAttribute("aria-expanded", String(!pane.hidden));
  };
  toggle.addEventListener("click", () => {
    showSource(pane.hidden);
    storePreference("source", !pane.hidden);
  });
  const theme = document.querySelector("#theme");
  try { theme.value = localStorage.getItem("agentmd-json-theme") || "system"; } catch {}
  if (!theme.value) theme.value = "system";
  const applyTheme = () => { document.documentElement.dataset.theme = theme.value; };
  window.agentMDApplyJSONPreferences = (preferences) => {
    if ([...theme.options].some(option => option.value === preferences.theme)) {
      theme.value = preferences.theme;
      applyTheme();
    }
    if (typeof preferences.wrap === "boolean") {
      wrap.checked = preferences.wrap;
      result.classList.toggle("wrap", wrap.checked);
    }
    if (typeof preferences.source === "boolean") showSource(preferences.source);
  };
  theme.addEventListener("change", () => {
    applyTheme();
    storePreference("theme", theme.value);
    try { localStorage.setItem("agentmd-json-theme", theme.value); } catch {}
  });
  window.agentMDJSONExport = () => {
    const snapshot = result.cloneNode(true);
    snapshot.removeAttribute("aria-labelledby");
    snapshot.removeAttribute("tabindex");
    for (const control of snapshot.querySelectorAll(".json-cell-edit, .json-cell-input")) {
      control.replaceWith(document.createTextNode(control.matches("input") ? control.value : control.textContent));
    }
    snapshot.querySelectorAll(".json-cell-error, .json-resize").forEach(element => element.remove());
    const style = getComputedStyle(document.documentElement);
    for (const name of ["--paper", "--panel", "--ink", "--muted", "--line", "--accent"]) {
      snapshot.style.setProperty(name, style.getPropertyValue(name));
    }
    const data = getComputedStyle(result);
    for (const name of ["--json-heading", "--json-text"]) snapshot.style.setProperty(name, data.getPropertyValue(name));
    const name = document.querySelector("#table-name").value.trim();
    if (name) {
      const heading = document.createElement("h2");
      heading.className = "json-report-title";
      heading.classList.toggle("sans", ["notion", "macos", "clean", "paper", "un8-light", "un8-dark"].includes(theme.value));
      heading.textContent = name;
      snapshot.prepend(heading);
    }
    return snapshot.outerHTML;
  };
  exportButton.addEventListener("click", () => {
    window.webkit?.messageHandlers?.exportJSONTable?.postMessage(window.agentMDJSONExport());
  });
  applyTheme();
  render();
  wrap.addEventListener("change", () => {
    result.classList.toggle("wrap", wrap.checked);
    storePreference("wrap", wrap.checked);
  });
})();
