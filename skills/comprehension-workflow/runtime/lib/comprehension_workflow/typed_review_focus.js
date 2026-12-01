(() => {
  const identity = document.body.dataset.focusIdentity;
  const storageKey = 'comprehension-workflow:typed-focus:' + identity;
  const status = document.getElementById('focus-storage-status');
  const controls = new Map();
  const overrides = new Map();
  let canSave = true;

  function reportStorage(message) {
    status.textContent = message;
    status.hidden = false;
    canSave = false;
  }

  function keyFor(type, id) {
    return JSON.stringify([type, id]);
  }

  const orderedControls = [...document.querySelectorAll('.focus-control')]
    .sort((left, right) => Number(left.dataset.targetOrder) - Number(right.dataset.targetOrder));
  for (const control of orderedControls) {
    const { targetType, targetId } = control.dataset;
    const select = control.querySelector('select');
    controls.set(keyFor(targetType, targetId), { targetType, targetId, select });
  }

  function canonicalOverrides() {
    return [...controls].flatMap(([key, { targetType, targetId }]) => {
      const level = overrides.get(key);
      return level ? [{ target_type: targetType, target_id: targetId, level }] : [];
    });
  }

  function restore() {
    let raw = null;
    try {
      raw = localStorage.getItem(storageKey);
    } catch {
      reportStorage('Saved Focus could not be read for this review. Changes apply only on this open page.');
    }
    try {
      const record = raw === null
        ? { identity, overrides: JSON.parse(document.body.dataset.initialFocus) }
        : JSON.parse(raw);
      if (record?.identity !== identity || !Array.isArray(record.overrides)) {
        throw new Error('Different identity');
      }
      const restored = new Map();
      for (const entry of record.overrides) {
        const key = keyFor(entry.target_type, entry.target_id);
        const control = controls.get(key);
        const validLevel = control && [...control.select.options].some(option => option.value === entry.level);
        if (!entry.level || !validLevel || restored.has(key)) throw new Error('Invalid Focus override');
        restored.set(key, entry.level);
      }
      for (const [key, level] of restored) {
        if (level !== controls.get(key).select.dataset.recommendation) overrides.set(key, level);
      }
    } catch {
      reportStorage('Saved Focus could not be read for this review. Existing data is kept. Changes apply only on this open page.');
    }
  }

  function save() {
    if (!canSave) return;
    try {
      localStorage.setItem(storageKey, JSON.stringify({ identity, overrides: canonicalOverrides() }));
    } catch {
      reportStorage('Browser storage could not save your Focus. Changes apply only on this open page.');
    }
  }

  restore();
  for (const [key, { select }] of controls) {
    const recommendation = select.dataset.recommendation;
    select.value = overrides.get(key) ?? recommendation;
    select.addEventListener('change', () => {
      if (select.value && select.value !== recommendation) overrides.set(key, select.value);
      else overrides.delete(key);
      save();
    });
  }

  const form = document.getElementById('review-submission');
  if (form) {
    const submitButton = document.getElementById('submit-review');
    const feedback = document.getElementById('review-submission-status');
    const overall = document.getElementById('overall-feedback');
    const annotations = designReviewAnnotations(feedback);
    const reason = document.getElementById('review-reason');
    function currentDecision() {
      return new FormData(form).get('decision');
    }

    form.addEventListener('input', () => {
      feedback.textContent = '';
      const decision = currentDecision();
      for (const [field, active] of [[overall, decision === 'feedback'], [reason, decision === 'reject']]) {
        field.closest('.review-decision-text').hidden = !active;
        field.disabled = !active;
        field.required = active && field === reason;
        field.setCustomValidity('');
      }
    });
    for (const { select } of controls.values()) {
      select.addEventListener('change', () => { feedback.textContent = ''; });
    }

    form.addEventListener('submit', async event => {
      event.preventDefault();
      if (submitButton.disabled) return;
      feedback.textContent = '';
      const decision = currentDecision();
      if (!decision) return;
      const { design, policy_sha256, basis_sha256 } = JSON.parse(identity);
      const payload = { schema_version: 1, design, decision };
      const entries = annotations.entries();
      if (annotations.dirty()) {
        feedback.textContent = 'Save or close the open annotation before submitting the review.';
        return;
      }
      if (decision === 'approve') {
        if (entries.length) {
          feedback.textContent = 'Submit feedback or explicitly discard the draft annotations before approving.';
          document.getElementById('discard-annotations').focus({ preventScroll: true });
          return;
        }
        Object.assign(payload, { policy_sha256, basis_sha256, overrides: canonicalOverrides() });
      } else if (decision === 'feedback') {
        const value = overall.value.trim();
        if (!entries.length && !value) {
          feedback.textContent = 'Enter an annotation or overall feedback.';
          overall.focus();
          return;
        }
        if (value) payload.overall_feedback = value;
        payload.annotations = entries;
      } else {
        const value = reason.value.trim();
        if (!value) {
          reason.setCustomValidity('Enter a reason for rejecting the design.');
          reason.reportValidity();
          return;
        }
        payload.reason = value;
        payload.annotations = entries;
      }
      const fieldset = form.querySelector('fieldset');
      submitButton.disabled = true;
      fieldset.disabled = true;
      annotations.lock(true);
      for (const { select } of controls.values()) select.disabled = true;
      let committed = false;
      try {
        const response = await fetch(location.pathname, {
          method: 'POST',
          mode: 'same-origin',
          redirect: 'error',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload)
        });
        const result = await response.json();
        feedback.textContent = result.message;
        committed = response.ok;
        if (committed) annotations.finish();
      } catch {
        feedback.textContent = 'The review server did not confirm the submission. Retry if the session is still open.';
      } finally {
        submitButton.disabled = committed;
        fieldset.disabled = committed;
        if (!committed) {
          annotations.lock(false);
          for (const { select } of controls.values()) select.disabled = false;
          submitButton.focus({ preventScroll: true });
        }
      }
    });
  }

  const panel = document.getElementById('focus-evidence');
  const title = document.getElementById('focus-evidence-title');
  const body = document.getElementById('focus-evidence-content');
  const closeButton = document.getElementById('close-focus-evidence');
  let active;

  function close() {
    if (!active) return;
    const trigger = active;
    active = undefined;
    trigger.setAttribute('aria-expanded', 'false');
    panel.hidden = true;
    trigger.focus({ preventScroll: true });
  }

  for (const trigger of document.querySelectorAll('[data-evidence-for]')) {
    trigger.addEventListener('click', event => {
      if (active === trigger) {
        close();
        return;
      }
      if (active) active.setAttribute('aria-expanded', 'false');
      active = trigger;
      const template = document.getElementById('evidence-' + trigger.dataset.evidenceFor);
      title.textContent = template.dataset.title;
      body.replaceChildren(template.content.cloneNode(true));
      trigger.setAttribute('aria-expanded', 'true');
      panel.hidden = false;
      panel.scrollTop = 0;
      if (event.detail === 0) closeButton.focus({ preventScroll: true });
    });
  }
  closeButton.addEventListener('click', close);
  document.addEventListener('keydown', event => {
    if (event.key === 'Escape' && active) close();
  });
  if (innerWidth <= 650) document.getElementById('review-outline').open = false;
})();
