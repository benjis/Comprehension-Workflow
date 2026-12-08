(() => {
  'use strict';

  const form = document.getElementById('review-submission');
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
  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (submitButton.disabled) return;
    feedback.textContent = '';
    const decision = currentDecision();
    if (!decision) return;
    const design = JSON.parse(document.body.dataset.design);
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
        submitButton.focus({ preventScroll: true });
      }
    }
  });
  if (innerWidth <= 650) document.getElementById('review-outline').open = false;
})();
