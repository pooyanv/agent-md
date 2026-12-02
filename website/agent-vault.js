const dialog = document.querySelector("[data-workflow-dialog]");
const guides = document.querySelector("[data-workflow-details]");
const dialogBody = dialog.querySelector("[data-dialog-body]");
const closeGuide = dialog.querySelector(".dialog-close");
const copyStatus = dialog.querySelector("[data-copy-status]");
let guideLink;

function addCopyButton(guide) {
  if (!navigator.clipboard?.writeText) return;
  const prompt = guide.querySelector("blockquote");
  const button = document.createElement("button");
  button.type = "button";
  button.className = "copy";
  button.textContent = "Copy prompt";
  let reset;
  button.addEventListener("click", async () => {
    clearTimeout(reset);
    try {
      await navigator.clipboard.writeText(prompt.textContent.trim());
      button.textContent = "Copied";
      copyStatus.textContent = "Prompt copied.";
    } catch {
      const selection = window.getSelection();
      if (selection) {
        const range = document.createRange();
        range.selectNodeContents(prompt);
        selection.removeAllRanges();
        selection.addRange(range);
      }
      copyStatus.textContent = "Copy the selected prompt with Command-C.";
      button.textContent = "Press ⌘C";
    }
    reset = setTimeout(() => {
      button.textContent = "Copy prompt";
      copyStatus.textContent = "";
    }, 2500);
  });
  prompt.before(button);
}

if (typeof dialog.showModal === "function") {
  guides.hidden = true;
  dialog.setAttribute("aria-labelledby", "guide-title");
  for (const link of document.querySelectorAll(".workflow-card a")) {
    link.setAttribute("aria-haspopup", "dialog");
    link.addEventListener("click", (event) => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      const guide = guides.querySelector(link.hash).cloneNode(true);
      guide.removeAttribute("id");
      guide.querySelector("h3").id = "guide-title";
      event.preventDefault();
      guideLink = link;
      dialogBody.replaceChildren(guide);
      addCopyButton(guide);
      dialog.showModal();
      dialog.scrollTop = 0;
      closeGuide.focus();
    });
  }
  closeGuide.addEventListener("click", () => dialog.close());
  dialog.addEventListener("close", () => {
    copyStatus.textContent = "";
    guideLink?.focus();
  });
  const guideFromHash = Array.from(document.querySelectorAll(".workflow-card a"))
    .find((link) => link.hash === location.hash);
  guideFromHash?.click();
}

const themePicker = document.querySelector("[data-vault-theme]");
const pageTheme = document.documentElement;
const allowedThemes = Array.from(themePicker.options, (option) => option.value);
const requestedTheme = new URLSearchParams(location.search).get("theme");
let savedTheme;
try {
  savedTheme = localStorage.getItem("agentmd-vault-theme") || localStorage.getItem("agentmd-theme");
} catch {
  // A local preview can block storage.
}

function setTheme(theme) {
  if (!allowedThemes.includes(theme)) return;
  pageTheme.dataset.theme = theme;
  themePicker.value = theme;
}

setTheme([requestedTheme, savedTheme, pageTheme.dataset.theme].find((theme) => allowedThemes.includes(theme)));
themePicker.parentElement.hidden = false;
themePicker.addEventListener("change", () => {
  setTheme(themePicker.value);
  try {
    localStorage.setItem("agentmd-vault-theme", themePicker.value);
  } catch {
    // The theme can still change for this view.
  }
});

const demoPages = {
  edit: ["Tasks / LAUNCH-04", "Launch plan", "Start with five customers on Monday.", "Codex", "Updated the risks and saved a handoff.", "Claude Code", "Read the handoff and started the release review."],
  find: ["Knowledge / Decisions", "Decisions", "Launch moved to Monday so the support team can cover the first rollout.", "Source", "Friday launch meeting", "Codex", "Found the decision and cited this note."],
  template: ["Playbook / Release", "Release checklist", "Confirm the support owner, test the signup flow, and review the rollback plan.", "Claude Code", "Read the checklist before starting the review.", "Output", "Saved findings in Launch review.md."],
  prompt: ["Projects / Support assistant", "Support assistant", "Project goal: Guide customers through setup one question at a time.", "Subpages", "v001.md, v002.md, v003.md", "Latest", "Open v003.md to read the saved prompt."],
  version: ["Support assistant / v003", "v003", "Ask one question at a time. Wait for the customer’s reply before giving another step.", "Codex", "Saved the complete revision under the project.", "Earlier versions", "v001.md and v002.md"],
  handoff: ["Handoffs / LAUNCH-04", "LAUNCH-04 handoff", "The launch risks are updated. Next: review the release checklist and confirm Monday’s support owner.", "Codex", "Saved the handoff and released the task.", "Claude Code", "Read the latest update and picked up the review."],
};

const demoFiles = Array.from(document.querySelectorAll("[data-demo]"));
const demoPage = document.querySelector("[data-demo-page]");
for (const file of demoFiles) {
  file.addEventListener("click", () => {
    const key = file.dataset.demo;
    const fields = demoPages[key];
    const slots = demoPage.querySelectorAll(".path, h2, .sheet-line, li b, li span");
    slots.forEach((slot, index) => { slot.textContent = fields[index]; });
    demoFiles.forEach((item) => item.setAttribute("aria-pressed", String(item === file)));
    demoPage.querySelector(".demo-link").hash = "workflow-" + (key === "version" ? "prompt" : key);
  });
}
demoPage.querySelector(".demo-link").addEventListener("click", (event) => {
  const link = Array.from(document.querySelectorAll(".workflow-card a"))
    .find((item) => item.hash === event.currentTarget.hash);
  if (!link || typeof dialog.showModal !== "function") return;
  event.preventDefault();
  link.click();
  guideLink = event.currentTarget;
});

function configureEmbeddedGuide(theme) {
  pageTheme.dataset.embedded = "true";
  setTheme(theme);
}
