(() => {
  'use strict';

  const api = '/__review/api/notes';
  const article = document.querySelector('.md-content__inner, article, main') || document.body;
  const launcher = document.createElement('button');
  launcher.type = 'button';
  launcher.className = 'doc-review-launcher';
  launcher.textContent = 'Review notes';
  launcher.setAttribute('aria-haspopup', 'dialog');

  const dialog = document.createElement('dialog');
  dialog.className = 'doc-review-dialog';
  dialog.setAttribute('aria-labelledby', 'doc-review-title');
  // This markup is constant; all content from the page and server is inserted as text.
  dialog.innerHTML = `
    <div class="doc-review-header">
      <h2 id="doc-review-title">Review notes</h2>
      <button type="button" class="doc-review-close" aria-label="Close review notes">×</button>
    </div>
    <div class="doc-review-body">
      <form class="doc-review-form">
        <h3>New note</h3>
        <p class="doc-review-hint">Select text in the page before opening review notes, or leave the selection empty for a general page comment.</p>
        <div class="doc-review-context">
          <p><strong>Page:</strong> <span class="doc-review-page"></span></p>
          <p><strong>Section:</strong> <span class="doc-review-section"></span></p>
          <p><strong>Selected text:</strong> <span class="doc-review-quote"></span></p>
          <button type="button" class="doc-review-clear">Clear selection</button>
        </div>
        <label for="doc-review-comment">Comment</label>
        <textarea id="doc-review-comment" name="comment" rows="4" required></textarea>
        <div class="doc-review-actions"><button type="submit">Save note</button></div>
      </form>
      <section class="doc-review-saved" aria-labelledby="doc-review-saved-title">
        <h3 id="doc-review-saved-title">All saved notes</h3>
        <p class="doc-review-status" role="status" aria-live="polite"></p>
        <ul class="doc-review-list"></ul>
      </section>
    </div>`;
  document.body.append(launcher, dialog);

  const form = dialog.querySelector('form');
  const comment = form.elements.comment;
  const pageLabel = dialog.querySelector('.doc-review-page');
  const sectionLabel = dialog.querySelector('.doc-review-section');
  const quoteLabel = dialog.querySelector('.doc-review-quote');
  const clearButton = dialog.querySelector('.doc-review-clear');
  const saveButton = form.querySelector('[type="submit"]');
  const list = dialog.querySelector('.doc-review-list');
  const status = dialog.querySelector('.doc-review-status');
  const closeButton = dialog.querySelector('.doc-review-close');
  let cachedSelection = null;
  let context = { quote: '', section: '' };
  let notes = [];
  const drafts = new Map();
  const pendingDeletes = new Set();
  let reviewRange = null;
  let notesVersion = 0;
  let latestLoad = 0;

  const notice = document.createElement('div');
  notice.className = 'doc-review-notice';
  notice.hidden = true;
  const noticeText = document.createElement('span');
  noticeText.setAttribute('role', 'status');
  noticeText.setAttribute('aria-live', 'polite');
  const dismissNotice = document.createElement('button');
  dismissNotice.type = 'button';
  dismissNotice.textContent = 'Dismiss';
  dismissNotice.addEventListener('click', () => { notice.hidden = true; });
  notice.append(noticeText, dismissNotice);
  document.body.append(notice);

  function textIndex() {
    const walker = document.createTreeWalker(article, NodeFilter.SHOW_TEXT, {
      acceptNode(node) {
        return node.parentElement.closest('script, style, noscript, [hidden], [aria-hidden="true"], .doc-review-launcher, .doc-review-dialog, .doc-review-notice')
          ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT;
      }
    });
    const nodes = [];
    const parts = [];
    let length = 0;
    while (walker.nextNode()) {
      const node = walker.currentNode;
      if (!node.data.length) continue;
      nodes.push({ node, start: length });
      parts.push(node.data);
      length += node.data.length;
    }
    return { nodes, text: parts.join('') };
  }

  function textOffset(index, container, offset) {
    const point = document.createRange();
    point.setStart(container, offset);
    point.collapse(true);
    for (const entry of index.nodes) {
      if (entry.node === container) return entry.start + offset;
      if (point.comparePoint(entry.node, entry.node.length) <= 0) continue;
      if (point.comparePoint(entry.node, 0) >= 0) return entry.start;
    }
    return index.text.length;
  }

  function rangeForOffsets(index, start, end) {
    let first = null;
    let last = null;
    for (const entry of index.nodes) {
      const limit = entry.start + entry.node.length;
      if (!first && start < limit) first = entry;
      if (end <= limit) {
        last = entry;
        break;
      }
    }
    if (!first || !last) return null;
    const range = document.createRange();
    range.setStart(first.node, start - first.start);
    range.setEnd(last.node, end - last.start);
    return range;
  }

  function selectedContext() {
    const selection = window.getSelection();
    if (!selection || selection.isCollapsed || !selection.rangeCount) return null;
    const range = selection.getRangeAt(0);
    if (!article.contains(range.commonAncestorContainer)) return null;
    const startElement = range.startContainer.nodeType === Node.ELEMENT_NODE ? range.startContainer : range.startContainer.parentElement;
    const endElement = range.endContainer.nodeType === Node.ELEMENT_NODE ? range.endContainer : range.endContainer.parentElement;
    if (!startElement || !endElement || startElement.closest('.doc-review-dialog, .doc-review-launcher, .doc-review-notice') ||
        endElement.closest('.doc-review-dialog, .doc-review-launcher, .doc-review-notice')) return null;
    const quote = selection.toString().trim();
    if (!quote) return null;
    const result = { quote, section: sectionFor(range.startContainer) };
    const index = textIndex();
    const start = textOffset(index, range.startContainer, range.startOffset);
    const end = textOffset(index, range.endContainer, range.endOffset);
    const selected = index.text.slice(start, end);
    if (selected.trim() === quote) {
      const quoteStart = start + selected.length - selected.trimStart().length;
      const quoteEnd = quoteStart + quote.length;
      const prefix = index.text.slice(Math.max(0, quoteStart - 64), quoteStart).replace(/^[\uDC00-\uDFFF]/, '');
      const suffix = index.text.slice(quoteEnd, quoteEnd + 64).replace(/[\uD800-\uDBFF]$/, '');
      result.anchor = { prefix, suffix };
    }
    return result;
  }
  document.addEventListener('selectionchange', () => {
    if (reviewRange) {
      const selection = window.getSelection();
      if (selection && selection.rangeCount &&
          selection.getRangeAt(0).startContainer === reviewRange.startContainer &&
          selection.getRangeAt(0).startOffset === reviewRange.startOffset &&
          selection.getRangeAt(0).endContainer === reviewRange.endContainer &&
          selection.getRangeAt(0).endOffset === reviewRange.endOffset) return;
      reviewRange = null;
      if (window.CSS && CSS.highlights) CSS.highlights.delete('doc-review-match');
    }
    const selection = selectedContext();
    if (selection) cachedSelection = selection;
    else if (!dialog.open && document.activeElement !== launcher && article.contains(document.activeElement)) cachedSelection = null;
  });

  function showNotice(message) {
    noticeText.textContent = message;
    notice.hidden = false;
  }

  function navigateToNote(note) {
    if (dialog.open) dialog.close();
    cachedSelection = null;
    reviewRange = null;
    if (window.CSS && CSS.highlights) CSS.highlights.delete('doc-review-match');

    const selection = window.getSelection();
    if (selection) selection.removeAllRanges();

    const quote = typeof note.quote === 'string' ? note.quote : '';
    if (quote) {
      const index = textIndex();
      const anchor = note.anchor;
      const hasAnchor = anchor && typeof anchor.prefix === 'string' && typeof anchor.suffix === 'string';
      const matches = [];
      for (let start = index.text.indexOf(quote); start !== -1; start = index.text.indexOf(quote, start + 1)) {
        const end = start + quote.length;
        if ((anchor === undefined || hasAnchor) && (!hasAnchor || (index.text.slice(0, start).endsWith(anchor.prefix) && index.text.slice(end).startsWith(anchor.suffix)))) {
          matches.push({ start, end });
        }
      }
      if (matches.length === 1) {
        const range = rangeForOffsets(index, matches[0].start, matches[0].end);
        if (range && range.toString() === quote && selection && range.getClientRects().length &&
            getComputedStyle(range.startContainer.parentElement).visibility === 'visible' &&
            getComputedStyle(range.endContainer.parentElement).visibility === 'visible') {
          reviewRange = range.cloneRange();
          selection.addRange(range);
          if (window.CSS && CSS.highlights && window.Highlight) {
            CSS.highlights.set('doc-review-match', new Highlight(range));
          }
          const rect = range.getBoundingClientRect();
          window.scrollBy({ top: rect.top - window.innerHeight / 2 + rect.height / 2, behavior: 'auto' });
          showNotice('Selected text for this review note is highlighted.');
          return;
        }
      }
    }

    const section = typeof note.section === 'string' ? note.section : '';
    const headings = section ? Array.from(article.querySelectorAll('h1, h2, h3, h4, h5, h6'))
      .filter((heading) => heading.textContent.trim().replace(/\s+/g, ' ') === section) : [];
    const fallback = headings.length === 1 && headings[0].getClientRects().length;
    if (fallback) headings[0].scrollIntoView({ block: 'center' });
    showNotice(quote
      ? `Could not locate the selected text unambiguously.${fallback ? ' Showing the saved section instead.' : ''}`
      : `This is a general page note with no selected text.${fallback ? ' Showing the saved section.' : ''}`);
  }

  function noteUrl(note) {
    const path = typeof note.page === 'string' ? note.page : '';
    try {
      const url = new URL(path, location.origin);
      if (!path.startsWith('/') || path.startsWith('//') || url.origin !== location.origin) return null;
      url.searchParams.set('__doc_review_note', String(note.id));
      return url;
    } catch (_) {
      return null;
    }
  }

  window.addEventListener('beforeunload', (event) => {
    if (!comment.value && !Array.from(drafts.values()).some((draft) => draft.text !== draft.original)) return;
    event.preventDefault();
    event.returnValue = '';
  });

  const requestedNote = new URL(location.href).searchParams.get('__doc_review_note');
  if (requestedNote !== null) {
    const cleanUrl = new URL(location.href);
    cleanUrl.searchParams.delete('__doc_review_note');
    history.replaceState(history.state, '', cleanUrl.href);
    request(api).then((result) => {
      if (!Array.isArray(result)) throw new Error('Unexpected response from server');
      const note = result.find((entry) => String(entry.id) === requestedNote);
      const url = note && noteUrl(note);
      if (!url || url.pathname !== location.pathname) {
        showNotice('Could not find this review note on the current page.');
        return;
      }
      navigateToNote(note);
    }).catch((error) => {
      showNotice(`Could not load the review note: ${error.message || String(error)}`);
    });
  }
  function renderNotes() {
    list.replaceChildren();
    if (!notes.length) {
      setStatus('No saved notes yet.');
      return;
    }
    setStatus(`${notes.length} saved ${notes.length === 1 ? 'note' : 'notes'}.`);
    for (const [index, note] of notes.entries()) {
      const item = document.createElement('li');
      const page = document.createElement('p');
      const link = document.createElement('a');
      const path = typeof note.page === 'string' ? note.page : '';
      const url = noteUrl(note);
      if (url) {
        link.href = url.href;
        link.addEventListener('click', (event) => {
          if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || url.pathname !== location.pathname) return;
          event.preventDefault();
          navigateToNote(note);
        });
      }
      link.textContent = path || 'Unknown page';
      page.append(link);
      item.append(page);
      detail(item, 'Source', note.source);
      detail(item, 'Section', note.section);
      if (note.quote) detail(item, 'Selected text', note.quote);
      detail(item, 'Comment', note.comment);
      if (note.created) detail(item, 'Created', note.created);

      const draft = drafts.get(note.id);
      if (draft) {
        const editor = document.createElement('form');
        const label = document.createElement('label');
        const input = document.createElement('textarea');
        const actions = document.createElement('div');
        const save = document.createElement('button');
        const cancel = document.createElement('button');
        const error = document.createElement('p');
        label.textContent = 'Edit comment';
        label.htmlFor = `doc-review-edit-${index}`;
        input.id = label.htmlFor;
        input.setAttribute('aria-describedby', `doc-review-edit-error-${index}`);
        input.rows = 4;
        input.required = true;
        input.value = draft.text;
        input.disabled = draft.pending;
        input.addEventListener('input', () => { draft.text = input.value; });
        actions.className = 'doc-review-edit-actions';
        save.type = 'submit';
        save.textContent = 'Save changes';
        save.disabled = draft.pending;
        cancel.type = 'button';
        cancel.textContent = 'Cancel';
        cancel.disabled = draft.pending;
        cancel.addEventListener('click', () => {
          if (draft.text !== draft.original && !window.confirm('Discard your unsaved changes to this comment?')) return;
          drafts.delete(note.id);
          renderNotes();
          if (dialog.open) list.children[index]?.querySelector('button')?.focus();
        });
        error.className = 'doc-review-error';
        error.id = `doc-review-edit-error-${index}`;
        error.setAttribute('role', 'status');
        error.textContent = draft.error || '';
        editor.addEventListener('submit', async (event) => {
          event.preventDefault();
          const value = draft.text.trim();
          if (!value) {
            input.focus();
            return;
          }
          draft.pending = true;
          draft.error = '';
          input.disabled = save.disabled = cancel.disabled = remove.disabled = true;
          error.textContent = '';
          try {
            const updated = await request(`${api}/${encodeURIComponent(note.id)}`, {
              method: 'PATCH',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ comment: value })
            });
            if (!updated || typeof updated !== 'object' || updated.id !== note.id || typeof updated.comment !== 'string') {
              throw new Error('Unexpected response from server');
            }
            notesVersion += 1;
            notes = notes.map((entry) => entry.id === note.id ? updated : entry);
            drafts.delete(note.id);
            renderNotes();
            const currentIndex = notes.findIndex((entry) => entry.id === note.id);
            if (dialog.open && currentIndex !== -1) list.children[currentIndex]?.querySelector('button')?.focus();
            setStatus('Comment updated.');
          } catch (failure) {
            draft.pending = false;
            draft.error = `Could not update comment: ${failure.message || String(failure)}`;
            renderNotes();
            const currentIndex = notes.findIndex((entry) => entry.id === note.id);
            if (dialog.open && currentIndex !== -1) list.children[currentIndex]?.querySelector('textarea')?.focus();
          }
        });
        actions.append(save, cancel);
        editor.append(label, input, actions, error);
        item.append(editor);
      } else {
        const edit = document.createElement('button');
        edit.type = 'button';
        edit.textContent = 'Edit comment';
        edit.setAttribute('aria-label', `Edit comment on ${path || 'unknown page'}`);
        edit.addEventListener('click', () => {
          const original = typeof note.comment === 'string' ? note.comment : '';
          drafts.set(note.id, { original, text: original, pending: false, error: '' });
          renderNotes();
          document.getElementById(`doc-review-edit-${index}`).focus();
        });
        item.append(edit);
      }

      const remove = document.createElement('button');
      remove.type = 'button';
      remove.textContent = 'Delete note';
      remove.setAttribute('aria-label', `Delete note on ${path || 'unknown page'}`);
      remove.disabled = Boolean(draft && draft.pending);
      remove.addEventListener('click', async () => {
        const message = draft && draft.text !== draft.original
          ? 'Delete this note and discard your unsaved changes? This cannot be undone.'
          : 'Delete this note? This cannot be undone.';
        if (!window.confirm(message)) return;
        pendingDeletes.add(note.id);
        item.querySelectorAll('button, textarea').forEach((control) => { control.disabled = true; });
        try {
          await request(`${api}/${encodeURIComponent(note.id)}`, { method: 'DELETE' });
          pendingDeletes.delete(note.id);
          notesVersion += 1;
          notes = notes.filter((entry) => entry.id !== note.id);
          drafts.delete(note.id);
          renderNotes();
        } catch (error) {
          pendingDeletes.delete(note.id);
          renderNotes();
          showError('Could not delete note', error);
        }
      });
      item.append(remove);
      if (pendingDeletes.has(note.id)) {
        item.querySelectorAll('button, textarea').forEach((control) => { control.disabled = true; });
      }
      list.append(item);
    }
  }

  function sectionFor(node) {
    const headings = article.querySelectorAll('h1, h2, h3, h4, h5, h6');
    let section = '';
    for (const heading of headings) {
      if (node && heading !== node && !(heading.compareDocumentPosition(node) & Node.DOCUMENT_POSITION_FOLLOWING) && !heading.contains(node)) break;
      section = heading.textContent.trim().replace(/\s+/g, ' ');
      if (!node) break;
    }
    return section;
  }


  launcher.addEventListener('pointerdown', () => {
    cachedSelection = selectedContext() || cachedSelection;
  });

  function showContext() {
    pageLabel.textContent = location.pathname;
    sectionLabel.textContent = context.section || 'Not identified';
    quoteLabel.textContent = context.quote || 'None (general page comment)';
    clearButton.hidden = !context.quote;
  }

  async function request(url, options) {
    const response = await fetch(url, options);
    if (!response.ok) {
      let message = `${response.status} ${response.statusText}`;
      try {
        const body = await response.json();
        if (body.error) message = typeof body.error === 'string' ? body.error : JSON.stringify(body.error);
      } catch (_) { /* Keep the HTTP status when the response is not JSON. */ }
      throw new Error(message);
    }
    if (response.status === 204) return null;
    const text = await response.text();
    return text ? JSON.parse(text) : null;
  }

  function showError(action, error) {
    status.textContent = `${action}: ${error.message || String(error)}`;
    status.classList.add('doc-review-error');
  }

  function setStatus(message) {
    status.textContent = message;
    status.classList.remove('doc-review-error');
  }

  function detail(parent, label, value) {
    const p = document.createElement('p');
    const strong = document.createElement('strong');
    strong.textContent = `${label}: `;
    p.append(strong, document.createTextNode(value || 'Not identified'));
    parent.append(p);
  }


  async function loadNotes() {
    const version = notesVersion;
    const load = ++latestLoad;
    saveButton.disabled = true;
    setStatus('Loading notes…');
    try {
      const result = await request(api);
      if (!Array.isArray(result)) throw new Error('Unexpected response from server');
      if (version !== notesVersion || load !== latestLoad) return;
      notes = result.concat(notes.filter((note) => drafts.has(note.id) && !result.some((entry) => entry.id === note.id)));
      renderNotes();
    } catch (error) {
      showError('Could not load notes', error);
    } finally {
      if (load === latestLoad) saveButton.disabled = comment.disabled;
    }
  }

  launcher.addEventListener('click', () => {
    if (!comment.value.trim()) {
      context = selectedContext() || cachedSelection || { quote: '', section: sectionFor(null) };
    }
    showContext();
    dialog.showModal();
    comment.focus();
    loadNotes();
  });
  closeButton.addEventListener('click', () => dialog.close());
  clearButton.addEventListener('click', () => {
    cachedSelection = null;
    context = { quote: '', section: sectionFor(null) };
    showContext();
  });
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const value = comment.value.trim();
    if (!value) {
      comment.focus();
      return;
    }
    saveButton.disabled = true;
    comment.disabled = true;
    try {
      await request(api, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ page: location.pathname, quote: context.quote, section: context.section, comment: value, ...(context.anchor ? { anchor: context.anchor } : {}) })
      });
      notesVersion += 1;
      comment.value = '';
      cachedSelection = null;
      context = { quote: '', section: sectionFor(null) };
      showContext();
      await loadNotes();
    } catch (error) {
      showError('Could not save note', error);
    } finally {
      saveButton.disabled = false;
      comment.disabled = false;
    }
  });
})();
