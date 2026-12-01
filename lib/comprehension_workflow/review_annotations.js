function designReviewAnnotations(submissionStatus) {
  const panel = document.getElementById('annotation-panel');
  const editor = document.getElementById('annotation-editor');
  const category = document.getElementById('annotation-category');
  const comment = document.getElementById('annotation-comment');
  const remove = document.getElementById('remove-annotation');
  const closeButton = document.getElementById('close-annotation');
  const overview = document.getElementById('annotation-overview');
  const list = document.getElementById('annotation-list');
  const discard = document.getElementById('discard-annotations');
  const targets = new Map(JSON.parse(panel.dataset.targets).map(target => [target.id, target]));
  const buttons = new Map([...document.querySelectorAll('[data-annotate]')].map(button => [button.dataset.annotate, button]));
  const drafts = new Map();
  let active;

  function dirty() {
    const saved = drafts.get(active);
    return active && (category.value !== (saved?.category ?? category.options[0].value) ||
      comment.value !== (saved?.comment ?? ''));
  }

  function close() {
    if (!active) return;
    const button = buttons.get(active);
    button.setAttribute('aria-expanded', 'false');
    document.getElementById(active).classList.remove('annotation-selected');
    active = undefined;
    panel.hidden = true;
    document.body.classList.remove('annotation-open');
    button.focus({ preventScroll: true });
  }

  function open(id) {
    if (active === id) {
      comment.focus({ preventScroll: true });
      return;
    }
    if (dirty()) {
      editor.querySelector('[role=status]').textContent = 'Save or close this annotation before opening another.';
      comment.focus({ preventScroll: true });
      return;
    }
    close();
    const target = targets.get(id);
    const saved = drafts.get(id);
    active = id;
    document.getElementById('annotation-title').textContent = target.title;
    document.getElementById('annotation-target').textContent = target.label + ' · ' + id;
    document.getElementById('annotation-context').textContent = target.excerpt;
    category.value = saved?.category ?? category.options[0].value;
    comment.value = saved?.comment ?? '';
    comment.setCustomValidity('');
    editor.querySelector('[role=status]').textContent = '';
    remove.hidden = !saved;
    panel.hidden = false;
    panel.scrollTop = 0;
    document.body.classList.add('annotation-open');
    buttons.get(id).setAttribute('aria-expanded', 'true');
    const element = document.getElementById(id);
    element.classList.add('annotation-selected');
    element.closest('pre')?.scrollTo({ left: 0 });
    buttons.get(id).scrollIntoView({ block: 'nearest', inline: 'nearest' });
    category.focus({ preventScroll: true });
  }

  function refresh() {
    overview.hidden = drafts.size === 0;
    list.replaceChildren();
    for (const [id, button] of buttons) {
      const saved = drafts.get(id);
      button.toggleAttribute('data-saved', Boolean(saved));
      button.textContent = saved ? '1' : '＋';
      const label = (saved ? 'Edit annotation for ' : 'Annotate ') + id;
      button.setAttribute('aria-label', label);
      button.title = label;
      if (!saved) continue;

      const row = document.createElement('li');
      const edit = document.createElement('button');
      edit.type = 'button';
      edit.textContent = 'Edit ' + id + ' · ' + targets.get(id).title;
      edit.addEventListener('click', () => open(id));
      const detail = document.createElement('p');
      const categoryLabel = [...category.options].find(option => option.value === saved.category).textContent;
      detail.textContent = categoryLabel + ' · ' + saved.comment;
      row.append(edit, detail);
      list.append(row);
    }
    submissionStatus.textContent = '';
  }

  for (const [id, button] of buttons) button.addEventListener('click', () => open(id));
  comment.addEventListener('input', () => comment.setCustomValidity(''));
  editor.addEventListener('submit', event => {
    event.preventDefault();
    const text = comment.value.trim();
    if (!text) {
      comment.setCustomValidity('Enter an annotation comment.');
      comment.reportValidity();
      return;
    }
    const target = targets.get(active);
    drafts.set(active, { target_type: target.target_type, target_id: active, category: category.value, comment: text });
    close();
    refresh();
  });
  remove.addEventListener('click', () => {
    drafts.delete(active);
    close();
    refresh();
  });
  discard.addEventListener('click', () => {
    close();
    drafts.clear();
    refresh();
    document.querySelector('#review-submission input').focus({ preventScroll: true });
    submissionStatus.textContent = 'Draft annotations discarded.';
  });
  closeButton.addEventListener('click', close);
  panel.addEventListener('keydown', event => {
    if (event.key === 'Escape') {
      event.stopPropagation();
      close();
    }
  });

  return {
    dirty,
    entries: () => [...drafts.values()],
    lock: disabled => {
      for (const button of buttons.values()) button.disabled = disabled;
      overview.inert = disabled;
      panel.inert = disabled;
    },
    finish: () => {
      close();
      overview.hidden = true;
    }
  };
}
