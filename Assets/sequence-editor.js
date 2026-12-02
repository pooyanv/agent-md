(() => {
  const arrows = [
    ["->>", "Solid arrow"], ["-->>", "Dashed arrow"], ["->", "Solid line"],
    ["-->", "Dashed line"], ["-x", "Solid cross"], ["--x", "Dashed cross"],
    ["-)", "Solid open arrow"], ["--)", "Dashed open arrow"],
    ["<<->>", "Solid two-way arrow"], ["<<-->>", "Dashed two-way arrow"]
  ];
  const parse = source => {
    const [header, ...lines] = source.trim().split(/\r?\n/);
    if (!/^sequenceDiagram$/i.test(header.trim())) return null;
    const people = new Map(), messages = [], comments = [];
    for (const raw of lines) {
      const line = raw.trim();
      if (!line) continue;
      if (line.startsWith("%%") && !line.startsWith("%%{")) { comments.push(raw); continue; }
      const person = line.match(/^(participant|actor)\s+([a-zA-Z_][\w-]*)(?:\s+as\s+(.+))?$/);
      if (person) {
        people.set(person[2], {id:person[2], kind:person[1], name:person[3] || person[2]});
        continue;
      }
      const message = line.match(/^([a-zA-Z_][\w-]*?)\s*(<<-->>|<<->>|-->>|->>|-->|->|--x|-x|--\)|-\))\s*([a-zA-Z_][\w-]*)\s*:\s*(.+)$/);
      if (!message) return null;
      const [,from,arrow,to,label] = message;
      for (const id of [from,to]) if (!people.has(id)) people.set(id,{id,kind:"participant",name:id});
      messages.push({from,arrow,to,label});
    }
    return {people:[...people.values()],messages,comments};
  };
  const serialize = model => ["sequenceDiagram", ...model.comments,
    ...model.people.map(({kind,id,name}) => `    ${kind} ${id}${name === id ? "" : " as " + name}`),
    ...model.messages.map(({from,arrow,to,label}) => `    ${from}${arrow}${to}: ${label}`)].join("\n");
  const element = (tag, text) => {
    const node = document.createElement(tag);
    if (text) node.textContent = text;
    return node;
  };
  const install = () => document.querySelectorAll(".mermaid-block").forEach(block => {
    if (block.dataset.sequenceInstalled) return;
    const area = block.querySelector(".diagram-editor");
    const toolbar = block.querySelector(".diagram-toolbar");
    const diagram = block.querySelector(".mermaid-diagram");
    if (!area || !toolbar || !diagram || area.readOnly) return;
    block.dataset.sequenceInstalled = "true";
    const toggle = element("button","Edit sequence");
    toggle.type = "button";
    toggle.className = "sequence-toggle";
    toggle.setAttribute("aria-expanded","false");
    toolbar.append(toggle);
    const panel = element("section");
    panel.className = "sequence-editor canvas-tools";
    panel.contentEditable = "false";
    panel.hidden = !document.body.classList.contains("standalone-canvas");
    toolbar.after(panel);
    panel.addEventListener("input",event=>event.stopPropagation());
    let model, selected, status, publishing = false;
    const button = (parent,text,action,label) => {
      const control = element("button",text);
      control.type = "button";
      if (label) control.setAttribute("aria-label",label);
      control.addEventListener("click",action);
      parent.append(control);
      return control;
    };
    const field = (parent,label,current,choices) => {
      const control = element(choices ? "select" : "input");
      if (choices) for (const [value,name] of choices) control.add(new Option(name,value));
      control.value = current;
      if (!choices) control.type = "text";
      control.setAttribute("aria-label",label);
      parent.append(control);
      return control;
    };
    const clean = input => input.trim().replaceAll(";", "#59;");
    const publish = (redraw = true) => {
      publishing = true;
      area.value = serialize(model);
      area.dispatchEvent(new Event("input",{bubbles:true}));
      publishing = false;
      if (redraw) render();
    };
    const move = (list,index,delta) => {
      const target = index + delta;
      if (target < 0 || target >= list.length) return;
      [list[index],list[target]] = [list[target],list[index]];
      publish();
    };
    let draggedRow;
    const dragHandle = (row,list,index,label) => {
      const grip = element("span","⠿");
      grip.title = "Drag "+label;
      row.append(grip);
      grip.className = "sequence-grip";
      grip.draggable = true;
      grip.addEventListener("dragstart",event=>{
        draggedRow = {list,index};
        event.dataTransfer.setData("text/plain",label);
        event.dataTransfer.effectAllowed = "move";
      });
      grip.addEventListener("dragend",()=>{draggedRow = null;});
      row.addEventListener("dragover",event=>{
        if (draggedRow?.list !== list) return;
        event.preventDefault();
        event.dataTransfer.dropEffect = "move";
      });
      row.addEventListener("drop",event=>{
        if (draggedRow?.list !== list || draggedRow.index === index) return;
        event.preventDefault();
        const [item] = list.splice(draggedRow.index,1);
        list.splice(index,0,item);
        draggedRow = null;
        publish();
      });
    };
    const rowControls = (row,list,index,label,remove,orientation) => {
      button(row,orientation ? "←" : "↑",()=>move(list,index,-1),"Move "+label+" earlier").disabled = index === 0;
      button(row,orientation ? "→" : "↓",()=>move(list,index,1),"Move "+label+" later").disabled = index === list.length - 1;
      button(row,"Delete",remove,"Delete "+label);
    };
    const render = () => {
      if (panel.hidden || !model) return;
      panel.replaceChildren();
      const people = element("div"); people.className = "sequence-list";
      people.append(element("strong","Participants"));
      model.people.forEach((person,index)=>{
        const row = element("div"); row.className = "sequence-row";
        dragHandle(row,model.people,index,person.name);
        const title = field(row,"Participant "+(index+1)+" name",person.name);
        title.addEventListener("change",()=>{person.name = clean(title.value) || person.id;
          panel.querySelectorAll("option").forEach(option=>{
            if (option.value === person.id) option.textContent = person.name;
          });
          publish(false);});
        const kind = field(row,"Participant "+(index+1)+" type",person.kind,[["participant","Participant"],["actor","Actor"]]);
        kind.addEventListener("change",()=>{person.kind = kind.value; publish(false);});
        rowControls(row,model.people,index,person.name,()=>{
          if (model.messages.some(message=>[message.from,message.to].includes(person.id))) {
            status.textContent = "Move or delete this participant's messages first.";
            return;
          }
          model.people.splice(index,1); publish();
        },true);
        people.append(row);
      });
      button(people,"Add participant",()=>{
        let number=1;
        while (model.people.some(person=>person.id === "P"+number)) number++;
        model.people.push({id:"P"+number,name:"Participant "+number,kind:"participant"}); publish();
        peopleFocus();
      });
      const messages = element("div"); messages.className = "sequence-list";
      messages.append(element("strong","Messages"));
      const choices = model.people.map(({id,name})=>[id,name]);
      model.messages.forEach((message,index)=>{
        const row = element("div"); row.className = "sequence-row sequence-message";
        dragHandle(row,model.messages,index,"message "+(index+1));
        for (const [key,label,options] of [["from","From",choices],["arrow","Arrow",arrows],["to","To",choices],["label","Message",null]]) {
          const control = field(row,label+" "+(index+1),message[key],options);
          if (key === "label" && message === selected) control.dataset.sequenceSelected = "";
          control.addEventListener("change",()=>{message[key] = options ? control.value : clean(control.value) || "Message";publish(false);});
        }
        rowControls(row,model.messages,index,"message "+(index+1),()=>{
          model.messages.splice(index,1); publish();
        },false);
        messages.append(row);
      });
      button(messages,"Add message",()=>{
        const [from,to=from] = model.people;
        selected = {from:from.id,to:to.id,arrow:"->>",label:"New message"};
        model.messages.push(selected);publish();
        panel.querySelector("[data-sequence-selected]")?.select();
      }).disabled = !model.people.length;
      status = element("p");status.setAttribute("role","status");
      panel.append(people,messages,status);
    };
    const peopleFocus = () => [...panel.querySelectorAll('input[aria-label^="Participant"]')].at(-1)?.select();
    const update = () => {
      if (publishing) return;
      model = parse(area.value);
      toggle.hidden = !model;
      block.classList.toggle("sequence-visual", Boolean(model));
      if (!model) panel.hidden = true;
      toggle.setAttribute("aria-expanded",String(!panel.hidden));
      render();
    };
    toggle.addEventListener("click",()=>{
      panel.hidden = !panel.hidden;
      toggle.setAttribute("aria-expanded",String(!panel.hidden));
      if (!panel.hidden) render();
    });
    diagram.addEventListener("dblclick",event=>{
      if (!model) return;
      const person = event.target.closest("text.actor");
      if (person) {
        const index = model.people.findIndex(entry=>entry.name === person.textContent.trim());
        if (index >= 0) {
          panel.hidden = false;
          toggle.setAttribute("aria-expanded","true");
          render();
          const control = panel.querySelector(`input[aria-label="Participant ${index+1} name"]`);
          control?.focus();
          control?.select();
        }
        return;
      }
      const label = event.target.closest(".messageText");
      const labels = [...diagram.querySelectorAll(".messageText")];
      if (!label || labels.length !== model.messages.length) return;
      selected = model.messages[labels.indexOf(label)];
      panel.hidden = false;
      toggle.setAttribute("aria-expanded","true");
      render();
      const control = panel.querySelector("[data-sequence-selected]");
      control?.focus();
      control?.select();
    });
    area.addEventListener("input",update);
    update();
  });
  document.addEventListener("agentmd-diagrams-created",install);
  install();
})();
