<template>
  <!-- 一日結帳連結模式：取代攤位下拉選單，顯示目前攤位與有效日期 -->
  <v-card class="pa-3 d-flex align-center ga-3">
    <v-avatar color="primary" variant="tonal" rounded="lg" size="40">
      <v-icon>mdi-link-variant</v-icon>
    </v-avatar>
    <div class="flex-grow-1" style="min-width: 0">
      <div class="font-weight-bold text-truncate">
        {{ info?.boothName || "載入中…" }}
      </div>
      <div class="text-caption text-medium-emphasis">
        結帳連結・僅限 {{ formatDate(info?.validDate) }} 當天使用
      </div>
    </div>
  </v-card>
</template>

<script setup lang="ts">
import type { PosLinkInfo } from "~/composables/usePosSystem";

defineProps<{ info: PosLinkInfo | null }>();
</script>
