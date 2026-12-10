function designReviewAnnotations(submissionStatus) {
  const panel = document.getElementById('annotation-panel');
  const editor = document.getElementById('annotation-editor');
  const category = document.getElementById('annotation-category');
  const comment = document.getElementById('annotation-comment');
  const add = document.getElementById('add-annotation');
  const remove = document.getElementById('remove-annotation');
  const closeButton = document.getElementById('close-annotation');
  const overview = document.getElementById('annotation-overview');
  const list = document.getElementById('annotation-list');
  const discard = document.getElementById('discard-annotations');
  const targets = new Map(JSON.parse(panel.dataset.targets).map(target => [target.id, target]));
  const buttons = new Map([...document.querySelectorAll('[data-annotate]')].map(button => [button.dataset.annotate, button]));
  const drafts = new Map();
  let active;
  let editing;

  function dirty() {
    return active && (category.value !== (editing?.category ?? category.options[0].value) ||
      comment.value !== (editing?.comment ?? ''));
  }

  function close() {
    if (!active) return;
    const button = buttons.get(active);
    button.setAttribute('aria-expanded', 'false');
    document.getElementById(active).classList.remove('annotation-selected');
    active = undefined;
    editing = undefined;
    panel.hidden = true;
    document.body.classList.remove('annotation-open');
    button.focus({ preventScroll: true });
  }

  function open(id, saved) {
    if (active === id && editing === saved) {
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
    active = id;
    editing = saved;
    document.getElementById('annotation-title').textContent = target.title;
    document.getElementById('annotation-target').textContent = target.label + ' · ' + id;
    document.getElementById('annotation-context').textContent = target.excerpt;
    category.value = saved?.category ?? category.options[0].value;
    comment.value = saved?.comment ?? '';
    comment.setCustomValidity('');
    editor.querySelector('[role=status]').textContent = '';
    add.hidden = !saved;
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
      const annotations = drafts.get(id) ?? [];
      const count = annotations.length;
      button.toggleAttribute('data-saved', count > 0);
      button.textContent = count ? String(count) : '＋';
      const label = count ? `${count} ${count === 1 ? 'annotation' : 'annotations'} for ${id}` : 'Annotate ' + id;
      button.setAttribute('aria-label', label);
      button.title = label;
      for (const [index, saved] of annotations.entries()) {
        const row = document.createElement('li');
        const edit = document.createElement('button');
        edit.type = 'button';
        const editLabel = count === 1 ? 'Edit' : `Edit annotation ${index + 1} for`;
        edit.textContent = editLabel + ' ' + id + ' · ' + targets.get(id).title;
        edit.addEventListener('click', () => open(id, saved));
        const detail = document.createElement('p');
        const categoryLabel = [...category.options].find(option => option.value === saved.category).textContent;
        detail.textContent = categoryLabel + ' · ' + saved.comment;
        row.append(edit, detail);
        list.append(row);
      }
    }
    submissionStatus.textContent = '';
  }

  for (const [id, button] of buttons) button.addEventListener('click', () => open(id, drafts.get(id)?.[0]));
  add.addEventListener('click', () => open(active));
  comment.addEventListener('input', () => comment.setCustomValidity(''));
  editor.addEventListener('submit', event => {
    event.preventDefault();
    const text = comment.value.trim();
    if (!text) {
      comment.setCustomValidity('Enter an annotation comment.');
      comment.reportValidity();
      return;
    }
    if (editing) {
      editing.category = category.value;
      editing.comment = text;
    } else {
      const target = targets.get(active);
      const annotations = drafts.get(active) ?? [];
      annotations.push({ target_type: target.target_type, target_id: active, category: category.value, comment: text });
      drafts.set(active, annotations);
    }
    close();
    refresh();
  });
  remove.addEventListener('click', () => {
    const remaining = drafts.get(active).filter(annotation => annotation !== editing);
    if (remaining.length) drafts.set(active, remaining);
    else drafts.delete(active);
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
    entries: () => [...drafts.values()].flat(),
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
