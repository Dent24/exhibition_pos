import { defineStore } from 'pinia'
import persistedState from 'pinia-plugin-persistedstate'

// 定義資料庫中 Users 表的結構
interface UserProfile {
  id: number
  nickname: string
  is_owner: boolean
  is_seller: boolean
  is_admin?: boolean
}

export const useMainStore = defineStore('main', {
  state: () => ({
    profile: null as UserProfile | null,
    loading: false
  }),
  
  actions: {
    // 設定使用者資料
    setProfile(data: UserProfile | null) {
      this.profile = data
    },

    // 登出時清空資料
    clearProfile() {
      this.profile = null
    },

    // 從資料庫同步最新的使用者資料
    async fetchProfile() {
      const supabase = useDb()
      const { data: { session } } = await supabase.auth.getSession();

      // 未登入時不查詢（避免以 undefined 查 Users 造成錯誤）
      if (!session?.user) {
        this.profile = null
        return
      }

      this.loading = true
      try {
        const [{ data, error }, adminResult] = await Promise.all([
          supabase
            .from('Users')
            .select("id, nickname, is_owner, is_seller")
            .eq("Uid", session.user.id)
            .single(),
          // 用 RPC 而非直接選 is_admin 欄位：007 尚未執行時只會回 404，
          // 不會因欄位不存在回 400 而觸發自動登出
          supabase.rpc('is_admin'),
        ])

        if (error) throw error
        this.profile = { ...data, is_admin: adminResult.data === true } as UserProfile
      } catch (err) {
        console.error('Fetch profile error:', err)
      } finally {
        this.loading = false
      }
    }
  },

  getters: {
    isLoggedIn: (state) => !!state.profile,
    // 快速判斷權限的 Getter
    canManageBooth: (state) => state.profile?.is_owner || false,
    canSellProduct: (state) => state.profile?.is_seller || false,
    isAdmin: (state) => state.profile?.is_admin || false
  },

  persist: {
    key: USER_STORE_KEY, // 自定義儲存的 Key 名稱（見 utils/constants.ts）
    storage: persistedState.localStorage, // 儲存在 localStorage
    pick: ['profile'] // 只持久化 profile，loading 不需要存（v4 起選項名稱為 pick）
  }
})