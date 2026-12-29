// Building blocks for the views. Elements are created with `h`, which only ever
// adds text nodes, so nothing from the server can become markup.

import { ApiError } from './api.js';
import { exactTime, number, relativeTime } from './format.js';

const SVG = 'http://www.w3.org/2000/svg';

function append(node, children) {
  for (const child of children.flat(Infinity)) {
    if (child === null || child === undefined || child === false) continue;
    node.append(child instanceof Node ? child : String(child));
  }
  return node;
}

/** h('p', { class: 'muted', onclick }, 'text', child) */
export function h(tag, props, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props ?? {})) {
    if (value === null || value === undefined || value === false) continue;
    if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
    else if (key === 'value') node.value = value;
    else node.setAttribute(key, value === true ? '' : value);
  }
  return append(node, children);
}

export function svg(tag, attributes, ...children) {
  const node = document.createElementNS(SVG, tag);
  for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
  return append(node, children);
}

const ICONS = {
  overview: 'M4 13h6V4H4zM14 20h6v-9h-6zM4 20h6v-3H4zM14 7h6V4h-6z',
  users: 'M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM2 21c0-4 3-6 7-6s7 2 7 6M16 3.5a4 4 0 0 1 0 7M18 15.5c2.5.8 4 2.6 4 5.5',
  mail: 'M3 5h18v14H3zM3 7l9 6 9-6',
  log: 'M6 3h9l4 4v14H6zM9 9h6M9 13h7M9 17h7',
  admins: 'M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6zM9 12l2 2 4-4',
  key: 'M15 9a5 5 0 1 0-4.6 5L12 15.500h2v2h2v2h4v-3.500l-5.200-5.200A5 5 0 0 0 15 9zM8.500 8.500h.01',
  lock: 'M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4',
  user: 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4 21c0-4 3.500-6 8-6s8 2 8 6',
  eye: 'M2 12s3.500-7 10-7 10 7 10 7-3.500 7-10 7S2 12 2 12zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z',
  eyeOff: 'M4 4l16 16M9.500 5.300A10 10 0 0 1 12 5c6.500 0 10 7 10 7a17 17 0 0 1-3 3.700M6.500 6.700A16 16 0 0 0 2 12s3.500 7 10 7a10 10 0 0 0 4.500-1',
  check: 'M5 12.500l4.500 4.500L19 7',
  alert: 'M12 4l9 16H3zM12 10v4M12 17h.01',
  info: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 11v5M12 8h.01',
  cross: 'M6 6l12 12M18 6L6 18',
  menu: 'M4 7h16M4 12h16M4 17h16',
  search: 'M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM16 16l5 5',
  out: 'M14 4h5v16h-5M4 12h10M10 8l4 4-4 4',
  refresh: 'M20 11a8 8 0 0 0-14-4L4 9M4 4v5h5M4 13a8 8 0 0 0 14 4l2-2M20 20v-5h-5',
  back: 'M15 5l-7 7 7 7',
  next: 'M9 5l7 7-7 7',
  copy: 'M9 9h11v11H9zM5 15H4V4h11v1',
  clock: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 7v5l3 2',
  plus: 'M12 5v14M5 12h14',
};

export function icon(name) {
  return svg('svg', {
    viewBox: '0 0 24 24', class: 'icon', 'aria-hidden': 'true', focusable: 'false',
  }, svg('path', { d: ICONS[name] }));
}

export function button(label, { kind = '', iconName, type = 'button', ...props } = {}) {
  return h('button', { type, class: `btn ${kind}`.trim(), ...props }, iconName && icon(iconName), h('span', null, label));
}

export function linkButton(label, href, { kind = '', iconName } = {}) {
  return h('a', { href, class: `btn ${kind}`.trim() }, iconName && icon(iconName), h('span', null, label));
}

/** Runs `task` with the button disabled, so it cannot be sent twice. */
export async function busy(node, label, task) {
  const text = node.querySelector('span');
  const before = text.textContent;
  node.disabled = true;
  node.setAttribute('aria-busy', 'true');
  text.textContent = label;
  try {
    return await task();
  } finally {
    node.disabled = false;
    node.removeAttribute('aria-busy');
    text.textContent = before;
  }
}

// ---- Text pieces -----------------------------------------------------------

/** Relative time; the exact time is in the tooltip, or beside it with `both`. */
export function time(value, { both = false, empty = 'Never' } = {}) {
  const exact = exactTime(value);
  if (!exact) return h('span', { class: 'muted' }, empty);
  const node = h('time', { datetime: value, title: exact }, relativeTime(value));
  return both ? h('span', { class: 'time' }, node, h('span', { class: 'muted small' }, exact)) : node;
}

const TONE_ICONS = { good: 'check', bad: 'cross', warn: 'alert', info: 'info', wait: 'clock' };

/** A status: always a word with an icon, the colour only supports it. */
export function badge(label, tone = 'info') {
  return h('span', { class: `badge ${tone}` }, icon(TONE_ICONS[tone]), label);
}

export function notice(tone, title, ...body) {
  return h('div', { class: `notice ${tone}`, role: tone === 'bad' ? 'alert' : null },
    icon(TONE_ICONS[tone]),
    h('div', null, title && h('strong', null, title), body.length > 0 && h('div', null, ...body)));
}

export function facts(rows) {
  return h('dl', { class: 'facts' }, rows.filter(Boolean).map(([term, value, help]) => h('div', null,
    h('dt', null, term),
    h('dd', null, value, help && h('div', { class: 'muted small' }, help)))));
}

export function card(title, { actions, intro, id } = {}, ...children) {
  const headingId = id ?? `h-${title.toLowerCase().replace(/[^a-z0-9]+/g, '-')}`;
  return h('section', { class: 'card', 'aria-labelledby': headingId },
    h('div', { class: 'card-head' }, h('h2', { id: headingId }, title), actions),
    intro && h('p', { class: 'muted intro' }, intro),
    ...children);
}

export function pageHead(title, intro, ...actions) {
  return h('header', { class: 'page-head' },
    h('div', null, h('h1', { tabindex: '-1' }, title), intro && h('p', { class: 'muted' }, intro)),
    actions.length > 0 && h('div', { class: 'actions' }, ...actions));
}

export function backLink(label, href) {
  return h('a', { class: 'back', href }, icon('back'), label);
}

// ---- Announcements ---------------------------------------------------------

export function announce(message) {
  const region = document.getElementById('live');
  region.textContent = '';
  // A change in the same task may not be read out.
  setTimeout(() => { region.textContent = message; }, 50);
}

let toastTimer;
export function toast(message, tone = 'good') {
  const region = document.getElementById('toast');
  region.replaceChildren(h('div', { class: `toast ${tone}` }, icon(TONE_ICONS[tone]), h('span', null, message),
    h('button', { type: 'button', class: 'icon-btn', 'aria-label': 'Dismiss', onclick: () => region.replaceChildren() }, icon('cross'))));
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => region.replaceChildren(), 8000);
}

export function errorText(error) {
  if (error instanceof ApiError) return error.message;
  return 'Something went wrong in this page. Reload it and try again.';
}

// ---- States ----------------------------------------------------------------

export function skeleton(rows = 4) {
  return h('div', { class: 'skeleton', 'aria-hidden': 'true' },
    Array.from({ length: rows }, () => h('div')));
}

export function emptyState(title, text, action) {
  return h('div', { class: 'state' }, h('p', { class: 'state-title' }, title), h('p', { class: 'muted' }, text), action);
}

export function noAccess(what) {
  return h('div', { class: 'state' }, icon('lock'),
    h('p', { class: 'state-title' }, `You do not have access to ${what}`),
    h('p', { class: 'muted' }, 'Your role does not include it. An owner can change your role under Admins.'));
}

const nameOfControl = (node) => (node.getAttribute('aria-label') ?? node.textContent).trim();

/**
 * Runs `change`, which replaces the content of `box`. If that removes the
 * focused control, the focus goes to the one with the same name, or else to the
 * title of the page, so the keyboard does not start over at the top.
 */
function keepFocus(box, change) {
  const held = document.activeElement;
  const inside = held !== box && box.contains(held);
  change();
  if (!inside || held.isConnected) return;
  const name = nameOfControl(held);
  const same = name && [...box.querySelectorAll('a, button, summary')].find((node) => !node.disabled && nameOfControl(node) === name);
  (same || document.querySelector('main h1'))?.focus({ preventScroll: true });
}

const newest = new WeakMap(); // The latest `fill` of each box.

/**
 * Fills `box` with the result of `load`. Shows a placeholder first, then the
 * content, or what went wrong with a way to try again.
 */
export async function fill(box, { load, render, what, signal, rows }) {
  const run = {};
  newest.set(box, run);
  // A slow answer must not replace the one to a later question.
  const outdated = () => signal?.aborted || newest.get(box) !== run;
  // On a refresh the old content stays, dimmed, so the page does not jump.
  if (box.childElementCount && !box.querySelector('.skeleton, .state')) box.setAttribute('aria-busy', 'true');
  else keepFocus(box, () => box.replaceChildren(h('p', { class: 'sr-only' }, `Loading ${what}`), skeleton(rows)));
  try {
    const data = await load();
    if (outdated()) return;
    const content = render(data);
    keepFocus(box, () => {
      box.replaceChildren();
      append(box, [content]);
    });
  } catch (error) {
    if (outdated() || error.name === 'AbortError') return;
    if (!(error instanceof ApiError)) console.error(error);
    keepFocus(box, () => box.replaceChildren(error.status === 403 ? noAccess(what)
      : h('div', { class: 'state', role: 'alert' }, icon('alert'),
        h('p', { class: 'state-title' }, `Could not load ${what}`),
        h('p', { class: 'muted' }, errorText(error)),
        button('Try again', { onclick: () => fill(box, { load, render, what, signal, rows }) }))));
  } finally {
    if (newest.get(box) === run) box.removeAttribute('aria-busy');
  }
}

// ---- Tables and paging -----------------------------------------------------

/**
 * A table that turns into cards on a phone. `columns` are labels, `rows` are
 * `{ cells, href }`; the first cell names the row. The roles keep it a table for
 * screen readers when CSS changes `display`.
 */
export function table(caption, columns, rows) {
  return h('table', { role: 'table' },
    h('caption', { class: 'sr-only' }, caption),
    h('thead', { role: 'rowgroup' }, h('tr', { role: 'row' },
      columns.map((label) => h('th', { role: 'columnheader', scope: 'col' }, label || h('span', { class: 'sr-only' }, 'Actions'))))),
    h('tbody', { role: 'rowgroup' }, rows.map(({ cells, href }) => h('tr', {
      role: 'row',
      class: href ? 'link-row' : null,
      onclick: href ? (event) => {
        // The name is the real link; this only makes the target bigger.
        if (!event.target.closest('a, button') && !String(window.getSelection())) window.location.hash = href;
      } : null,
    }, cells.map((cell, i) => h(i ? 'td' : 'th', {
      role: i ? 'cell' : 'rowheader', scope: i ? null : 'row', 'data-label': columns[i] || null,
    }, h('div', null, cell)))))));
}

/** The last page that exists when `offset` is past the end, otherwise null. */
export function lastPage({ total, limit, offset, count }) {
  return !count && offset > 0 && total > 0 ? Math.ceil(total / limit) : null;
}

export function pager({ total, limit, offset, count, onpage, noun }) {
  const known = Number.isFinite(total);
  const last = known ? offset + limit >= total : count < limit;
  const from = count ? offset + 1 : 0;
  const open = (next) => {
    window.scrollTo(0, 0);
    onpage(next);
  };
  const label = known
    ? `${number(from)}–${number(offset + count)} of ${number(total)} ${noun}`
    : `${number(from)}–${number(offset + count)}`;
  return h('nav', { class: 'pager', 'aria-label': `Pages of ${noun}` },
    h('p', { class: 'muted small' }, label),
    (offset > 0 || !last) && h('div', { class: 'actions' },
      button('Previous', { iconName: 'back', disabled: offset <= 0, onclick: () => open(Math.max(0, offset - limit)) }),
      button('Next', { iconName: 'next', disabled: last, onclick: () => open(offset + limit) })));
}

// ---- Fields ----------------------------------------------------------------

let fieldCount = 0;

/**
 * A labelled field. Returns the wrapper with `input` and `fail(message)` on it.
 * Props other than the named ones go to the input.
 */
export function field(label, { help, iconName, options, multiline, type = 'text', ...props } = {}) {
  fieldCount += 1;
  const id = `field-${fieldCount}`;
  const helpId = help ? `${id}-help` : null;
  const errorId = `${id}-error`;
  const describe = (failed) => [failed && errorId, helpId].filter(Boolean).join(' ') || null;
  const attributes = { id, 'aria-describedby': describe(false), ...props };
  let input;
  if (options) {
    input = h('select', attributes, options.map(([value, text]) => h('option', { value }, text)));
    if (props.value !== undefined) input.value = props.value;
  } else if (multiline) {
    input = h('textarea', { rows: '2', ...attributes });
  } else {
    input = h('input', { type, ...attributes });
  }
  const error = h('p', { id: errorId, class: 'field-error', hidden: true });
  const control = h('div', { class: `control${iconName ? ' has-icon' : ''}` }, iconName && icon(iconName), input);

  if (type === 'password') {
    const toggle = h('button', { type: 'button', class: 'icon-btn', 'aria-label': 'Show password', 'aria-pressed': 'false' }, icon('eye'));
    toggle.addEventListener('click', () => {
      const show = input.type === 'password';
      input.type = show ? 'text' : 'password';
      toggle.setAttribute('aria-pressed', String(show));
      toggle.replaceChildren(icon(show ? 'eyeOff' : 'eye'));
    });
    control.append(toggle);
  }

  const wrapper = h('div', { class: 'field' }, h('label', { for: id }, label), control,
    help && h('p', { id: helpId, class: 'muted small' }, help), error);
  wrapper.input = input;
  wrapper.fail = (message) => {
    error.replaceChildren(...(message ? [icon('alert'), h('span', null, message)] : []));
    error.hidden = !message;
    if (message) input.setAttribute('aria-invalid', 'true');
    else input.removeAttribute('aria-invalid');
    const described = describe(Boolean(message));
    if (described) input.setAttribute('aria-describedby', described);
    else input.removeAttribute('aria-describedby');
  };
  input.addEventListener('input', () => { if (!error.hidden) wrapper.fail(''); });
  return wrapper;
}

/** Checks `[field, message or false]` pairs and moves to the first problem. */
export function validate(checks) {
  let first = null;
  const seen = new Set();
  for (const [target, message] of checks) {
    if (seen.has(target)) continue;
    target.fail(message || '');
    if (message) {
      seen.add(target);
      first ??= target;
    }
  }
  first?.input.focus();
  return !first;
}

export function codeField(label = 'Authenticator code', help = 'The 6 digits from your authenticator app, or a recovery code. Each works only once.') {
  return field(label, {
    help, iconName: 'clock', autocomplete: 'one-time-code', autocapitalize: 'off', spellcheck: 'false', maxlength: '32',
  });
}

/** Shows `value` with a copy button. */
export function copyRow(value, label, { code = true } = {}) {
  const copy = h('button', { type: 'button', class: 'btn small' }, icon('copy'), h('span', null, 'Copy'),
    h('span', { class: 'sr-only' }, ` ${label}`));
  copy.addEventListener('click', () => copyText(value, label));
  return h('div', { class: 'copy-row' }, h(code ? 'code' : 'span', null, value), copy);
}

export async function copyText(value, label) {
  try {
    await navigator.clipboard.writeText(value);
    toast(`Copied ${label}.`);
  } catch {
    toast('Your browser did not allow copying. Select the text and copy it yourself.', 'warn');
  }
}

export function saveFile(name, content, type) {
  const url = URL.createObjectURL(new Blob([content], { type }));
  h('a', { href: url, download: name }).click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

// ---- Dialog ----------------------------------------------------------------

export function closeDialogs() {
  document.querySelectorAll('dialog[open]').forEach((dialog) => dialog.close());
}

/**
 * The one dialog for actions that need care. It names the target, says what
 * happens, asks for the reason and stays open with the error if it fails.
 *
 *   askFirst({ title, target, effects: [], fields: [], reason: true,
 *              confirm: 'Disable user', danger: true, check, run })
 *
 * `run(reason)` does the work. Resolves to its result, or undefined if cancelled.
 */
export function askFirst({
  title, target, effects = [], fields = [], reason: needsReason = true, confirm, danger = false, check, run, audited = true,
}) {
  return new Promise((resolve) => {
    const opener = document.activeElement;
    let result;
    const reasonField = needsReason && field('Reason', {
      help: 'Kept in the audit log. Do not include passwords or codes.', multiline: true, maxlength: '500',
    });
    const problem = h('div', { 'aria-live': 'assertive' });
    const submit = button(confirm, { type: 'submit', kind: danger ? 'danger' : 'primary' });
    const cancel = button('Cancel', { onclick: () => dialog.close() });
    const form = h('form', { novalidate: true, method: 'dialog' },
      h('h2', { id: 'dialog-title' }, title),
      target && h('p', { class: 'dialog-target' }, target),
      effects.length > 0 && h('ul', { id: 'dialog-effects' }, effects.map((text) => h('li', null, text))),
      ...fields, reasonField, problem,
      h('div', { class: 'actions dialog-actions' }, cancel, submit),
      audited && h('p', { class: 'muted small' }, 'This is recorded in the audit log.'));
    const dialog = h('dialog', {
      'aria-labelledby': 'dialog-title', 'aria-describedby': effects.length ? 'dialog-effects' : null,
    }, form);

    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      if (submit.disabled) return;
      problem.replaceChildren();
      const reason = needsReason ? reasonField.input.value.trim() : '';
      const checks = [...(check?.() ?? [])];
      if (needsReason) checks.push([reasonField, !reason && 'Say why, so others can follow what happened.']);
      if (!validate(checks)) return;
      cancel.disabled = true;
      try {
        result = await busy(submit, 'Working…', () => run(reason));
        dialog.close();
      } catch (error) {
        if (!(error instanceof ApiError)) console.error(error);
        problem.replaceChildren(notice('bad', 'That did not work', errorText(error)));
      } finally {
        cancel.disabled = false;
      }
    });
    dialog.addEventListener('cancel', (event) => { if (submit.disabled) event.preventDefault(); });
    dialog.addEventListener('close', () => {
      dialog.remove();
      if (opener?.isConnected) opener.focus();
      resolve(result);
    });
    document.body.append(dialog);
    dialog.showModal();
    (form.querySelector('input, select, textarea') ?? cancel).focus();
  });
}
