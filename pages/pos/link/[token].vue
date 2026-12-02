<template>
  <!-- 一日結帳連結：免登入開啟指定攤位的 POS，依螢幕寬度切換版面（與 /pos 相同斷點） -->
  <PosMobile v-if="isMobile" :link-token="token" />
  <PosDesktop v-else :link-token="token" />
</template>

<script setup lang="ts">
definePageMeta({
  layout: "clear",
});

useHead({
  title: "POS 結帳（連結）",
  // 連結含權杖，避免被搜尋引擎收錄或經由 Referer 外流
  meta: [{ name: "robots", content: "noindex" }],
  link: [],
});

const route = useRoute();
const token = computed(() => String(route.params.token ?? ""));
const isMobile = ref(typeof window !== "undefined" && window.innerWidth < 600);
</script>
