<template>
  <v-container>
    <v-row align="end" class="mb-6">
      <v-col cols="12" md="">
        <p
          class="font-weight-black text-high-emphasis mb-2"
          :class="mobile ? 'text-h5' : 'text-display-medium'"
        >
          展覽管理
        </p>
        <p class="text-medium-emphasis mb-0">
          新增展覽後，攤主即可在「設定參展攤位」登記攤位。
        </p>
      </v-col>
      <v-col cols="12" md="auto">
        <v-btn
          class="font-weight-bold"
          color="primary"
          prepend-icon="mdi-plus"
          :size="mobile ? 'default' : 'large'"
          :block="mobile"
          @click="openDialog()"
        >
          新增展覽
        </v-btn>
      </v-col>
    </v-row>

    <v-card class="rounded-xl" border elevation="0">
      <v-data-table
        :headers="headers"
        :items="exhibitions"
        :loading="loading"
        :mobile="mobile"
        item-value="id"
        no-data-text="尚無展覽"
        :items-per-page="20"
      >
        <template #item.name="{ item }">
          <div class="font-weight-bold">{{ item.name }}</div>
          <a
            v-if="item.link"
            :href="item.link"
            target="_blank"
            rel="noopener"
            class="text-caption"
            >官網連結</a
          >
        </template>
        <template #item.period="{ item }">
          <div class="font-weight-medium">{{ dayCount(item) }}天</div>
          <div class="text-caption text-medium-emphasis">
            {{ formatDate(item.start_date) }} ~ {{ formatDate(item.end_date) }}
          </div>
        </template>
        <template #item.status="{ item }">
          <v-chip
            size="small"
            :color="statusOf(item).color"
            variant="tonal"
          >
            {{ statusOf(item).text }}
          </v-chip>
        </template>
        <template #item.actions="{ item }">
          <div class="d-flex ga-1 justify-end">
            <v-btn
              icon="mdi-content-copy"
              size="small"
              variant="text"
              title="複製為新展覽"
              @click="openDialog(item, true)"
            />
            <v-btn
              icon="mdi-pencil-outline"
              size="small"
              variant="text"
              color="primary"
              title="修改"
              @click="openDialog(item)"
            />
            <v-btn
              icon="mdi-delete-outline"
              size="small"
              variant="text"
              color="error"
              @click="handleDelete(item)"
            />
          </div>
        </template>
      </v-data-table>
    </v-card>

    <v-dialog v-model="dialog" max-width="520" persistent>
      <v-card class="rounded-xl">
        <v-card-title class="pa-6 pb-2">
          {{ editing.id ? "修改展覽" : "新增展覽" }}
        </v-card-title>
        <v-card-text class="px-6">
          <v-form ref="form" @submit.prevent="handleSave">
            <v-text-field
              v-model="editing.name"
              label="展覽名稱"
              :rules="[required]"
              variant="outlined"
              class="mb-2"
            />
            <v-row dense>
              <v-col cols="6">
                <v-text-field
                  v-model="editing.start"
                  label="開始日期"
                  type="date"
                  :rules="[required]"
                  variant="outlined"
                />
              </v-col>
              <v-col cols="6">
                <v-text-field
                  v-model="editing.end"
                  label="結束日期"
                  type="date"
                  :rules="[required, endAfterStart]"
                  variant="outlined"
                />
              </v-col>
            </v-row>
            <v-text-field
              v-model="editing.location"
              label="地點"
              :rules="[required]"
              variant="outlined"
              class="mb-2"
            />
            <v-text-field
              v-model="editing.link"
              label="官網連結（選填）"
              placeholder="https://"
              :rules="[validUrl]"
              variant="outlined"
            />
          </v-form>
          <v-alert
            v-if="editing.id && isLocked"
            type="warning"
            variant="tonal"
            density="compact"
            class="mt-2"
          >
            此展覽已開始，攤主的攤位已鎖定。修改日期會影響鎖定狀態。
          </v-alert>
        </v-card-text>
        <v-card-actions class="pa-6 pt-0">
          <v-spacer />
          <v-btn variant="text" :disabled="saving" @click="dialog = false">
            取消
          </v-btn>
          <v-btn
            color="primary"
            variant="flat"
            :loading="saving"
            @click="handleSave"
          >
            儲存
          </v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>
  </v-container>
</template>

<script setup lang="ts">
import { useDisplay } from "vuetify";
import type { VForm } from "vuetify/components";
import type { Tables } from "~/types/database";

useHead({ title: "展覽管理" });

type Exhibition = Tables<"Exhibitions">;

const supabase = useDb();
const snackbar = useSnackbar();
const { confirm } = useConfirm();
const { smAndDown: mobile } = useDisplay();

const exhibitions = ref<Exhibition[]>([]);
const loading = ref(false);

const headers = [
  { title: "展覽", key: "name" },
  { title: "期間", key: "period", sortable: false },
  { title: "地點", key: "location" },
  { title: "狀態", key: "status", sortable: false },
  { title: "", key: "actions", sortable: false, align: "end" as const },
];

const statusOf = (item: Exhibition) => {
  if (isExhibitionEnded(item.end_date)) return { text: "已結束", color: "grey" };
  if (getExhibitionStatus(item.start_date) === "locked")
    return { text: "進行中", color: "success" };
  return { text: "未開始", color: "primary" };
};

const fetchExhibitions = async () => {
  loading.value = true;
  const { data, error } = await supabase
    .from("Exhibitions")
    .select("*")
    .order("start_date", { ascending: false });
  loading.value = false;
  if (error) {
    snackbar.error(`載入展覽失敗：${error.message}`);
    return;
  }
  exhibitions.value = data ?? [];
};

// ---------- 新增 / 修改 ----------
const form = ref<VForm | null>(null);
const dialog = ref(false);
const saving = ref(false);
const editing = ref({
  id: null as number | null,
  name: "",
  start: "",
  end: "",
  location: "",
  link: "",
});

/** timestamptz → 本地日期 YYYY-MM-DD（給 <input type="date">） */
const toDateInput = (value?: string | null): string => {
  if (!value) return "";
  const d = new Date(value);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

/** 本地日期 YYYY-MM-DD → 當地午夜的 ISO 字串 */
const fromDateInput = (value: string): string =>
  new Date(`${value}T00:00:00`).toISOString();

const isLocked = computed(
  () => getExhibitionStatus(editing.value.start || null) === "locked"
);

const required = (v: string) => !!v?.trim() || "必填";
const endAfterStart = (v: string) =>
  !v || !editing.value.start || v >= editing.value.start || "結束日期不可早於開始日期";
const validUrl = (v: string) =>
  !v || /^https?:\/\/\S+$/.test(v.trim()) || "請輸入 http(s):// 開頭的網址";

/** 展覽總天數（含首尾兩天，以本地日期計算） */
const dayCount = (item: Exhibition): number => {
  const start = toDateInput(item.start_date);
  const end = toDateInput(item.end_date);
  if (!start || !end) return 0;
  const ms = Date.parse(`${end}T00:00:00Z`) - Date.parse(`${start}T00:00:00Z`);
  return Math.max(1, Math.round(ms / 86_400_000) + 1);
};

/** asCopy：帶入該展覽的資料，但存成一筆新展覽 */
const openDialog = (item?: Exhibition, asCopy = false) => {
  editing.value.id = asCopy ? null : item?.id ?? null;
  editing.value.name = item?.name ?? "";
  editing.value.start = toDateInput(item?.start_date);
  editing.value.end = toDateInput(item?.end_date);
  editing.value.location = item?.location ?? "";
  editing.value.link = item?.link ?? "";
  dialog.value = true;
};

const handleSave = async () => {
  if (!form.value) return;
  const { valid } = await form.value.validate();
  if (!valid) return;

  saving.value = true;
  const { error } = await supabase.rpc("admin_save_exhibition", {
    p_id: editing.value.id,
    p_name: editing.value.name,
    p_start_date: fromDateInput(editing.value.start),
    p_end_date: fromDateInput(editing.value.end),
    p_location: editing.value.location,
    p_link: editing.value.link || null,
  });
  saving.value = false;

  if (error) {
    snackbar.error(`儲存失敗：${error.message}`);
    return;
  }
  snackbar.success(editing.value.id ? "展覽已更新" : "展覽已新增");
  dialog.value = false;
  fetchExhibitions();
};

// ---------- 刪除 ----------
const handleDelete = async (item: Exhibition) => {
  const ok = await confirm({
    title: "刪除展覽",
    message: `確定要刪除「${item.name}」嗎？已有攤主登記攤位的展覽無法刪除。`,
    confirmText: "刪除",
    confirmColor: "error",
  });
  if (!ok) return;

  const { error } = await supabase.rpc("admin_delete_exhibition", {
    p_id: item.id,
  });
  if (error) {
    snackbar.error(`刪除失敗：${error.message}`);
    return;
  }
  snackbar.success("展覽已刪除");
  fetchExhibitions();
};

onMounted(fetchExhibitions);
</script>
