<template>
  <v-alert type="warning" variant="tonal" class="mb-4" density="comfortable">
    <div class="font-weight-bold mb-1">請立即保存您的復原碼</div>
    <div class="text-body-2">
      忘記密碼時需要「信箱 + 復原碼」才能重設。此復原碼只會顯示這一次，
      使用後會自動換發新的一組。
    </div>
  </v-alert>

  <div
    class="d-flex align-center justify-space-between pa-4 mb-4 rounded-lg bg-grey-lighten-4"
  >
    <span class="recovery-code">{{ code }}</span>
    <v-btn
      :prepend-icon="copied ? 'mdi-check' : 'mdi-content-copy'"
      :color="copied ? 'success' : 'primary'"
      variant="tonal"
      @click="copy"
    >
      {{ copied ? "已複製" : "複製" }}
    </v-btn>
  </div>

  <v-checkbox
    v-model="saved"
    label="我已將復原碼妥善保存"
    color="primary"
    hide-details
    class="mb-2"
  />
</template>

<script setup lang="ts">
const props = defineProps<{ code: string }>();

/** 使用者是否勾選「已保存」；父層可據此啟用「繼續」按鈕 */
const saved = defineModel<boolean>("saved", { default: false });

const copied = ref(false);

const copy = async () => {
  try {
    await navigator.clipboard.writeText(props.code);
    copied.value = true;
    setTimeout(() => (copied.value = false), 2000);
  } catch {
    // 剪貼簿不可用（非 https 等），使用者仍可手動抄寫
  }
};
</script>

<style scoped>
.recovery-code {
  font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
  font-size: 1.4rem;
  font-weight: 700;
  letter-spacing: 0.08em;
  user-select: all;
}
</style>
