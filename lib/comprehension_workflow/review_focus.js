(() => {
  const panel = document.getElementById('focus-panel');
  const title = document.getElementById('focus-title');
  const level = document.getElementById('focus-level');
  const defaultOption = level.options[0];
  const evidence = document.getElementById('focus-evidence');
  const storageStatus = document.getElementById('focus-storage-status');
  const triggers = Array.from(document.querySelectorAll('.focus-trigger'));
  const knownBlocks = new Set(triggers.map(trigger => trigger.parentElement.id));
  const levels = new Set(Array.from(level.options, option => option.value).filter(Boolean));
  const pageUrl = new URL(location.href);
  pageUrl.hash = '';
  const storageKey = 'comprehension-workflow:focus:' + JSON.stringify([pageUrl.href, panel.dataset.identity]);
  const choices = new Map();
  let activeTrigger;

  function restore() {
    let raw;
    try {
      raw = window.localStorage.getItem(storageKey);
    } catch {
      storageStatus.hidden = false;
      return;
    }
    let saved;
    try {
      saved = JSON.parse(raw);
    } catch {
      return;
    }
    if (!saved || Array.isArray(saved) || typeof saved !== 'object') return;
    for (const [id, value] of Object.entries(saved)) {
      if (knownBlocks.has(id) && levels.has(value)) choices.set(id, value);
    }
  }

  function save() {
    try {
      const storage = window.localStorage;
      storage.setItem(storageKey, JSON.stringify(Object.fromEntries(choices)));
    } catch {
      storageStatus.hidden = false;
    }
  }

  function placePanel() {
    if (!activeTrigger) return;
    const margin = 12;
    const anchor = activeTrigger.getBoundingClientRect();
    const below = Math.max(0, innerHeight - anchor.bottom - margin * 2);
    const above = Math.max(0, anchor.top - margin * 2);
    const available = Math.max(0, innerHeight - margin * 2);
    panel.style.maxHeight = available + 'px';
    const wanted = panel.getBoundingClientRect().height;
    const belowAnchor = wanted <= below || below >= above;
    const side = belowAnchor ? below : above;
    const height = Math.min(wanted, side >= 140 ? side : available);
    panel.style.maxHeight = height + 'px';
    const width = panel.getBoundingClientRect().width;
    const top = belowAnchor ? anchor.bottom + margin : anchor.top - margin - height;
    panel.style.left = Math.max(margin, Math.min(anchor.left, innerWidth - width - margin)) + 'px';
    panel.style.top = Math.max(margin, Math.min(top, innerHeight - height - margin)) + 'px';
  }

  function open(trigger) {
    if (activeTrigger) activeTrigger.setAttribute('aria-expanded', 'false');
    activeTrigger = trigger;
    const id = trigger.parentElement.id;
    const context = document.getElementById('focus-evidence-' + id);
    title.textContent = id + ' · ' + context.dataset.blockTitle;
    defaultOption.textContent = 'Policy Default · ' + context.dataset.level;
    level.value = choices.get(id) || '';
    evidence.replaceChildren(context.content.cloneNode(true));
    trigger.setAttribute('aria-expanded', 'true');
    panel.hidden = false;
    panel.scrollTop = 0;
    placePanel();
    level.focus({ preventScroll: true });
  }

  function close() {
    if (!activeTrigger) return;
    const trigger = activeTrigger;
    activeTrigger = undefined;
    panel.hidden = true;
    trigger.setAttribute('aria-expanded', 'false');
    trigger.focus({ preventScroll: true });
  }

  restore();
  for (const trigger of triggers) trigger.addEventListener('click', () => open(trigger));
  level.addEventListener('change', () => {
    if (!activeTrigger) return;
    const id = activeTrigger.parentElement.id;
    if (levels.has(level.value)) choices.set(id, level.value);
    else choices.delete(id);
    save();
    placePanel();
  });
  document.getElementById('focus-close').addEventListener('click', close);
  document.addEventListener('keydown', event => {
    if (event.key === 'Escape' && activeTrigger) {
      event.preventDefault();
      close();
    }
  });
  window.addEventListener('resize', placePanel);
  window.addEventListener('scroll', event => {
    if (event.target !== panel) placePanel();
  }, { capture: true, passive: true });
  document.getElementById('focus-script-unavailable').hidden = true;
})();
