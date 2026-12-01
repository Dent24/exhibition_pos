<template>
  <v-app>
    <v-layout>
      <v-main>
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
