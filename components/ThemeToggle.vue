<template>
  <v-menu location="bottom end">
    <template #activator="{ props }">
      <v-btn
        v-bind="props"
        :icon="current.icon"
        variant="text"
        :aria-label="`外觀：${current.title}`"
      />
    </template>
    <v-list density="compact" nav min-width="160">
      <v-list-subheader>外觀</v-list-subheader>
      <v-list-item
        v-for="opt in options"
        :key="opt.value"
        :prepend-icon="opt.icon"
        :title="opt.title"
        :active="preference === opt.value"
        color="primary"
        @click="setPreference(opt.value)"
      />
    </v-list>
  </v-menu>
</template>

<script setup lang="ts">
const { options, preference, current, setPreference } = useThemePreference();
</script>
