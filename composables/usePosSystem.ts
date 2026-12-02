export interface QueuedCheckout {
  localId: string
  boothId: number
  items: { detail_id: number; quantity: number; name?: string }[]
  method: string
  phone: string
  queuedAt: number
  /** 透過一日結帳連結建立的交易：上傳時改用 pos_link_checkout */
  linkToken?: string
}

/** 被伺服器拒絕、無法自動重送的結帳 */
export interface RejectedCheckout extends QueuedCheckout {
  reason: string
  rejectedAt: number
}

/** POS 攤位選項 */
export interface PosBooth {
  id: number
  exhibition_name: string
}

interface InventoryProduct {
  id: number
  name: string
  total_inventory: number | null
}

/** 攤位上架項目（單品或組合包），對應 fetchProducts 的查詢結果 */
export interface PosProduct {
  id: number
  event_price: number
  is_paid: boolean | null
  bundle_id: number | null
  product: InventoryProduct | null
  bundle: { id: number; name: string; items: { product: InventoryProduct | null }[] } | null
  computed_inventory: number
  display_name: string
}

export interface CartItem extends PosProduct {
  quantity: number
}

type RawPosProduct = Omit<PosProduct, 'computed_inventory' | 'display_name'>

// 伺服器明確拒絕的錯誤碼（見 supabase/migrations/006）：重送也不會成功，不可卡住佇列
const PERMANENT_ERROR_CODES = new Set(['PT403', 'PT422'])

const loadFromStorage = <T>(key: string): T[] => {
  try {
    const stored = localStorage.getItem(key)
    const parsed = stored ? JSON.parse(stored) : []
    return Array.isArray(parsed) ? parsed : []
  } catch {
    return []
  }
}

// ANONYMOUS_PHONE / QUEUE_STORAGE_KEY / REJECTED_QUEUE_STORAGE_KEY 見 utils/constants.ts（Nuxt 自動 import）

/** 一日結帳連結的資訊（pos_link_session 回傳） */
export interface PosLinkInfo {
  boothName: string
  validDate: string
}

export const usePosSystem = (options: { linkToken?: string } = {}) => {
  const linkToken = options.linkToken || undefined;
  const isLinkMode = !!linkToken;
  const supabase = useDb();
  const userStore = useMainStore();
  const snackbar = useSnackbar();

  const booths = ref<PosBooth[]>([]);
  const selectedBooth = ref<number | null>(null);
  const products = ref<PosProduct[]>([]);
  const cart = ref<CartItem[]>([]);
  const loading = ref(false);

  const checkoutForm = ref({ phone: '' });

  const lastOrder = ref<{ token: string | null; number: string; isQueued: boolean; localId: string } | null>(null);

  const checkoutQueue = ref<QueuedCheckout[]>([]);
  const isSyncing = ref(false);
  const pendingCount = computed(() => checkoutQueue.value.length);

  const rejectedCheckouts = ref<RejectedCheckout[]>([]);

  // 連結模式：攤位資訊與連結失效訊息
  const linkInfo = ref<PosLinkInfo | null>(null);
  const linkError = ref<string | null>(null);

  const saveQueue = () => {
    localStorage.setItem(QUEUE_STORAGE_KEY, JSON.stringify(checkoutQueue.value));
  };

  const saveRejected = () => {
    localStorage.setItem(REJECTED_QUEUE_STORAGE_KEY, JSON.stringify(rejectedCheckouts.value));
  };

  /** 使用者已人工處理（例如到銷售紀錄補登）後，移除被拒絕的結帳 */
  const dismissRejected = (localId: string) => {
    rejectedCheckouts.value = rejectedCheckouts.value.filter((r) => r.localId !== localId);
    saveRejected();
  };

  // 輔助函式：計算組合包內的最少庫存
  const getInventory = (item: RawPosProduct): number => {
    if (item.bundle_id) {
      if (!item.bundle?.items?.length) return 0;
      return Math.min(...item.bundle.items.map((i) => i.product?.total_inventory || 0));
    }
    return item.product?.total_inventory || 0;
  };

  // 輔助函式：取得顯示名稱
  const getDisplayName = (item: RawPosProduct): string => {
    return (item.bundle_id ? item.bundle?.name : item.product?.name) ?? '';
  };

  const totalAmount = computed(() =>
    cart.value.reduce((s, c) => s + c.event_price * c.quantity, 0)
  );

  const toPosProducts = (rows: RawPosProduct[]): PosProduct[] =>
    rows.map((item) => ({
      ...item,
      computed_inventory: getInventory(item),
      display_name: getDisplayName(item),
    }));

  // 連結模式：攤位與商品都由 pos_link_session 取得（免登入，伺服器端驗證連結）
  const fetchLinkSession = async () => {
    loading.value = true;
    try {
      const { data, error } = await supabase.rpc('pos_link_session', { p_token: linkToken! });
      if (error) {
        linkError.value =
          error.code === 'PT403' ? error.message : '無法載入結帳資料，請檢查網路後重新整理。';
        return;
      }
      const session = data as {
        booth_id: number
        booth_name: string
        valid_date: string
        products: RawPosProduct[]
      };
      linkError.value = null;
      linkInfo.value = { boothName: session.booth_name, validDate: session.valid_date };
      booths.value = [{ id: session.booth_id, exhibition_name: session.booth_name }];
      selectedBooth.value = session.booth_id;
      products.value = toPosProducts(session.products ?? []);
    } finally {
      loading.value = false;
    }
  };

  const fetchProducts = async () => {
    if (isLinkMode) return fetchLinkSession();
    if (!selectedBooth.value) {
      products.value = [];
      return;
    }

    loading.value = true;
    try {
      const { data, error } = await supabase
        .from('Exhibition_Product_Details')
        .select(`
          id,
          event_price,
          is_paid,
          bundle_id,
          product:product_id (
            id, name, total_inventory,
            permissions:Product_Permissions!inner ( enable, owner_id )
          ),
          bundle:bundle_id (
            id, name,
            items:Bundle_Items (
              product:product_id ( id, name, total_inventory )
            )
          )
        `)
        .eq('booth_id', selectedBooth.value)
        .or('product_id.not.is.null, bundle_id.not.is.null');

      if (error) throw error;

      products.value = ((data || []) as unknown as RawPosProduct[]).map((item) => ({
        ...item,
        computed_inventory: getInventory(item),
        display_name: getDisplayName(item),
      }));
    } catch (err) {
      console.error('POS 商品載入失敗:', err);
      products.value = [];
    } finally {
      loading.value = false;
    }
  };

  const init = async () => {
    if (isLinkMode) return fetchLinkSession();
    if (!userStore.profile?.id) return;

    const { data, error } = await supabase
      .from('Exhibition_Booths')
      .select('id, booth_number, name, booth_type, exhibitions:exhibition_id (name)')
      .eq('owner_id', userStore.profile.id);

    if (!error) {
      booths.value =
        data?.map((b) => ({
          id: b.id,
          // 通販攤位無展覽，改用攤位自帶名稱顯示
          exhibition_name: b.exhibitions
            ? `${b.exhibitions.name} (${b.booth_number})`
            : `${b.name}（通販）`,
        })) || [];
    }
  };

  // 連結模式固定單一攤位，不需要切換攤位時重新載入
  if (!isLinkMode) watch(selectedBooth, fetchProducts);

  const addToCart = (item: PosProduct) => {
    if (item.is_paid) return snackbar.warning('此項目已結清！');

    const currentInventory = item.computed_inventory;
    const exist = cart.value.find((c) => c.id === item.id);

    if (exist) {
      if (exist.quantity >= currentInventory) return snackbar.warning('已達庫存上限！');
      exist.quantity++;
    } else {
      if (currentInventory <= 0) return snackbar.warning('已無庫存！');
      cart.value.push({ ...item, quantity: 1 });
    }
  };

  const clearCart = () => {
    cart.value = [];
  };

  // 依序處理佇列，每次只推送第一筆，成功後繼續下一筆
  const processQueue = async () => {
    if (isSyncing.value || checkoutQueue.value.length === 0 || !navigator.onLine) return;

    isSyncing.value = true;
    const item = checkoutQueue.value[0];

    try {
      const pItems = item.items.map(({ detail_id, quantity }) => ({ detail_id, quantity }));
      // 連結建立的交易用連結權杖上傳；攤主自己的交易用登入身分上傳
      const { data, error } = item.linkToken
        ? await supabase.rpc('pos_link_checkout', {
            p_token: item.linkToken,
            p_items: pItems,
            p_method: item.method,
            p_phone: item.phone,
          })
        : await supabase.rpc('pos_checkout_v3', {
            p_booth_id: item.boothId,
            p_items: pItems,
            p_method: item.method,
            p_phone: item.phone,
          });

      if (error) {
        if (!PERMANENT_ERROR_CODES.has(error.code)) throw error;

        // 伺服器明確拒絕：移出佇列保留起來，讓後面的交易可以繼續上傳
        checkoutQueue.value.shift();
        saveQueue();
        rejectedCheckouts.value.push({ ...item, reason: error.message, rejectedAt: Date.now() });
        saveRejected();
        isSyncing.value = false;
        snackbar.error(`有 1 筆交易無法上傳：${error.message}`);
        if (checkoutQueue.value.length > 0) processQueue();
        return;
      }

      checkoutQueue.value.shift();
      saveQueue();
      isSyncing.value = false;

      // 若此筆對應到畫面上正在顯示的訂單，回填真實 token 以顯示 QR Code
      if (lastOrder.value?.localId === item.localId && data?.[0]) {
        lastOrder.value = {
          ...lastOrder.value,
          token: data[0].r_order_token,
          number: data[0].r_order_number,
          isQueued: false,
        };
      }

      // 推送成功後繼續處理下一筆
      if (checkoutQueue.value.length > 0) processQueue();
    } catch {
      // 推送失敗（網路等暫時性問題），等下次 online 事件或輪詢再重試
      isSyncing.value = false;
    }
  };

  // 結帳：立即扣本地庫存並加入佇列，不等待網路回應
  const checkout = async (paymentMethod: string) => {
    if (cart.value.length === 0 || !selectedBooth.value) return;

    const phone = checkoutForm.value.phone || ANONYMOUS_PHONE;

    const queueItem: QueuedCheckout = {
      localId: crypto.randomUUID(),
      boothId: selectedBooth.value,
      items: cart.value.map((c) => ({
        detail_id: c.id,
        quantity: c.quantity,
        name: c.display_name, // 只供本機顯示（被拒絕時列出品項），送出前會移除
      })),
      method: paymentMethod,
      phone,
      queuedAt: Date.now(),
      linkToken,
    };

    // 立即扣除本地庫存，讓下一筆結帳看到正確庫存
    for (const cartItem of cart.value) {
      const product = products.value.find((p) => p.id === cartItem.id);
      if (product) {
        product.computed_inventory = Math.max(
          0,
          product.computed_inventory - cartItem.quantity
        );
      }
    }

    cart.value = [];
    checkoutForm.value.phone = '';

    lastOrder.value = {
      token: null,
      number: queueItem.localId.slice(0, 8).toUpperCase(),
      isQueued: true,
      localId: queueItem.localId,
    };

    checkoutQueue.value.push(queueItem);
    saveQueue();
    processQueue(); // 非阻塞，立即嘗試推送

    return true;
  };

  onMounted(() => {
    init();

    // 載入上次未完成的佇列與被拒絕的交易
    checkoutQueue.value = loadFromStorage<QueuedCheckout>(QUEUE_STORAGE_KEY);
    rejectedCheckouts.value = loadFromStorage<RejectedCheckout>(REJECTED_QUEUE_STORAGE_KEY);

    // 網路恢復時自動繼續推送
    window.addEventListener('online', processQueue);

    // 每 10 秒輪詢一次，處理卡住的佇列
    const interval = setInterval(processQueue, 10000);

    // 嘗試推送上次未完成的項目
    processQueue();

    onUnmounted(() => {
      window.removeEventListener('online', processQueue);
      clearInterval(interval);
    });
  });

  return {
    booths, selectedBooth, products, cart, totalAmount, lastOrder,
    addToCart, checkout, clearCart, loading, fetchProducts, getInventory, getDisplayName, checkoutForm,
    checkoutQueue, isSyncing, pendingCount,
    rejectedCheckouts, dismissRejected,
    isLinkMode, linkInfo, linkError,
  };
};
