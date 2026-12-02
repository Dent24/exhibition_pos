<template>
  <!-- 一日結帳連結無效（過期、被撤銷或網址錯誤）時的全頁提示 -->
  <div class="d-flex align-center justify-center pa-6" style="min-height: 100vh">
    <v-card class="pa-8 text-center" max-width="420">
      <v-icon color="error" size="56" class="mb-4">mdi-link-variant-off</v-icon>
      <div class="text-h6 font-weight-bold mb-2">無法開啟結帳頁</div>
      <p class="text-body-2 text-medium-emphasis mb-6">{{ message }}</p>
      <v-btn color="primary" variant="tonal" @click="reload">重新整理</v-btn>
    </v-card>
  </div>
</template>

<script setup lang="ts">
defineProps<{ message: string }>();

const reload = () => window.location.reload();
</script>
