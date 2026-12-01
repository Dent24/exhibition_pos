<template>
  <v-container>
    <v-row align="end" class="mb-6">
      <v-col cols="12" md="">
        <p
          class="font-weight-black text-high-emphasis mb-2"
          :class="mobile ? 'text-h5' : 'text-display-medium'"
        >
          使用者管理
        </p>
        <p class="text-medium-emphasis mb-0">
          調整角色，或幫忘記密碼的使用者換發復原碼。
        </p>
      </v-col>
      <v-col cols="12" md="4">
        <v-text-field
          v-model="search"
          prepend-inner-icon="mdi-magnify"
          placeholder="搜尋暱稱或信箱"
          variant="outlined"
          density="comfortable"
          hide-details
          clearable
        />
      </v-col>
    </v-row>

    <v-card class="rounded-xl" border elevation="0">
      <v-data-table
        :headers="headers"
        :items="users"
        :loading="loading"
        :mobile="mobile"
        :search="search"
        :custom-filter="filterUser"
        item-value="id"
        no-data-text="沒有使用者"
        :items-per-page="25"
      >
        <template #item.nickname="{ item }">
          <div class="font-weight-bold">
            {{ item.nickname }}
            <v-chip
              v-if="item.id === mainStore.profile?.id"
              size="x-small"
              class="ml-1"
              >你</v-chip
            >
          </div>
          <div class="text-caption text-medium-emphasis">{{ item.email }}</div>
        </template>
        <template #item.is_owner="{ item }">
          <v-switch
            :model-value="item.is_owner"
            color="primary"
            density="compact"
            hide-details
            inset
            :disabled="busyId === item.id"
            @update:model-value="(v) => updateRole(item, 'is_owner', !!v)"
          />
        </template>
        <template #item.is_seller="{ item }">
          <v-switch
            :model-value="item.is_seller"
            color="primary"
            density="compact"
            hide-details
            inset
            :disabled="busyId === item.id"
            @update:model-value="(v) => updateRole(item, 'is_seller', !!v)"
          />
        </template>
        <template #item.is_admin="{ item }">
          <v-switch
            :model-value="item.is_admin"
            color="secondary"
            density="compact"
            hide-details
            inset
            :disabled="busyId === item.id || item.id === mainStore.profile?.id"
            @update:model-value="(v) => updateRole(item, 'is_admin', !!v)"
          />
        </template>
        <template #item.last_sign_in_at="{ item }">
          <span class="text-body-2">
            {{ formatDateTimeFull(item.last_sign_in_at) || "—" }}
          </span>
        </template>
        <template #item.recovery="{ item }">
          <v-chip
            v-if="item.locked_until"
            size="small"
            color="error"
            variant="tonal"
          >
            鎖定至 {{ formatDateTime(item.locked_until) }}
          </v-chip>
          <v-chip
            v-else-if="item.recovery_code_at"
            size="small"
            color="success"
            variant="tonal"
          >
            已設定
          </v-chip>
          <v-chip v-else size="small" color="grey" variant="tonal">
            未設定
          </v-chip>
        </template>
        <template #item.actions="{ item }">
          <v-btn
            size="small"
            variant="tonal"
            color="primary"
            prepend-icon="mdi-key-change"
            :disabled="!item.email || busyId === item.id"
            @click="issueRecoveryCode(item)"
          >
            換發復原碼
          </v-btn>
        </template>
      </v-data-table>
    </v-card>

    <v-dialog v-model="codeDialog" max-width="480" persistent>
      <v-card class="rounded-xl">
        <v-card-title class="pa-6 pb-2">
          {{ codeFor?.nickname }} 的新復原碼
        </v-card-title>
        <v-card-text class="px-6">
          <p class="text-body-2 text-medium-emphasis mb-4">
            請把這組復原碼私下交給 {{ codeFor?.email }} 本人。對方到登入頁的「忘記密碼」，
            輸入信箱與這組復原碼即可設定新密碼。舊的復原碼已失效。
          </p>
          <RecoveryCodeCard v-if="issuedCode" v-model:saved="codeSaved" :code="issuedCode" />
        </v-card-text>
        <v-card-actions class="pa-6 pt-0">
          <v-spacer />
          <v-btn
            color="primary"
            variant="flat"
            :disabled="!codeSaved"
            @click="closeCodeDialog"
          >
            完成
          </v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>
  </v-container>
</template>

<script setup lang="ts">
import { useDisplay } from "vuetify";
import type { Database } from "~/types/database";

useHead({ title: "使用者管理" });

type AdminUser =
  Database["public"]["Functions"]["admin_list_users"]["Returns"][number];
type RoleKey = "is_owner" | "is_seller" | "is_admin";

const supabase = useDb();
const mainStore = useMainStore();
const snackbar = useSnackbar();
const { confirm } = useConfirm();
const { smAndDown: mobile } = useDisplay();

const users = ref<AdminUser[]>([]);
const loading = ref(false);
const search = ref("");
const busyId = ref<number | null>(null);

const headers = [
  { title: "使用者", key: "nickname" },
  { title: "攤主", key: "is_owner", sortable: false },
  { title: "賣家", key: "is_seller", sortable: false },
  { title: "管理員", key: "is_admin", sortable: false },
  { title: "最後登入", key: "last_sign_in_at" },
  { title: "復原碼", key: "recovery", sortable: false },
  { title: "", key: "actions", sortable: false, align: "end" as const },
];

const ROLE_LABELS: Record<RoleKey, string> = {
  is_owner: "攤主",
  is_seller: "賣家",
  is_admin: "管理員",
};

const filterUser = (_value: unknown, query: string, item?: { raw: AdminUser }) => {
  const q = query.trim().toLowerCase();
  if (!q || !item) return true;
  return [item.raw.nickname, item.raw.email].some((s) =>
    s?.toLowerCase().includes(q)
  );
};

const fetchUsers = async () => {
  loading.value = true;
  const { data, error } = await supabase.rpc("admin_list_users");
  loading.value = false;
  if (error) {
    snackbar.error(`載入使用者失敗：${error.message}`);
    return;
  }
  users.value = data ?? [];
};

const updateRole = async (user: AdminUser, key: RoleKey, value: boolean) => {
  if (key === "is_admin") {
    const ok = await confirm({
      title: value ? "設為管理員" : "移除管理員",
      message: value
        ? `「${user.nickname}」將可以管理所有展覽與使用者，確定嗎？`
        : `確定要移除「${user.nickname}」的管理員權限嗎？`,
      confirmColor: value ? "deep-purple" : "error",
    });
    if (!ok) return;
  }

  const next = { ...user, [key]: value };
  busyId.value = user.id;
  const { error } = await supabase.rpc("admin_update_user_roles", {
    p_user_id: user.id,
    p_is_owner: next.is_owner,
    p_is_seller: next.is_seller,
    p_is_admin: next.is_admin,
  });
  busyId.value = null;

  if (error) {
    snackbar.error(`更新失敗：${error.message}`);
    return;
  }
  user[key] = value;
  snackbar.success(`已${value ? "開啟" : "關閉"}「${user.nickname}」的${ROLE_LABELS[key]}身分`);

  // 改到自己的角色時同步側邊選單
  if (user.id === mainStore.profile?.id) mainStore.fetchProfile();
};

// ---------- 換發復原碼 ----------
const codeDialog = ref(false);
const codeFor = ref<AdminUser | null>(null);
const issuedCode = ref<string | null>(null);
const codeSaved = ref(false);

const issueRecoveryCode = async (user: AdminUser) => {
  const ok = await confirm({
    title: "換發復原碼",
    message: `「${user.nickname}」目前的復原碼會立即失效，錯誤鎖定也會解除。確定要換發嗎？`,
  });
  if (!ok) return;

  busyId.value = user.id;
  const { data, error } = await supabase.rpc("admin_issue_recovery_code", {
    p_user_id: user.id,
  });
  busyId.value = null;

  if (error || !data) {
    snackbar.error(`換發失敗：${error?.message ?? "未取得復原碼"}`);
    return;
  }
  codeFor.value = user;
  issuedCode.value = data;
  codeSaved.value = false;
  codeDialog.value = true;
};

const closeCodeDialog = () => {
  codeDialog.value = false;
  issuedCode.value = null;
  fetchUsers();
};

onMounted(fetchUsers);
</script>
