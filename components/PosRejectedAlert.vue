<template>
  <v-alert
    v-if="items.length > 0"
    type="error"
    variant="tonal"
    density="compact"
    class="mb-4"
  >
    <div class="font-weight-bold mb-1">
      {{ items.length }} 筆交易被伺服器拒絕，未寫入資料庫
    </div>
    <div class="text-body-2 mb-2">
      請確認後到「攤位銷售紀錄」用「手動新增銷售」補登，處理完再按「已處理」。
    </div>
    <v-list density="compact" bg-color="transparent" class="pa-0">
      <v-list-item v-for="r in items" :key="r.localId" class="px-0">
        <v-list-item-title class="text-body-2">
          {{ formatDateTimeFull(new Date(r.queuedAt).toISOString()) }}｜{{
            r.method
          }}｜{{ describeItems(r) }}
        </v-list-item-title>
        <v-list-item-subtitle class="text-caption">
          原因：{{ r.reason }}
        </v-list-item-subtitle>
        <template #append>
          <v-btn size="small" variant="text" @click="onDismiss(r.localId)">
            已處理
          </v-btn>
        </template>
      </v-list-item>
    </v-list>
  </v-alert>
</template>

<script setup lang="ts">
import type { RejectedCheckout } from "~/composables/usePosSystem";

defineProps<{ items: RejectedCheckout[] }>();
const emit = defineEmits<{ dismiss: [localId: string] }>();

const { confirm } = useConfirm();

const describeItems = (r: RejectedCheckout) =>
  r.items
    .map((i) => `${i.name ?? `#${i.detail_id}`} ×${i.quantity}`)
    .join("、");

const onDismiss = async (localId: string) => {
  const ok = await confirm({
    title: "移除這筆交易",
    message: "確定已補登或不需要這筆交易了嗎？移除後無法復原。",
    confirmText: "移除",
    confirmColor: "error",
  });
  if (ok) emit("dismiss", localId);
};
</script>
