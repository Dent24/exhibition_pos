export default defineNuxtConfig({
  ssr: false,
  app: {
    baseURL: '/exhibition_pos/', 
    head: {
      link: [
        { rel: 'preconnect', href: 'https://fonts.googleapis.com' },
        { rel: 'preconnect', href: 'https://fonts.gstatic.com', crossorigin: '' },
        {
          rel: 'stylesheet',
          href: 'https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=Noto+Sans+TC:wght@400;500;700;900&display=swap',
        },
      ],
    },
    buildAssetsDir: 'assets', // 避免 GitHub Pages 阻擋底線開頭的資料夾
  },
  modules: ['@pinia/nuxt', '@nuxtjs/supabase', 'pinia-plugin-persistedstate/nuxt'],
  build: {
    transpile: ['vuetify'],
  },
  css: ['@/assets/scss/base.scss', 'vuetify/lib/styles/main.css',
    '@mdi/font/css/materialdesignicons.css'],
  vite: {
    define: {
      'process.env.DEBUG': 'false',
    },
  },
  supabase: {
    redirect: false
  }
})
