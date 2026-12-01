<template>
  <v-container>
    <v-row align="end" class="mb-6 mb-md-10">
      <v-col>
        <p
          class="font-weight-black text-black mb-2"
          :class="mobile ? 'text-h5' : 'text-display-medium'"
        >
          會員資料
        </p>
        <p class="text-grey-darken-1 mb-0">查看您的帳號資訊並調整暱稱與身分。</p>
      </v-col>
    </v-row>

    <v-row>
      <!-- 帳號資訊（唯讀） -->
      <v-col cols="12" md="5">
        <v-card class="pa-6 rounded-xl h-100" :loading="mainStore.loading">
          <div class="d-flex align-center mb-6">
            <v-avatar color="blue-lighten-4" size="64" class="mr-4">
              <v-icon color="primary" size="36">mdi-account-circle</v-icon>
            </v-avatar>
            <div>
              <div class="text-h6 font-weight-black">
                {{ mainStore.profile?.nickname || "—" }}
              </div>
              <div class="text-body-2 text-grey-darken-1">
                會員編號：{{ mainStore.profile?.id ?? "—" }}
              </div>
            </div>
          </div>

          <v-divider class="mb-4" />

          <div class="mb-4">
            <div class="text-caption text-grey-darken-1 mb-1">登入信箱</div>
            <div class="font-weight-medium">{{ user?.email || "—" }}</div>
          </div>

          <div>
            <div class="text-caption text-grey-darken-1 mb-2">目前身分</div>
            <div class="d-flex ga-2 flex-wrap">
              <v-chip
                v-if="mainStore.profile?.is_owner"
                color="primary"
                size="small"
                variant="flat"
                prepend-icon="mdi-store"
              >
                攤主
              </v-chip>
              <v-chip
                v-if="mainStore.profile?.is_seller"
                color="deep-purple"
                size="small"
                variant="flat"
                prepend-icon="mdi-tag"
              >
                賣家
              </v-chip>
              <span
                v-if="!mainStore.profile?.is_owner && !mainStore.profile?.is_seller"
                class="text-grey"
              >
                尚未設定身分
              </span>
            </div>
          </div>
        </v-card>
      </v-col>

      <!-- 編輯表單 -->
      <v-col cols="12" md="7">
        <v-card class="rounded-xl" :class="mobile ? 'pa-5' : 'pa-8'">
          <h3 class="font-weight-black text-grey-darken-4 mb-6">編輯資料</h3>

          <div class="mb-6">
            <label class="font-weight-bold text-grey-darken-2 d-block mb-2">
              暱稱
            </label>
            <v-text-field
              v-model="form.nickname"
              placeholder="請輸入暱稱"
              variant="filled"
              flat
              hide-details
              bg-color="grey-lighten-4"
              rounded="t-lg"
            ></v-text-field>
          </div>

          <div class="mb-2">
            <label class="font-weight-bold text-grey-darken-2 d-block mb-2">
              身分設定
            </label>
            <v-switch
              v-model="form.is_owner"
              color="primary"
              label="我是攤主"
              hide-details
              inset
            ></v-switch>
            <v-switch
              v-model="form.is_seller"
              color="deep-purple"
              label="我是賣家"
              hide-details
              inset
            ></v-switch>
          </div>

          <v-alert
            v-if="message"
            :type="messageType"
            variant="tonal"
            class="my-4"
            density="comfortable"
          >
            {{ message }}
          </v-alert>

          <v-divider class="my-4" />

          <div class="d-flex justify-end">
            <v-btn
              color="primary"
              class="font-weight-bold px-8 rounded-lg"
              height="44"
              variant="flat"
              :disabled="!isChanged || !form.nickname.trim()"
              :loading="saving"
              @click="save"
            >
              儲存變更
            </v-btn>
          </div>
        </v-card>
      </v-col>
    </v-row>

    <!-- 復原碼（忘記密碼時使用） -->
    <v-row>
      <v-col cols="12">
        <v-card class="rounded-xl" :class="mobile ? 'pa-5' : 'pa-8'">
          <h3 class="font-weight-black text-grey-darken-4 mb-2">密碼復原碼</h3>
          <p class="text-body-2 text-grey-darken-1 mb-4">
            忘記密碼時，需要「信箱 + 復原碼」才能自行重設密碼。產生新的復原碼後，舊的會立即失效。
          </p>

          <template v-if="newRecoveryCode">
            <RecoveryCodeCard v-model:saved="codeSaved" :code="newRecoveryCode" />
            <div class="d-flex justify-end">
              <v-btn
                :disabled="!codeSaved"
                color="primary"
                class="font-weight-bold px-8 rounded-lg"
                height="44"
                variant="flat"
                @click="newRecoveryCode = null"
              >
                完成
              </v-btn>
            </div>
          </template>

          <template v-else>
            <v-alert
              v-if="recoveryStatusLoaded"
              :type="recoveryCreatedAt ? 'success' : 'warning'"
              variant="tonal"
              density="comfortable"
              class="mb-4"
            >
              <template v-if="recoveryCreatedAt">
                已設定復原碼（產生於 {{ formatDateTimeFull(recoveryCreatedAt) }}）
              </template>
              <template v-else>
                尚未設定復原碼，忘記密碼時將無法自行重設，建議立即產生。
              </template>
            </v-alert>

            <label class="font-weight-bold text-grey-darken-2 d-block mb-2">
              請輸入目前密碼以確認身分
            </label>
            <v-text-field
              v-model="currentPassword"
              type="password"
              autocomplete="current-password"
              placeholder="目前密碼"
              variant="filled"
              flat
              hide-details
              bg-color="grey-lighten-4"
              rounded="t-lg"
              class="mb-4"
              @keyup.enter="generateRecoveryCode"
            ></v-text-field>

            <v-alert
              v-if="recoveryError"
              type="error"
              variant="tonal"
              density="comfortable"
              class="mb-4"
            >
              {{ recoveryError }}
            </v-alert>

            <div class="d-flex justify-end">
              <v-btn
                color="primary"
                class="font-weight-bold px-8 rounded-lg"
                height="44"
                variant="flat"
                prepend-icon="mdi-key-variant"
                :disabled="!currentPassword"
                :loading="generating"
                @click="generateRecoveryCode"
              >
                {{ recoveryCreatedAt ? "重新產生復原碼" : "產生復原碼" }}
              </v-btn>
            </div>
          </template>
        </v-card>
      </v-col>
    </v-row>
  </v-container>
</template>

<script setup lang="ts">
import { useDisplay } from "vuetify";

useHead({
  title: "會員資料",
});

const { smAndDown: mobile } = useDisplay();
const supabase = useDb();
const user = useSupabaseUser();
const mainStore = useMainStore();

const saving = ref(false);
const message = ref("");
const messageType = ref<"success" | "error">("success");

const form = ref({
  nickname: "",
  is_owner: false,
  is_seller: false,
});

// 從 store 帶入目前資料
const syncFromProfile = () => {
  const p = mainStore.profile;
  if (!p) return;
  form.value = {
    nickname: p.nickname ?? "",
    is_owner: !!p.is_owner,
    is_seller: !!p.is_seller,
  };
};

// 是否有變更（避免無意義的儲存）
const isChanged = computed(() => {
  const p = mainStore.profile;
  if (!p) return false;
  return (
    form.value.nickname !== (p.nickname ?? "") ||
    form.value.is_owner !== !!p.is_owner ||
    form.value.is_seller !== !!p.is_seller
  );
});

const save = async () => {
  if (!mainStore.profile?.id) return;
  saving.value = true;
  message.value = "";
  try {
    const { error } = await supabase
      .from("Users")
      .update({
        nickname: form.value.nickname.trim(),
        is_owner: form.value.is_owner,
        is_seller: form.value.is_seller,
      })
      .eq("id", mainStore.profile.id);

    if (error) throw error;

    // 重新同步 store，連動側邊選單的攤主/賣家區塊
    await mainStore.fetchProfile();
    syncFromProfile();
    messageType.value = "success";
    message.value = "資料已更新。";
  } catch (err: any) {
    messageType.value = "error";
    message.value = "更新失敗：" + (err.message || "未知錯誤");
  } finally {
    saving.value = false;
  }
};

// ---------- 復原碼 ----------
const confirm = useConfirm();
const recoveryCreatedAt = ref<string | null>(null);
const recoveryStatusLoaded = ref(false);
const currentPassword = ref("");
const generating = ref(false);
const recoveryError = ref("");
const newRecoveryCode = ref<string | null>(null);
const codeSaved = ref(false);

const loadRecoveryStatus = async () => {
  const { data, error } = await supabase.rpc("get_recovery_code_status");
  if (!error) {
    recoveryCreatedAt.value = (data as string | null) ?? null;
    recoveryStatusLoaded.value = true;
  }
};

const generateRecoveryCode = async () => {
  if (!currentPassword.value || generating.value) return;
  recoveryError.value = "";

  if (recoveryCreatedAt.value) {
    const ok = await confirm.confirm({
      title: "重新產生復原碼",
      message: "產生新的復原碼後，舊的復原碼會立即失效。確定要繼續嗎？",
      confirmText: "產生",
    });
    if (!ok) return;
  }

  generating.value = true;
  try {
    const { data, error } = await supabase.rpc("generate_recovery_code", {
      p_current_password: currentPassword.value,
    });
    if (error) throw error;

    const result = data as { ok: boolean; reason?: string; recovery_code?: string } | null;
    if (!result?.ok || !result.recovery_code) {
      recoveryError.value =
        result?.reason === "wrong_password" ? "目前密碼不正確。" : "產生失敗，請稍後再試。";
      return;
    }

    currentPassword.value = "";
    codeSaved.value = false;
    newRecoveryCode.value = result.recovery_code;
    await loadRecoveryStatus();
  } catch {
    recoveryError.value = "產生失敗，請稍後再試。";
  } finally {
    generating.value = false;
  }
};

onMounted(async () => {
  // profile 可能尚未載入（重新整理時），確保有資料
  if (!mainStore.profile) await mainStore.fetchProfile();
  syncFromProfile();
  loadRecoveryStatus();
});

// profile 載入完成後同步表單
watch(() => mainStore.profile, syncFromProfile);
</script>
