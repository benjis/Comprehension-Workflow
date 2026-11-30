(() => {
  const form = document.getElementById('comprehension-review');
  const reply = document.getElementById('feedback');
  const section = document.getElementById('feedback-text');
  const status = document.getElementById('feedback-status');
  const fieldset = form.querySelector('fieldset');
  const button = form.querySelector('button');
  const choice = () => new FormData(form).get('response');

  form.addEventListener('input', () => {
    const required = Boolean(choice() && choice() !== 'understood');
    section.hidden = !required;
    reply.required = required;
    reply.disabled = !required;
    reply.setCustomValidity('');
    status.textContent = '';
  });

  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const response = choice();
    if (!response || button.disabled) return;
    const payload = { schema_version: 1, review: JSON.parse(form.dataset.identity), response };
    if (response !== 'understood') {
      if (!reply.value.trim()) {
        reply.setCustomValidity('Enter your question or concern.');
        reply.reportValidity();
        return;
      }
      payload.text = reply.value.trim();
    }
    fieldset.disabled = button.disabled = true;
    let committed = false;
    try {
      const result = await fetch(location.pathname, {
        method: 'POST', mode: 'same-origin', redirect: 'error',
        headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload)
      });
      status.textContent = (await result.json()).message;
      committed = result.ok;
    } catch {
      status.textContent = 'The review server did not confirm this submission. Retry if the session is still open.';
    } finally {
      fieldset.disabled = button.disabled = committed;
    }
  });
})();
