import { useTheme } from "vuetify";
import { THEME_STORAGE_KEY, type ThemePreference } from "~/plugins/vuetify";

const OPTIONS: { value: ThemePreference; title: string; icon: string }[] = [
  { value: "system", title: "跟隨系統", icon: "mdi-theme-light-dark" },
  { value: "light", title: "淺色", icon: "mdi-white-balance-sunny" },
  { value: "dark", title: "深色", icon: "mdi-weather-night" },
];

/** 淺色 / 深色 / 跟隨系統 切換，選擇會記在 localStorage */
export const useThemePreference = () => {
  const theme = useTheme();

  // theme.name 會把 system 解析成實際的 light / dark，所以另外看 isSystem
  const preference = computed<ThemePreference>(() =>
    theme.isSystem.value ? "system" : (theme.name.value as ThemePreference)
  );
  const isDark = computed(() => theme.global.current.value.dark);
  const current = computed(
    () => OPTIONS.find((o) => o.value === preference.value) ?? OPTIONS[0]
  );

  const setPreference = (value: ThemePreference) => {
    theme.change(value);
    try {
      localStorage.setItem(THEME_STORAGE_KEY, value);
    } catch {
      // 無痕模式等無法存取時，只在本次生效
    }
  };

  return { options: OPTIONS, preference, isDark, current, setPreference };
};
