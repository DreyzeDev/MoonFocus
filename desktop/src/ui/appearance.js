import { ACCENTS, THEMES } from '../core/library.js'
import { h, icon } from './dom.js'
import { getLibrary, update } from './store.js'

const name = (id) => id[0].toUpperCase() + id.slice(1)

/** Paints the page and the window buttons with the saved look. */
export function applyLook() {
  const { theme, accent, effects } = getLibrary()
  Object.assign(document.documentElement.dataset, { theme, accent, effects: effects ? 'on' : 'off' })
  const background = getComputedStyle(document.documentElement).getPropertyValue('--bg').trim()
  window.moonfocus.setTitleBar(background, theme === 'paper' ? '#16161c' : '#ffffff')
}

const preview = (theme) => h('div', { class: 'preview', 'aria-label': `Preview of the ${name(theme)} theme` },
  h('strong', {}, `Now in ${name(theme)}`),
  h('div', { class: 'card-line' },
    h('span', { class: 'cover' }),
    h('div', {}, h('div', { class: 'bar' }), h('div', { class: 'bar muted' })),
    h('span', { class: 'play' }, icon('pause', { solid: true }))))

const themeCard = (id, current, accent) => h('button', {
  class: 'theme', id: `theme-${id}`, 'aria-pressed': String(id === current), onclick: () => update((s) => ({ ...s, theme: id })),
},
// Each card carries its own theme's colours, whatever theme is active.
h('span', { class: 'swatch', 'data-theme': id, 'data-accent': accent }, h('i'), h('b'), h('u')),
name(id))

const accentButton = (id, current, theme) => h('button', {
  class: 'accent', id: `accent-${id}`, 'aria-pressed': String(id === current), onclick: () => update((s) => ({ ...s, accent: id })),
}, h('span', { class: 'dot', 'data-theme': theme, 'data-accent': id }), id)

const effectsSwitch = (on) => {
  const input = h('input', { type: 'checkbox', id: 'effects', onchange: (e) => update((s) => ({ ...s, effects: e.target.checked })) })
  input.checked = on
  return h('label', { class: 'switch' },
    h('div', {}, h('strong', {}, 'Effects'), h('span', { class: 'meta' }, 'Artwork glow, animations and card tilt')),
    input)
}

export async function appearance() {
  const { theme, accent, effects } = getLibrary()
  return [
    h('h1', {}, 'Appearance'),
    preview(theme),
    h('h2', {}, 'Theme'),
    h('div', { class: 'themes' }, THEMES.map((id) => themeCard(id, theme, accent))),
    h('h2', {}, 'Accent colour'),
    h('div', { class: 'accents' }, ACCENTS.map((id) => accentButton(id, accent, theme))),
    effectsSwitch(effects),
  ]
}
