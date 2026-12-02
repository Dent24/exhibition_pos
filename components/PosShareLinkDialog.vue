<template>
  <v-dialog v-model="open" max-width="560" scrollable>
    <v-card>
      <v-card-title class="pa-6 pb-1">POS 結帳連結</v-card-title>
      <v-card-subtitle class="px-6 pb-2">{{ boothName }}</v-card-subtitle>

      <v-card-text class="px-6">
        <p class="text-body-2 text-medium-emphasis mb-4">
          產生只在指定日期當天有效的連結，交給幫忙顧攤的人，對方不用登入就能開啟此攤位的 POS 結帳。
          持有連結的人只能結帳，看不到銷售紀錄、也不能退貨。隨時可以撤銷。
        </p>

        <!-- 產生新連結 -->
        <v-form ref="form" @submit.prevent="createLink">
          <v-row dense>
            <v-col cols="12" sm="5">
              <v-text-field
                v-model="validDate"
                label="可用日期"
                type="date"
                :min="today"
                :rules="[dateRule]"
              />
            </v-col>
            <v-col cols="12" sm="7">
              <v-text-field
                v-model="label"
                label="備註（選填）"
                placeholder="例如：小明、第二台收銀"
                maxlength="30"
              />
            </v-col>
          </v-row>
          <v-btn
            color="primary"
            prepend-icon="mdi-link-plus"
            block
            :loading="creating"
            @click="createLink"
          >
            產生連結
          </v-btn>
        </v-form>

        <v-divider class="my-6" />

        <!-- 連結清單 -->
        <div class="text-subtitle-2 font-weight-bold mb-3">已產生的連結</div>
        <v-progress-linear v-if="loading" indeterminate color="primary" class="mb-3" />
        <div
          v-else-if="links.length === 0"
          class="text-body-2 text-medium-emphasis text-center py-4"
        >
          尚未產生任何連結
        </div>

        <v-card v-for="link in links" :key="link.id" class="pa-3 mb-3">
          <div class="d-flex align-center ga-2">
            <div class="flex-grow-1" style="min-width: 0">
              <div class="font-weight-bold">
                {{ formatDate(link.valid_date) }}
                <span v-if="link.label" class="text-medium-emphasis font-weight-regular">
                  ・{{ link.label }}
                </span>
              </div>
              <div class="text-caption text-medium-emphasis">
                已結帳 {{ link.order_count }} 筆
              </div>
            </div>
            <v-chip size="small" :color="statusOf(link).color" variant="tonal">
              {{ statusOf(link).text }}
            </v-chip>
          </div>

          <div v-if="isUsable(link)" class="d-flex flex-wrap ga-2 mt-3">
            <v-btn
              size="small"
              variant="tonal"
              color="primary"
              :prepend-icon="copiedId === link.id ? 'mdi-check' : 'mdi-content-copy'"
              @click="copyLink(link)"
            >
              {{ copiedId === link.id ? "已複製" : "複製連結" }}
            </v-btn>
            <v-btn
              size="small"
              variant="tonal"
              prepend-icon="mdi-qrcode"
              @click="qrId = qrId === link.id ? null : link.id"
            >
              {{ qrId === link.id ? "收起 QR Code" : "QR Code" }}
            </v-btn>
            <v-spacer />
            <v-btn
              size="small"
              variant="text"
              color="error"
              prepend-icon="mdi-link-variant-off"
              @click="revokeLink(link)"
            >
              撤銷
            </v-btn>
          </div>

          <div v-if="qrId === link.id" class="d-flex flex-column align-center mt-4">
            <div class="pa-3 bg-white rounded-lg">
              <qrcode-vue :value="linkUrl(link)" :size="180" level="M" />
            </div>
            <div class="text-caption text-medium-emphasis mt-2 text-center" style="word-break: break-all">
              {{ linkUrl(link) }}
            </div>
          </div>
        </v-card>
      </v-card-text>

      <v-card-actions class="pa-6 pt-0">
        <v-spacer />
        <v-btn variant="text" @click="open = false">關閉</v-btn>
      </v-card-actions>
    </v-card>
  </v-dialog>
</template>

<script setup lang="ts">
import QrcodeVue from "qrcode.vue";
import type { VForm } from "vuetify/components";
import type { Database } from "~/types/database";

type ShareLink =
  Database["public"]["Functions"]["list_pos_share_links"]["Returns"][number];

const props = defineProps<{
  boothId: number | null;
  boothName: string;
  /** 展覽開始日；尚未開展時預設帶入開始日 */
  startDate: string | null;
}>();

const open = defineModel<boolean>({ default: false });

const supabase = useDb();
const snackbar = useSnackbar();
const { confirm } = useConfirm();
const config = useRuntimeConfig();

const links = ref<ShareLink[]>([]);
const loading = ref(false);
const creating = ref(false);
const form = ref<VForm | null>(null);
const validDate = ref("");
const label = ref("");
const copiedId = ref<number | null>(null);
const qrId = ref<number | null>(null);

/** 本地日期 YYYY-MM-DD */
const toLocalDate = (value: Date | string): string => {
  const d = new Date(value);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

const today = computed(() => toLocalDate(new Date()));

const dateRule = (v: string) => {
  if (!v) return "請選擇日期";
  if (v < today.value) return "不能選擇過去的日期";
  return true;
};

const linkUrl = (link: ShareLink) =>
  `${window.location.origin}${config.app.baseURL}pos/link/${link.token}`;

const isUsable = (link: ShareLink) =>
  !link.revoked_at && link.valid_date >= today.value;

const statusOf = (link: ShareLink) => {
  if (link.revoked_at) return { text: "已撤銷", color: "grey" };
  if (link.is_active) return { text: "今日有效", color: "success" };
  if (link.valid_date > today.value) return { text: "尚未開始", color: "info" };
  return { text: "已過期", color: "grey" };
};

const fetchLinks = async () => {
  if (!props.boothId) return;
  loading.value = true;
  const { data, error } = await supabase.rpc("list_pos_share_links", {
    p_booth_id: props.boothId,
  });
  loading.value = false;
  if (error) {
    snackbar.error(`載入連結失敗：${error.message}`);
    return;
  }
  links.value = data ?? [];
};

const createLink = async () => {
  if (!props.boothId || !form.value) return;
  const { valid } = await form.value.validate();
  if (!valid) return;

  creating.value = true;
  const { data, error } = await supabase.rpc("create_pos_share_link", {
    p_booth_id: props.boothId,
    p_valid_date: validDate.value,
    p_label: label.value.trim() || null,
  });
  creating.value = false;

  if (error) {
    snackbar.error(`產生失敗：${error.message}`);
    return;
  }
  label.value = "";
  await fetchLinks();
  // 自動展開剛產生的連結的 QR Code，方便直接掃描
  qrId.value = (data as { id?: number } | null)?.id ?? null;
  snackbar.success("連結已產生");
};

const copyLink = async (link: ShareLink) => {
  try {
    await navigator.clipboard.writeText(linkUrl(link));
    copiedId.value = link.id;
    setTimeout(() => (copiedId.value = null), 2000);
  } catch {
    snackbar.error("無法複製，請改用 QR Code 或手動複製網址");
    qrId.value = link.id;
  }
};

const revokeLink = async (link: ShareLink) => {
  const ok = await confirm({
    title: "撤銷連結",
    message: `撤銷後，持有 ${formatDate(link.valid_date)} 這個連結的人將無法再結帳。尚未上傳的離線交易也會被拒絕，需要攤主手動補登。確定撤銷嗎？`,
    confirmText: "撤銷",
    confirmColor: "error",
  });
  if (!ok) return;

  const { error } = await supabase.rpc("revoke_pos_share_link", {
    p_link_id: link.id,
  });
  if (error) {
    snackbar.error(`撤銷失敗：${error.message}`);
    return;
  }
  snackbar.success("連結已撤銷");
  fetchLinks();
};

// 每次打開時重設表單並載入清單
watch(open, (isOpen) => {
  if (!isOpen) return;
  const start = props.startDate ? toLocalDate(props.startDate) : "";
  validDate.value = start && start > today.value ? start : today.value;
  label.value = "";
  qrId.value = null;
  links.value = [];
  fetchLinks();
});
</script>
