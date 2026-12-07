/** Builds elements. Text from the network is always set as text, never parsed as HTML. */
export function h(tag, props = {}, ...children) {
  const node = document.createElement(tag)
  for (const [key, value] of Object.entries(props)) {
    if (value === undefined || value === null || value === false) continue
    if (key.startsWith('on')) node.addEventListener(key.slice(2), value)
    else if (key === 'class') node.className = value
    else node.setAttribute(key, value === true ? '' : value)
  }
  node.append(...children.flat(3).filter((c) => c !== null && c !== undefined && c !== false))
  return node
}

const PATHS = {
  home: 'M3 11l9-7 9 7M5 10v10h5v-6h4v6h5V10',
  explore: 'M12 3a9 9 0 100 18 9 9 0 000-18zM15.5 8.5l-2 5-5 2 2-5z',
  search: 'M11 4a7 7 0 100 14 7 7 0 000-14zM20 20l-4-4',
  library: 'M5 4v16M10 4v16M14 5l5 15',
  profile: 'M12 3a9 9 0 100 18 9 9 0 000-18zM12 8a3 3 0 100 6 3 3 0 000-6zM6.5 18.5c1.5-2.5 9.5-2.5 11 0',
  person: 'M12 4a4 4 0 100 8 4 4 0 000-8zM4 20c0-6 16-6 16 0',
  gear: 'M12 9a3 3 0 100 6 3 3 0 000-6zM12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1',
  folder: 'M3 7V5h6l2 2h10v12H3z',
  plus: 'M12 5v14M5 12h14',
  check: 'M5 13l4 4 10-10',
  forward: 'M9 5l7 7-7 7',
  down: 'M6 9l6 6 6-6',
  quiet: 'M4 9h4l5-4v14l-5-4H4z',
  look: 'M12 3a9 9 0 100 18c2 0 1-3 3-3h3c2 0 3-1 3-3 0-7-4-12-9-12zM7.5 11h.01M11 7.5h.01M16 9h.01',
  play: 'M8 5l11 7-11 7z',
  pause: 'M8 5h3v14H8zM14 5h3v14h-3z',
  next: 'M6 5l10 7-10 7zM18 5v14',
  prev: 'M18 5L8 12l10 7zM6 5v14',
  shuffle: 'M16 4h4v4M4 20L20 4M4 4l5 5M15 15l5 5M16 20h4v-4',
  repeat: 'M17 3l3 3-3 3M4 11V9a3 3 0 013-3h13M7 21l-3-3 3-3M20 13v2a3 3 0 01-3 3H4',
  heart: 'M12 20s-8-4.6-8-10.5A4.5 4.5 0 0112 7a4.5 4.5 0 018 2.5C20 15.4 12 20 12 20z',
  more: 'M5 12h.01M12 12h.01M19 12h.01',
  queue: 'M4 6h16M4 12h16M4 18h9',
  lyrics: 'M12 3a3 3 0 00-3 3v5a3 3 0 006 0V6a3 3 0 00-3-3zM6 11a6 6 0 0012 0M12 17v4',
  volume: 'M4 9h4l5-4v14l-5-4H4zM17 9a4 4 0 010 6',
  back: 'M15 5l-7 7 7 7',
  close: 'M6 6l12 12M18 6L6 18',
  music: 'M9 18V5l11-2v13M9 18a3 3 0 11-3-3 3 3 0 013 3zM20 16a3 3 0 11-3-3 3 3 0 013 3z',
}

export function icon(name, { solid = false } = {}) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('aria-hidden', 'true')
  if (solid) svg.classList.add('solid')
  const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
  path.setAttribute('d', PATHS[name])
  svg.append(path)
  return svg
}

export const iconButton = (name, label, onclick, props = {}) =>
  h('button', { class: 'icon', 'aria-label': label, title: label, onclick, ...props },
    icon(name, { solid: name === 'heart' && props['aria-pressed'] === 'true' }))

export function art(url) {
  const placeholder = () => h('span', { class: 'art' }, icon('music'))
  if (!url) return placeholder()
  const img = h('img', { class: 'art', src: url, alt: '', loading: 'lazy' })
  img.addEventListener('error', () => img.replaceWith(placeholder()), { once: true })
  return img
}

/** A centred icon, headline and hint for loading and empty screens. */
export const state = (name, title, hint) => h('div', { class: 'state' }, icon(name), h('strong', {}, title), hint && h('span', {}, hint))

let toastTimer
export function toast(message) {
  const node = document.getElementById('toast')
  node.textContent = message
  node.classList.add('shown')
  clearTimeout(toastTimer)
  toastTimer = setTimeout(() => node.classList.remove('shown'), 2600)
}

export function openDialog(...content) {
  const dialog = document.getElementById('dialog')
  dialog.replaceChildren(...content)
  dialog.showModal()
}

export function closeDialog() {
  const dialog = document.getElementById('dialog')
  dialog.close()
  dialog.replaceChildren() // stops an embedded video
}
