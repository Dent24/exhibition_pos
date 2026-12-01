import '@mdi/font/css/materialdesignicons.css'
import { createVuetify, type ThemeDefinition } from 'vuetify'
import * as components from 'vuetify/components'
import * as directives from 'vuetify/directives'
import { aliases, mdi } from 'vuetify/iconsets/mdi'

// =============================================================
// 設計系統：簡潔專業風（橘色主色、細邊框取代陰影）＋ 淺色 / 深色雙模式
// 頁面請使用主題色名稱（primary / secondary / surface-light / hero …）
// 與 text-high-emphasis / text-medium-emphasis，不要寫死 grey / blue 色階，
// 否則深色模式下會看不清楚。
// =============================================================

const light: ThemeDefinition = {
  dark: false,
  colors: {
    background: '#F6F6F8',
    surface: '#FFFFFF',
    'surface-light': '#F1F1F4', // 次要區塊、輸入區底色
    'surface-variant': '#2C2C30',
    'on-surface-variant': '#F1F1F4',
    primary: '#D2560E', // 橘
    'on-primary': '#FFFFFF',
    secondary: '#0F6E56', // 青綠：通販、組合包等次要分類
    hero: '#431407', // 首頁 / 攤位頁的重點深色卡片（深棕橘）
    'on-hero': '#FFFFFF',
    success: '#1D8A66',
    warning: '#A16207', // 黃褐，避免與橘色主色混淆
    error: '#D23B3A',
    info: '#2F7BC8',
  },
  variables: {
    'border-color': '#18181B',
    'border-opacity': 0.1,
    'medium-emphasis-opacity': 0.64,
  },
}

const dark: ThemeDefinition = {
  dark: true,
  colors: {
    background: '#111113',
    surface: '#1B1B1F',
    'surface-light': '#26262B',
    'surface-variant': '#E4E4E8',
    'on-surface-variant': '#1B1B1F',
    primary: '#FF9A4D',
    'on-primary': '#3A1600',
    secondary: '#5DCAA5',
    'on-secondary': '#04342C',
    hero: '#4A1F0B',
    'on-hero': '#FFFFFF',
    success: '#4CC497',
    'on-success': '#04342C',
    warning: '#FACC15',
    'on-warning': '#422006',
    error: '#F07A79',
    'on-error': '#501313',
    info: '#7DB3EA',
  },
  variables: {
    'border-color': '#FFFFFF',
    'border-opacity': 0.12,
    'medium-emphasis-opacity': 0.68,
  },
}

/** 使用者選擇的主題（system 跟隨作業系統），存在 localStorage */
export const THEME_STORAGE_KEY = 'exhibition-pos-theme'
export type ThemePreference = 'system' | 'light' | 'dark'

const readThemePreference = (): ThemePreference => {
  try {
    const v = localStorage.getItem(THEME_STORAGE_KEY)
    return v === 'light' || v === 'dark' ? v : 'system'
  } catch {
    return 'system'
  }
}

const field = { variant: 'outlined', density: 'comfortable', color: 'primary', rounded: 'lg' } as const

export default defineNuxtPlugin((nuxtApp) => {
  const vuetify = createVuetify({
    ssr: true,
    components,
    directives,
    icons: {
      defaultSet: 'mdi',
      aliases,
      sets: { mdi },
    },
    theme: {
      defaultTheme: import.meta.client ? readThemePreference() : 'light',
      themes: { light, dark },
    },
    defaults: {
      VCard: { elevation: 0, border: true, rounded: 'lg' },
      VBtn: { elevation: 0, rounded: 'lg', class: 'text-none' },
      VTextField: field,
      VTextarea: field,
      VSelect: field,
      VAutocomplete: field,
      VCombobox: field,
      VAlert: { rounded: 'lg' },
      VChip: { rounded: 'md' },
      VSwitch: { color: 'primary', inset: true },
      VCheckbox: { color: 'primary' },
      VDataTable: { hover: true },
      VAppBar: { elevation: 0, border: 'b' },
      VNavigationDrawer: { elevation: 0 },
      VDialog: { VCard: { rounded: 'xl', border: false, elevation: 8 } },
      VMenu: { VCard: { border: true, elevation: 4 } },
    },
  })

  nuxtApp.vueApp.use(vuetify)
})
