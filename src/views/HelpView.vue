<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <Breadcrumbs :parents="crumbs" :current="article ? article.title : (missingArticle ? 'Article not available' : 'Help')" />
      <template v-if="missingArticle">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Help</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">This Help article is not available.</p>
        <router-link to="/help" class="text-sm text-primary-700 dark:text-primary-300 hover:underline">Back to Help</router-link>
      </template>
      <template v-else-if="!article">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Help</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">Walkthroughs for the pages you can open. Each article names the role, the page, and the steps.</p>
        <div class="space-y-2">
          <router-link
            v-for="item in HELP_ARTICLES"
            :key="item.slug"
            :to="`/help/${item.slug}`"
            class="card block hover:border-primary-300 dark:hover:border-primary-500"
            :data-testid="`help-article-${item.slug}`"
          >
            <p class="font-medium text-gray-900 dark:text-gray-100">{{ item.title }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ item.role }} · {{ item.page }}</p>
          </router-link>
        </div>
      </template>
      <article v-else class="card space-y-3" :data-testid="`help-body-${article.slug}`">
        <p class="text-sm text-gray-500">{{ article.role }} · {{ article.page }}</p>
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">{{ article.title }}</h1>
        <p v-for="paragraph in article.body" :key="paragraph" class="text-sm text-gray-700 dark:text-gray-200">{{ paragraph }}</p>
      </article>
    </div>
  </div>
</template>

<script setup>
import { computed } from 'vue'
import { useRoute } from 'vue-router'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { HELP_ARTICLES, helpArticleBySlug } from '../data/helpArticles.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'

const route = useRoute()
const { helpCrumbs } = usePageBreadcrumbs()

const article = computed(() => helpArticleBySlug(route.params.slug))
const missingArticle = computed(() => Boolean(route.params.slug) && !article.value)

const crumbs = computed(() => {
  const parents = helpCrumbs()
  if (!article.value && !missingArticle.value) return parents
  return [...parents, { label: 'Help', to: '/help' }]
})
</script>
