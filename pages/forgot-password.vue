<template>
  <div class="outer-box">
    <div class="mb-4 text-center">
      <h1 class="text-display-small text-indigo-darken-1 mb-2">展場POS系統</h1>
      <p class="text-title-small text-grey-darken-1">重設密碼</p>
    </div>
    <v-card class="rounded-lg overflow-hidden">
      <v-card-title class="text-center py-8 bg-primary elevation-3">
        忘記密碼
      </v-card-title>
      <v-card-text class="bg-white px-10 py-6">
        <!-- 完成：顯示新的復原碼 -->
        <template v-if="newRecoveryCode">
          <v-alert type="success" variant="tonal" class="mb-4">
            密碼已更新，所有裝置的登入狀態已登出。舊的復原碼已失效，以下是新的復原碼。
          </v-alert>
          <RecoveryCodeCard v-model:saved="codeSaved" :code="newRecoveryCode" />
          <v-btn
            :disabled="!codeSaved"
            block
            class="font-bold rounded-xl text-white"
            color="primary"
            size="x-large"
            to="/login"
          >
            前往登入
          </v-btn>
        </template>

        <template v-else>
          <p class="text-body-2 text-grey-darken-1 mb-6">
            請輸入註冊信箱與「復原碼」來設定新密碼。復原碼於註冊時或會員資料頁產生；
            若從未設定過復原碼，請聯絡管理員協助重設。
          </p>
          <v-form ref="form" v-model="valid" lazy-validation>
            <div class="mb-4">
              <label class="d-block mb-2 ml-1"> 信箱 (Email) </label>
              <v-text-field
                v-model="email"
                type="email"
                :rules="emailRules"
                required
                autocomplete="username"
                bg-color="#e5e2e1"
                class="rounded-b-0"
                density="comfortable"
                hide-details="auto"
                placeholder="example@domain.com"
                prepend-inner-icon="mdi-account"
                rounded="t-lg"
                variant="filled"
              ></v-text-field>
            </div>
            <div class="mb-4">
              <label class="d-block mb-2 ml-1"> 復原碼 </label>
              <v-text-field
                v-model="recoveryCode"
                :rules="codeRules"
                required
                autocomplete="off"
                bg-color="#e5e2e1"
                class="rounded-b-0"
                density="comfortable"
                hide-details="auto"
                placeholder="XXXX-XXXX-XXXX"
                prepend-inner-icon="mdi-key-variant"
                rounded="t-lg"
                variant="filled"
              ></v-text-field>
            </div>
            <div class="mb-4">
              <label class="d-block mb-2 ml-1"> 新密碼 </label>
              <v-text-field
                v-model="password"
                :rules="passwordRules"
                required
                type="password"
                autocomplete="new-password"
                bg-color="#e5e2e1"
                class="rounded-b-0"
                density="comfortable"
                hide-details="auto"
                placeholder="至少 6 碼"
                prepend-inner-icon="mdi-lock"
                rounded="t-lg"
                variant="filled"
              ></v-text-field>
            </div>
            <div class="mb-6">
              <label class="d-block mb-2 ml-1"> 確認新密碼 </label>
              <v-text-field
                v-model="confirmPassword"
                :rules="confirmRules"
                required
                type="password"
                autocomplete="new-password"
                @keyup.enter="handleReset"
                bg-color="#e5e2e1"
                class="rounded-b-0"
                density="comfortable"
                hide-details="auto"
                placeholder="再次輸入新密碼"
                prepend-inner-icon="mdi-lock-check"
                rounded="t-lg"
                variant="filled"
              ></v-text-field>
            </div>
            <v-alert v-if="errorMsg" type="error" variant="tonal" class="my-3">
              {{ errorMsg }}
            </v-alert>
            <v-btn
              @click="handleReset"
              :disabled="!valid"
              :loading="loading"
              block
              class="font-bold rounded-xl text-white"
              color="primary"
              elevation="4"
              size="x-large"
            >
              重設密碼
            </v-btn>
          </v-form>
        </template>

        <div class="mt-8">
          <v-btn
            prepend-icon="mdi-arrow-left"
            class="font-semibold text-sm lowercase"
            color="primary"
            variant="text"
            to="/login"
          >
            返回登入
          </v-btn>
        </div>
      </v-card-text>
    </v-card>
  </div>
</template>

<script setup lang="ts">
import type { VForm } from "vuetify/components";

definePageMeta({
  layout: "clear",
});

useHead({
  title: "忘記密碼",
});

const supabase = useDb();

const form = ref<VForm | null>(null);
const valid = ref<boolean>(true);
const loading = ref<boolean>(false);

const email = ref<string>("");
const recoveryCode = ref<string>("");
const password = ref<string>("");
const confirmPassword = ref<string>("");
const errorMsg = ref<string | null>(null);

const newRecoveryCode = ref<string | null>(null);
const codeSaved = ref(false);

const emailRules: ((v: string) => boolean | string)[] = [
  (v) => !!v || "E-mail 是必填項",
  (v) => /.+@.+\..+/.test(v) || "E-mail 格式不正確",
];
const codeRules: ((v: string) => boolean | string)[] = [
  (v) => !!v || "請輸入復原碼",
  (v) =>
    v.replace(/[^A-Za-z0-9]/g, "").length === 12 || "復原碼為 12 碼英數字",
];
const passwordRules: ((v: string) => boolean | string)[] = [
  (v) => !!v || "請輸入新密碼",
  (v) => (v && v.length >= 6) || "密碼至少需 6 碼",
];
const confirmRules: ((v: string) => boolean | string)[] = [
  (v) => !!v || "請再次輸入密碼",
  (v) => v === password.value || "兩次輸入的密碼不一致",
];

type ResetResult = {
  ok: boolean;
  reason?: "invalid" | "locked" | "weak_password";
  recovery_code?: string;
};

const REASON_MESSAGES: Record<string, string> = {
  invalid: "信箱或復原碼不正確。",
  locked: "錯誤次數過多，請 15 分鐘後再試。",
  weak_password: "新密碼至少需 6 碼。",
};

const handleReset = async (): Promise<void> => {
  errorMsg.value = null;
  if (!form.value) return;

  const { valid: formValid } = await form.value.validate();
  if (!formValid) return;

  loading.value = true;
  try {
    const { data, error } = await supabase.rpc(
      "reset_password_with_recovery_code",
      {
        p_email: email.value.trim(),
        p_recovery_code: recoveryCode.value,
        p_new_password: password.value,
      }
    );
    if (error) throw error;

    const result = data as ResetResult | null;
    if (!result?.ok || !result.recovery_code) {
      errorMsg.value =
        REASON_MESSAGES[result?.reason ?? ""] ?? "重設失敗，請稍後再試。";
      return;
    }

    password.value = "";
    confirmPassword.value = "";
    recoveryCode.value = "";
    newRecoveryCode.value = result.recovery_code;
  } catch {
    errorMsg.value = "重設失敗，請稍後再試。";
  } finally {
    loading.value = false;
  }
};

onMounted(async () => {
  // 非登入狀態頁面，清除任何殘留 session
  await supabase.auth.signOut();
});
</script>

<style scoped>
.outer-box {
  margin: 0 auto;
  max-width: 480px;
  width: 100%;
}
</style>
