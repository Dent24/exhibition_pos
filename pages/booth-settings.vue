<template>
  <v-container>
    <v-row align="end" class="mb-6 mb-md-10">
      <v-col cols="12" md="">
        <p
          class="font-weight-black text-high-emphasis mb-2"
          :class="mobile ? 'text-h5' : 'text-display-medium'"
        >
          設定參展攤位
        </p>
        <p class="text-medium-emphasis mb-0">管理展場平面位置與攤主進駐資訊。</p>
      </v-col>
      <v-col cols="12" md="auto" class="d-flex ga-2" :class="{ 'flex-column': mobile }">
        <v-btn
          class="font-weight-bold"
          color="primary"
          prepend-icon="mdi-plus"
          :size="mobile ? 'default' : 'large'"
          :block="mobile"
          @click="openCreate('exhibition')"
        >
          新增參展展覽
        </v-btn>
        <v-btn
          class="font-weight-bold"
          color="secondary"
          prepend-icon="mdi-truck-delivery-outline"
          :size="mobile ? 'default' : 'large'"
          :block="mobile"
          variant="flat"
          @click="openCreate('permanent')"
        >
          新增通販攤位
        </v-btn>
      </v-col>
    </v-row>

    <v-row class="mb-8">
      <v-col cols="12" md="3">
        <v-card class="pa-6 rounded-xl">
          <v-icon class="mb-4" color="primary" size="32">
            mdi-calendar-check
          </v-icon>
          <div class="text-display-medium font-weight-black">
            {{ totalExhibitionsCount }}
          </div>
          <div class="text-title-medium font-weight-bold text-medium-emphasis">
            目前所有活動
          </div>
        </v-card>
      </v-col>
      <v-col cols="12" md="3">
        <v-card class="pa-6 rounded-xl">
          <v-icon class="mb-4" color="warning" size="32">
            mdi-store
          </v-icon>
          <div class="text-display-medium font-weight-black">
            {{ myBoothsCount }}
          </div>
          <div class="text-title-medium font-weight-bold text-medium-emphasis">
            自有攤位
          </div>
        </v-card>
      </v-col>
      <v-col cols="12" md="6">
        <v-card
          class="pa-6 rounded-xl d-flex align-center justify-space-between h-100"
          color="hero"
        >
          <template v-if="featuredExhibition">
            <div>
              <div class="text-display-small font-weight-bold mb-1">
                {{ featuredExhibition.name }}
              </div>
              <p class="text-title-medium mb-0 opacity-70">
                {{ featuredExhibition.daysText }} /
                {{ featuredExhibition.statusText }}
              </p>
            </div>
            <v-btn
              class="font-weight-bold"
              color="primary"
              rounded="pill"
              :href="featuredExhibition.link"
              target="_blank"
            >
              前往官網
            </v-btn>
          </template>
          <div v-else>
            <div class="text-display-small font-weight-bold mb-1 opacity-70">
              暫無進行中活動
            </div>
          </div>
        </v-card>
      </v-col>
    </v-row>

    <!-- 手機版：卡片清單 -->
    <div v-if="mobile">
      <v-progress-linear
        v-if="loading"
        indeterminate
        color="primary"
        class="mb-4"
        rounded
      ></v-progress-linear>

      <v-card
        v-for="item in exhibitionsTableItems"
        :key="item.id"
        border
        elevation="0"
        class="mb-3 rounded-lg pa-3"
      >
        <div class="d-flex align-center">
          <v-avatar
            :color="item.color"
            class="mr-3"
            rounded="lg"
            size="40"
            variant="tonal"
          >
            <v-icon :color="item.color">{{ item.icon }}</v-icon>
          </v-avatar>
          <div class="flex-grow-1" style="min-width: 0">
            <div class="font-weight-bold text-subtitle-1 text-truncate">
              {{ item.name }}
            </div>
            <div class="d-flex align-center text-caption text-medium-emphasis">
              <v-icon class="mr-1" color="primary" size="14"
                >mdi-map-marker</v-icon
              >
              {{ item.location }}
            </div>
          </div>
          <template v-if="!item.isEnded">
            <v-btn
              color="secondary"
              icon="mdi-link-variant"
              size="small"
              variant="text"
              title="POS 結帳連結"
              @click="openShareLinks(item)"
            ></v-btn>
            <v-btn
              color="primary"
              icon="mdi-pencil-outline"
              size="small"
              variant="text"
              @click="openEdit(item.raw)"
            ></v-btn>
            <v-btn
              color="error"
              icon="mdi-delete-outline"
              size="small"
              variant="text"
              @click="deleteBooth(item.id)"
            ></v-btn>
          </template>
          <v-chip v-else size="x-small" color="grey" variant="flat"
            >已鎖定</v-chip
          >
        </div>

        <v-divider class="my-3"></v-divider>

        <div class="d-flex justify-space-between align-center">
          <div class="text-caption text-medium-emphasis">
            {{ item.dateRange }}
          </div>
          <v-chip
            class="font-weight-bold"
            :color="item.booth !== '未設定' ? 'success' : 'grey'"
            size="small"
            variant="flat"
          >
            攤位：{{ item.booth }}
          </v-chip>
        </div>
      </v-card>

      <v-card
        v-if="exhibitionsTableItems.length === 0 && !loading"
        border
        elevation="0"
        class="rounded-lg pa-10 text-center text-medium-emphasis"
      >
        目前沒有參展紀錄
      </v-card>
    </div>

    <!-- 桌機版：表格 -->
    <v-card v-else :loading="loading">
      <v-data-table
        :headers="headers"
        :items="exhibitionsTableItems"
        :loading="loading"
        class="elevation-0"
        disable-sort
      >
        <template v-slot:item.name="{ item }">
          <div class="d-flex align-center py-3">
            <v-avatar
              :color="item.color"
              class="mr-4"
              rounded="lg"
              size="40"
              variant="tonal"
            >
              <v-icon :color="item.color">{{ item.icon }}</v-icon>
            </v-avatar>
            <div class="font-weight-bold text-subtitle-1">
              {{ item.name }}
            </div>
          </div>
        </template>

        <template v-slot:item.booth="{ item }">
          <v-chip
            class="font-weight-bold"
            :color="item.booth !== '未設定' ? 'success' : 'grey'"
            size="small"
            variant="flat"
          >
            {{ item.booth }}
          </v-chip>
        </template>

        <template v-slot:item.location="{ item }">
          <div class="d-flex align-center text-body-2">
            <v-icon class="mr-1" color="primary" size="16"
              >mdi-map-marker</v-icon
            >
            {{ item.location }}
          </div>
        </template>

        <template v-slot:item.actions="{ item }">
          <div class="d-flex justify-end">
            <template v-if="!item.isEnded">
              <v-btn
                class="mr-2"
                color="secondary"
                icon="mdi-link-variant"
                size="small"
                variant="text"
                title="POS 結帳連結"
                @click="openShareLinks(item)"
              ></v-btn>
              <v-btn
                class="mr-2"
                color="primary"
                icon="mdi-pencil-outline"
                size="small"
                variant="text"
                @click="openEdit(item.raw)"
              ></v-btn>
              <v-btn
                color="error"
                icon="mdi-delete-outline"
                size="small"
                variant="text"
                @click="deleteBooth(item.id)"
              ></v-btn>
            </template>
            <v-chip v-else size="x-small" color="grey" variant="flat"
              >已鎖定</v-chip
            >
          </div>
        </template>

        <template v-slot:no-data>
          <div class="pa-10 text-medium-emphasis">目前沒有參展紀錄</div>
        </template>
      </v-data-table>
    </v-card>

    <v-dialog
      v-model="dialog"
      max-width="560px"
      persistent
      scrollable
      transition="dialog-bottom-transition"
    >
      <v-card class="rounded-xl overflow-hidden">
        <div
          class="px-6 py-5 bg-surface-light border-b d-flex justify-space-between align-center"
        >
          <div class="font-weight-black text-high-emphasis">
            {{
              isEdit
                ? "修改攤位資訊"
                : isPermanent
                ? "新增通販攤位"
                : "新增參展展覽"
            }}
          </div>
          <v-btn
            icon="mdi-close"
            variant="text"
            color="grey"
            density="comfortable"
            @click="dialog = false"
          ></v-btn>
        </div>

        <v-card-text class="pa-8">
          <!-- 展覽攤位：選擇展覽 -->
          <div v-if="!isPermanent" class="mb-6">
            <label class="font-weight-bold text-medium-emphasis d-block mb-2">
              選擇展覽
            </label>
            <v-select
              v-model="form.exhibition_id"
              :items="availableExhibitions"
              item-title="name"
              item-value="id"
              placeholder="請選擇展覽活動"
              flat
              hide-details
              :disabled="isEdit"
              :no-data-text="isEdit ? '正在編輯中' : '目前無可選展覽'"
            >
              <!-- 選項：左側展覽名稱、右側展覽日期 -->
              <template #item="{ props: itemProps, item }">
                <v-list-item v-bind="itemProps">
                  <template #append>
                    <span class="text-body-2 text-medium-emphasis ml-4">
                      {{ formatExhibitionPeriod(item) }}
                    </span>
                  </template>
                </v-list-item>
              </template>
            </v-select>
          </div>

          <!-- 通販攤位：輸入名稱 -->
          <div v-else class="mb-6">
            <label class="font-weight-bold text-medium-emphasis d-block mb-2">
              通販攤位名稱
            </label>
            <v-text-field
              v-model="form.name"
              placeholder="例如：常設通販、線上預購"
              flat
              hide-details
            ></v-text-field>
            <p class="text-caption text-secondary mt-2 mb-0">
              通販攤位無展覽期效，商品可隨時上架與修改。
            </p>
          </div>

          <div class="mb-6">
            <label class="font-weight-bold text-medium-emphasis d-block mb-2">
              攤位編號
            </label>
            <v-text-field
              v-model="form.booth_number"
              placeholder="例如: A01, Hall 4-B2"
              flat
              hide-details
            ></v-text-field>
          </div>
        </v-card-text>

        <v-divider></v-divider>
        <v-card-actions class="px-8 py-6 bg-surface-light">
          <v-spacer></v-spacer>
          <v-btn
            variant="text"
            class="font-weight-bold px-6 text-medium-emphasis"
            @click="dialog = false"
            :disabled="loading"
          >
            取消
          </v-btn>
          <v-btn
            color="primary"
            class="font-weight-bold px-8 rounded-lg"
            height="44"
            variant="flat"
            :disabled="isPermanent ? !form.name.trim() : !form.exhibition_id"
            :loading="loading"
            @click="saveBooth"
          >
            儲存
          </v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>

    <PosShareLinkDialog
      v-model="shareDialog"
      :booth-id="shareTarget?.id ?? null"
      :booth-name="shareTarget?.name ?? ''"
      :start-date="shareTarget?.startDate ?? null"
    />
  </v-container>
</template>

<script setup lang="ts">
import { useDisplay } from "vuetify";

const { smAndDown: mobile } = useDisplay();
const snackbar = useSnackbar();
const { confirm } = useConfirm();

// 定義介面
interface Exhibition {
  id: number;
  name: string;
  start_date: string;
  end_date: string;
  location: string;
  link?: string;
}

interface BoothWithExhibition {
  id: number;
  exhibition_id: number | null;
  booth_number: string;
  name: string | null; // 通販攤位自帶名稱
  booth_type: "exhibition" | "permanent";
  exhibitions: Exhibition | null; // 通販攤位無展覽，為 null
}

useHead({
  title: "設定參展攤位",
});

const supabase = useDb();
const userStore = useMainStore();

const headers: ReadonlyArray<{
  title: string;
  key: string;
  align?: "start" | "end" | "center";
}> = [
  { title: "展覽資訊", key: "name", align: "start" },
  { title: "日期範圍", key: "dateRange", align: "start" },
  { title: "攤位編號", key: "booth", align: "start" },
  { title: "地點", key: "location", align: "start" },
  { title: "操作", key: "actions", align: "end" },
];

// 狀態管理
const loading = ref(false);
const booths = ref<BoothWithExhibition[]>([]);
const allExhibitions = ref<Exhibition[]>([]);

// POS 一日結帳連結
const shareDialog = ref(false);
const shareTarget = ref<{ id: number; name: string; startDate: string | null } | null>(null);
const openShareLinks = (item: { id: number; name: string | null; raw: BoothWithExhibition }) => {
  shareTarget.value = {
    id: item.id,
    name: item.name ?? "",
    startDate: item.raw.exhibitions?.start_date ?? null,
  };
  shareDialog.value = true;
};

// Dialog 控制
const dialog = ref(false);
const isEdit = ref(false);
const currentBoothId = ref<number | null>(null);

// 表單資料
const form = ref({
  booth_type: "exhibition" as "exhibition" | "permanent",
  exhibition_id: null as number | null,
  booth_number: "",
  name: "", // 通販攤位名稱
});

// 目前 Dialog 是否為通販模式
const isPermanent = computed(() => form.value.booth_type === "permanent");

/** 下拉選項右側的日期：單日顯示一個日期，多日顯示「開始 ~ 結束」 */
const formatExhibitionPeriod = (e: Exhibition): string => {
  const start = formatDate(e.start_date);
  const end = formatDate(e.end_date);
  return start === end ? start : `${start} ~ ${end}`;
};

// 計算出尚未參加過的展覽清單
const availableExhibitions = computed(() => {
  if (isEdit.value) return allExhibitions.value;

  const today = new Date();
  today.setHours(0, 0, 0, 0); // 設定為今天的凌晨，用於純日期比對

  // 1. 取得目前已經參加的展覽 ID 列表
  const joinedIds = booths.value.map((b) => b.exhibition_id);

  // 2. 執行多重過濾
  return allExhibitions.value.filter((e) => {
    // 條件 A：不能是已參加過的
    const notJoined = !joinedIds.includes(e.id);

    // 條件 B：展覽的開始日期必須在「明天」之後 (大於今天)
    const startDate = new Date(e.start_date);
    startDate.setHours(0, 0, 0, 0);
    const isFuture = startDate > today;

    return notJoined && isFuture;
  });
});
const totalExhibitionsCount = computed(() => allExhibitions.value.length);
const myBoothsCount = computed(() => booths.value.length);
const featuredExhibition = computed(() => {
  if (allExhibitions.value.length === 0) return null;

  const now = new Date();
  now.setHours(0, 0, 0, 0);

  // 將展覽分為：進行中、未來
  const ongoing = allExhibitions.value.filter((e) => {
    const start = new Date(e.start_date);
    const end = new Date(e.end_date);
    start.setHours(0, 0, 0, 0);
    end.setHours(0, 0, 0, 0);
    return now >= start && now <= end;
  });

  const upcoming = allExhibitions.value
    .filter((e) => new Date(e.start_date) > now)
    .sort(
      (a, b) =>
        new Date(a.start_date).getTime() - new Date(b.start_date).getTime()
    );

  // 優先取進行中，若無則取最快到的未來展覽
  const target =
    ongoing.length > 0 ? ongoing[0] : upcoming.length > 0 ? upcoming[0] : null;

  if (!target) return null;

  // 計算狀態文字與天數
  const startDate = new Date(target.start_date);
  const endDate = new Date(target.end_date);
  startDate.setHours(0, 0, 0, 0);
  endDate.setHours(0, 0, 0, 0);

  let statusText = "";
  let daysText = "";

  if (now >= startDate && now <= endDate) {
    statusText = "進行中";
    const diffTime = endDate.getTime() - now.getTime();
    const diffDays = Math.ceil(diffTime / (1000 * 60 * 60 * 24));
    daysText = `剩餘 ${diffDays} 天`;
  } else {
    statusText = "即將開始";
    const diffTime = startDate.getTime() - now.getTime();
    const diffDays = Math.ceil(diffTime / (1000 * 60 * 60 * 24));
    daysText = `倒數 ${diffDays} 天`;
  }

  return {
    name: target.name,
    statusText,
    daysText,
    link: target.link || "",
  };
});
const exhibitionsTableItems = computed(() => {
  return booths.value.map((item) => {
    const isPermanentBooth = !item.exhibitions;
    // 通販攤位無展覽、無期效，永不鎖定
    const isEnded = isPermanentBooth
      ? false
      : isExhibitionEnded(item.exhibitions!.end_date);

    return {
      id: item.id,
      name: isPermanentBooth ? item.name : item.exhibitions!.name,
      dateRange: isPermanentBooth
        ? "無期效"
        : `${formatDate(item.exhibitions!.start_date)} ~ ${formatDate(
            item.exhibitions!.end_date
          )}`,
      booth: item.booth_number || "未設定",
      location: isPermanentBooth ? "—（通販）" : item.exhibitions!.location,
      // 根據類型/是否結束動態給予圖示與顏色
      color: isPermanentBooth ? "secondary" : isEnded ? "grey" : "primary",
      icon: isPermanentBooth
        ? "mdi-truck-delivery-outline"
        : isEnded
        ? "mdi-calendar-remove"
        : "mdi-calendar-star",
      // 保留原始資料供操作使用
      raw: item,
      isEnded: isEnded,
    };
  });
});

// 1. 取得資料：讀取該使用者的所有攤位
const fetchMyBooths = async () => {
  loading.value = true;
  try {
    const { data, error } = await supabase.from("Exhibition_Booths").select(
      `
        id,
        exhibition_id,
        booth_number,
        name,
        booth_type,
        exhibitions:exhibition_id ( id, name, start_date, end_date, location )
      `
    );

    if (error) throw error;
    booths.value = data as any;
  } catch (err: any) {
    snackbar.error("讀取攤位失敗: " + err.message);
  } finally {
    loading.value = false;
  }
};

// 2. 取得所有可選展覽 (用於下拉選單)
const fetchAllExhibitions = async () => {
  const { data } = await supabase.from("Exhibitions").select("*");
  if (data) allExhibitions.value = data;
};

// 3. 新增或修改儲存
const saveBooth = async () => {
  // 驗證：通販需填名稱；展覽攤位需選展覽
  if (isPermanent.value) {
    if (!form.value.name.trim()) return snackbar.warning("請輸入通販攤位名稱");
  } else if (!form.value.exhibition_id) {
    return;
  }

  loading.value = true;
  const payload = isPermanent.value
    ? {
        booth_type: "permanent",
        exhibition_id: null,
        name: form.value.name.trim(),
        booth_number: form.value.booth_number,
        owner_id: userStore.profile?.id,
      }
    : {
        booth_type: "exhibition",
        exhibition_id: form.value.exhibition_id,
        name: null,
        booth_number: form.value.booth_number,
        owner_id: userStore.profile?.id,
      };

  try {
    if (isEdit.value && currentBoothId.value) {
      const { error } = await supabase
        .from("Exhibition_Booths")
        .update(payload)
        .eq("id", currentBoothId.value);
      if (error) throw error;
    } else {
      const { error } = await supabase
        .from("Exhibition_Booths")
        .insert(payload);
      if (error) throw error;
    }

    const wasEdit = isEdit.value;
    dialog.value = false;
    await fetchMyBooths(); // 重新整理列表
    resetForm();
    snackbar.success(wasEdit ? "攤位已更新" : "攤位已新增");
  } catch (err: any) {
    snackbar.error("儲存失敗: " + err.message);
  } finally {
    loading.value = false;
  }
};

// 4. 刪除攤位 (強化版)
const deleteBooth = async (id: number) => {
  loading.value = true;

  try {
    // 1. 檢查是否有「銷售紀錄」 (Sales_Records)
    // 邏輯：從 Exhibition_Product_Details 找出屬於這個攤位的所有 Detail ID
    const { data: details, error: detailError } = await supabase
      .from("Exhibition_Product_Details")
      .select("id")
      .eq("booth_id", id);

    if (detailError) throw detailError;

    if (details && details.length > 0) {
      const detailIds = details.map((d) => d.id);

      const { count: salesCount, error: salesError } = await supabase
        .from("Sales_Records")
        .select("*", { count: "exact", head: true })
        .in("detail_id", detailIds);

      if (salesError) throw salesError;

      // 如果已有銷售，絕對禁止刪除
      if (salesCount && salesCount > 0) {
        snackbar.error(
          `無法刪除：此攤位已有 ${salesCount} 筆銷售紀錄。為了保留歷史帳務資料，請勿刪除。若不慎設錯，建議將攤位號碼改為「作廢」或聯絡管理員。`
        );
        return;
      }
    }

    // 2. 檢查是否為「進行中」的活動（通販攤位無展覽，跳過此檢查）
    const targetBooth = booths.value.find((b) => b.id === id);
    if (targetBooth && targetBooth.exhibitions) {
      const now = new Date();
      const startDate = new Date(targetBooth.exhibitions.start_date);
      const endDate = new Date(targetBooth.exhibitions.end_date);

      // 如果現在時間在展覽期間內
      if (now >= startDate && now <= endDate) {
        if (
          !(await confirm({
            title: "活動進行中",
            message:
              "警告：此展覽活動正在進行中！刪除攤位將導致 POS 系統無法運作。確定要繼續嗎？",
            confirmText: "仍要刪除",
            confirmColor: "error",
          }))
        ) {
          return;
        }
      }
    }

    // 3. 執行刪除
    if (
      !(await confirm({
        title: "刪除參展紀錄",
        message:
          "確定要刪除此參展紀錄嗎？這也會同時移除該攤位下所有的商品配置（但不會刪除商品本體）。",
        confirmText: "刪除",
        confirmColor: "error",
      }))
    )
      return;

    const { error: deleteError } = await supabase
      .from("Exhibition_Booths")
      .delete()
      .eq("id", id);

    if (deleteError) throw deleteError;

    // 重新整理列表
    await fetchMyBooths();
    snackbar.success("攤位已刪除");
  } catch (err: any) {
    console.error("刪除檢查失敗:", err);
    snackbar.error("刪除失敗: " + err.message);
  } finally {
    loading.value = false;
  }
};

// 開啟新增視窗（指定類型：展覽攤位 / 通販攤位）
const openCreate = (type: "exhibition" | "permanent") => {
  resetForm();
  form.value.booth_type = type;
  isEdit.value = false;
  dialog.value = true;
};

// 開啟編輯視窗
const openEdit = (item: BoothWithExhibition) => {
  isEdit.value = true;
  currentBoothId.value = item.id;
  form.value = {
    booth_type: item.booth_type || (item.exhibition_id ? "exhibition" : "permanent"),
    exhibition_id: item.exhibition_id,
    booth_number: item.booth_number,
    name: item.name || "",
  };
  dialog.value = true;
};

const resetForm = () => {
  isEdit.value = false;
  currentBoothId.value = null;
  form.value = {
    booth_type: "exhibition",
    exhibition_id: null,
    booth_number: "",
    name: "",
  };
};

// formatDate / isExhibitionEnded 已抽至 utils/（Nuxt 自動 import）

watch(dialog, (val) => {
  // 當 val 為 false 時（代表視窗關閉）
  if (!val) {
    resetForm();
  }
});

onMounted(() => {
  fetchMyBooths();
  fetchAllExhibitions();
});
</script>
