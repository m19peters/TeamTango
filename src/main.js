import { createApp } from 'vue'
import { createPinia } from 'pinia'
import { createRouter, createWebHistory } from 'vue-router'
import App from './App.vue'
import './assets/main.css'

// Import views
import HomeView from './views/HomeView.vue'
import LoginView from './views/LoginView.vue'
import HomeSwitchView from './views/HomeSwitchView.vue'
import CalendarView from './views/CalendarView.vue'
import DiscoveryView from './views/DiscoveryView.vue'
import MessageView from './views/MessageView.vue'
import RosterView from './views/RosterView.vue'
import RankingsView from './views/RankingsView.vue'
import InviteView from './views/InviteView.vue'

// Import auth store for route guards
import { useAuthStore } from './stores/auth.js'

// Create router
const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', name: 'Home', component: HomeView },
    { path: '/login', name: 'Login', component: LoginView },
    { path: '/teams', name: 'Teams', component: HomeSwitchView, meta: { requiresAuth: true } },
    { path: '/calendar', name: 'Calendar', component: CalendarView, meta: { requiresAuth: true } },
    { path: '/export', redirect: '/calendar', meta: { requiresAuth: true } },
    { path: '/discovery', name: 'Discovery', component: DiscoveryView, meta: { requiresAuth: true } },
    { path: '/roster', name: 'Roster', component: RosterView, meta: { requiresAuth: true } },
    { path: '/rankings', name: 'Rankings', component: RankingsView, meta: { requiresAuth: true } },
    { path: '/invite/:token', name: 'Invite', component: InviteView },
    { path: '/messages', name: 'Messages', component: MessageView, meta: { requiresAuth: true } },
    { path: '/tournaments', redirect: '/teams', meta: { requiresAuth: true } },
    // Redirect old dashboard URLs to teams (requires auth)
    { path: '/dashboard', redirect: '/teams', meta: { requiresAuth: true } },
    // Redirect old requests URLs to messages (requires auth)
    { path: '/requests', redirect: '/messages', meta: { requiresAuth: true } },
    // Catch-all route for 404s - redirect to home
    { path: '/:pathMatch(.*)*', redirect: '/' },
  ]
})

// Create app and pinia instance
const app = createApp(App)
const pinia = createPinia()

// Use pinia first
app.use(pinia)

const authStore = useAuthStore()
authStore.initialize()

// Authentication guard (after pinia is available)
router.beforeEach(async (to, from, next) => {
  await authStore.waitUntilReady()

  if (authStore.passwordRecovery && to.path !== '/login') {
    next('/login?mode=reset')
    return
  }

  if (to.meta.requiresAuth && !authStore.isAuthenticated) {
    const redirectPath = to.fullPath
    next(`/login?redirect=${encodeURIComponent(redirectPath)}`)
    return
  }

  next()
})

// Use router
app.use(router)

// Mount app
app.mount('#app')
