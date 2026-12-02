<template>
  <v-app>
    <v-layout>
      <v-main class="bg-background">
        <div
          v-if="isPublicPath(route.path) && !route.path.startsWith('/pos/')"
          class="position-absolute"
          style="top: 12px; right: 12px; z-index: 5"
        >
          <ThemeToggle />
        </div>
        <NuxtPage />
      </v-main>
      <AppUi />
    </v-layout>
  </v-app>
</template>

<script setup lang="ts">
const mainStore = useMainStore();
const user = useSupabaseUser();
const router = useRouter();
const route = useRoute();

watch(
  user,
  (newUser) => {
    if (!newUser && !mainStore.isLoggedIn) {
      // POS 頁也使用此 layout：登出時導回登入頁（公開頁除外）
      if (!isPublicPath(router.currentRoute.value.path)) {
        router.push("/login");
      }
    }
  },
  { immediate: true }
);
</script>
