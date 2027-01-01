<template>
  <div
    v-if="show"
    class="fixed inset-0 z-[10050] flex items-center justify-center bg-black/50 p-4"
    role="status"
    aria-live="assertive"
    aria-busy="true"
    data-testid="checkout-opening-overlay"
  >
    <div class="card flex items-center gap-3 shadow-lg !py-4">
      <span
        class="animate-spin inline-block h-6 w-6 shrink-0 rounded-full border-2 border-gray-300 border-t-primary-600 dark:border-slate-600 dark:border-t-primary-400"
        aria-hidden="true"
      ></span>
      <p class="text-base font-medium text-gray-900 dark:text-gray-100">Opening checkout...</p>
    </div>
  </div>
</template>

<script setup>
defineProps({
  show: { type: Boolean, default: false }
})
</script>
