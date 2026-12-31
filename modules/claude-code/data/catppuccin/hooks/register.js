import { makeColors } from './make-colors.js'

const { theme, problems } = makeColors({
  label: 'Catppuccin',
  light: {
    roles: { accent: '#8839ef', danger: '#d20f39', success: '#40a02b', warning: '#df8e1d', pro: '#1e66f5' },
    gray: {
      anchors: {
        'surface-0': '#eff1f5',
        'text-primary': '#4c4f69',
        'text-secondary': '#5c5f77',
        'text-muted': '#6c6f85',
      },
    },
  },
  dark: {
    roles: { accent: '#ca9ee6', danger: '#e78284', success: '#a6d189', warning: '#e5c890', pro: '#8caaee' },
    gray: {
      // Flat on purpose: Desktop refuses the whole theme once surface-3 is any lighter.
      anchors: {
        'surface-0': '#303446',
        'surface-1': '#303446',
        'surface-2': '#303446',
        'surface-3': '#303446',
        'text-primary': '#c6d0f5',
        'text-secondary': '#b5bfe2',
        'text-muted': '#a5adce',
      },
    },
  },
})

export const register = on => {
  on('session.start', async ($, e, next) => {
    const unpainted = problems.find(line => line.startsWith("Desktop won't paint"))
    if (unpainted !== undefined) $.ui.toast(unpainted)
    await $.theme.set({ colors: theme })
    return next(e)
  })
}
