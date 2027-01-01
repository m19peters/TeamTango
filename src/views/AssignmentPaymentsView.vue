<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Payments" />
      <div class="card space-y-3" data-testid="assignment-payments-status">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Payments</h1>
        <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Loading payments...</p>
        <p v-else-if="errorMessage" class="text-sm text-red-700">{{ errorMessage }}</p>
        <template v-else>
          <template v-if="kind === 'team'">
            <p class="text-sm text-gray-600 dark:text-gray-300">
              Payment items are private to the team. They are not shown on the public team page.
            </p>
            <div v-if="status.canManageItems" class="space-y-2" data-testid="team-payment-items">
              <div class="flex items-center justify-between gap-2">
                <h2 class="text-sm font-medium">Payment items</h2>
                <button type="button" class="btn btn-primary text-xs" data-testid="team-item-create" @click="openCreateItem">Create</button>
              </div>
              <table class="w-full table-fixed text-sm" data-testid="team-payment-items-table">
                <thead>
                  <tr class="text-left text-xs text-gray-500 dark:text-gray-400">
                    <th class="py-1 pr-2 font-medium">Item</th>
                    <th class="py-1 px-2 font-medium text-right w-16 sm:w-24">Amount</th>
                    <th class="py-1 px-2 font-medium w-[5.5rem] sm:w-36">Plan</th>
                    <th class="py-1 pl-1 w-9"><span class="sr-only">Actions</span></th>
                  </tr>
                </thead>
                <tbody>
                  <tr
                    v-for="item in status.items"
                    :key="item.id"
                    class="border-t border-gray-100 dark:border-slate-700 align-top"
                    :data-testid="`team-payment-item-${item.id}`"
                  >
                    <td class="py-2 pr-2 min-w-0">
                      <p class="font-medium text-gray-900 dark:text-gray-100 break-words" :data-testid="`team-item-name-${item.id}`">{{ item.name }}</p>
                    </td>
                    <td class="py-2 px-2 text-right tabular-nums whitespace-nowrap" :data-testid="`team-item-amount-${item.id}`">{{ formatDue(item.usualAmount) }}</td>
                    <td class="py-2 px-2 text-xs text-gray-600 dark:text-gray-300 break-words" :data-testid="`team-item-plan-${item.id}`">{{ itemPlanSummary(item) }}</td>
                    <td class="py-1 pl-1 text-right">
                      <div class="relative row-menu-root inline-flex" @click.stop>
                        <button
                          type="button"
                          class="p-1 rounded-md text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
                          :aria-label="`Actions for ${item.name}`"
                          :aria-expanded="openMenuId === `item-${item.id}`"
                          aria-haspopup="menu"
                          :data-testid="`team-item-menu-button-${item.id}`"
                          @click="toggleMenu(`item-${item.id}`, $event)"
                        >
                          <svg viewBox="0 0 24 24" class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
                            <path stroke-linecap="round" d="M4 7h16M4 12h16M4 17h16" />
                          </svg>
                        </button>
                        <div
                          v-if="openMenuId === `item-${item.id}`"
                          class="absolute right-0 w-36 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
                          :class="menuOpensUp ? 'bottom-full mb-1' : 'mt-1'"
                          role="menu"
                          :data-testid="`team-item-menu-${item.id}`"
                        >
                          <button
                            type="button"
                            class="block w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                            role="menuitem"
                            :data-testid="`team-item-edit-${item.id}`"
                            @click="openEditItem(item)"
                          >
                            Edit
                          </button>
                          <button
                            type="button"
                            class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
                            role="menuitem"
                            :data-testid="`team-item-delete-${item.id}`"
                            @click="askDeleteItem(item)"
                          >
                            Delete
                          </button>
                        </div>
                      </div>
                    </td>
                  </tr>
                  <tr v-if="!status.items.length">
                    <td colspan="4" class="py-2 text-sm text-gray-600 dark:text-gray-300">No payment items yet.</td>
                  </tr>
                </tbody>
              </table>
            </div>
            <ul v-else class="text-sm space-y-1" data-testid="team-payment-items-view">
              <li v-for="item in status.items" :key="item.id">
                {{ item.name }}: {{ formatDue(item.usualAmount) }}
                <span v-if="itemPlanLabel(item)"> · {{ itemPlanLabel(item) }}</span>
              </li>
            </ul>
          </template>
          <template v-else>
            <p class="text-sm" data-testid="tournament-deposit-amount">Deposit: {{ formatMoney(status.depositAmount) }}</p>
            <p class="text-sm" data-testid="tournament-full-amount">Full amount: {{ formatMoney(status.fullAmount) }}</p>
            <p class="text-sm" data-testid="tournament-balance-due">
              Full amount due: {{ status.balanceDueDate ? formatTrainingDate(status.balanceDueDate) : 'No date set' }}
            </p>
            <p class="text-sm text-gray-600 dark:text-gray-300">
              A confirmed team pays the deposit first, then the rest by that date.
            </p>
          </template>
          <template v-if="staffViewer">
            <p class="text-sm" data-testid="assignment-payments-connected">
              Stripe connected: {{ status.connected ? 'Yes' : 'No' }}
            </p>
            <p class="text-sm" data-testid="assignment-payments-charges">
              Charges enabled: {{ status.chargesEnabled ? 'Yes' : 'No' }}
            </p>
            <p v-if="!status.chargesEnabled" class="text-sm text-gray-600 dark:text-gray-300">
              Paid checkout stays off until the director Stripe account can accept charges.
            </p>
            <p
              v-if="status.stripeError && status.stripeError !== 'Stripe is not configured.'"
              class="text-sm text-gray-600 dark:text-gray-300"
            >
              {{ status.stripeError }}
            </p>
            <button
              v-if="status.canManageSetup && !status.chargesEnabled"
              type="button"
              class="btn btn-secondary text-sm"
              data-testid="assignment-payments-profile-stripe"
              @click="openProfile"
            >
              Connect Stripe on Profile
            </button>
            <button
              v-if="status.canManageSetup && status.connected"
              type="button"
              class="btn btn-secondary text-sm"
              data-testid="assignment-payments-dashboard"
              :disabled="dashboardBusy"
              @click="openDashboard"
            >
              {{ dashboardBusy ? 'Opening Stripe...' : 'Open Stripe dashboard' }}
            </button>
          </template>
          <label class="block text-sm">
            Filter
            <select v-model="statusFilter" class="input-field mt-1" data-testid="assignment-payments-filter">
              <option value="all">All</option>
              <option value="unpaid">Unpaid</option>
              <option value="paid">Paid</option>
              <option value="refunded">Refunded</option>
            </select>
          </label>
        </template>
      </div>

      <div v-if="!loading && !errorMessage" class="space-y-2" data-testid="assignment-payments-list">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">
          {{ kind === 'team' ? 'Roster payments' : 'Team payments' }}
        </h2>
        <template v-if="kind === 'team'">
          <div
            v-for="card in playerCards"
            :key="card.playerId"
            class="card !p-3 sm:!p-4 space-y-2"
            :data-testid="`team-player-card-${card.playerId}`"
          >
            <p class="font-medium text-gray-900 dark:text-gray-100" :data-testid="`team-player-name-${card.playerId}`">{{ card.playerName }}</p>
            <p v-if="card.onRoster === false" class="text-xs text-gray-500">No longer on the roster</p>
            <table class="w-full table-fixed text-sm" :data-testid="`team-player-table-${card.playerId}`">
              <thead>
                <tr class="text-left text-xs text-gray-500 dark:text-gray-400">
                  <th class="py-1 pr-2 font-medium">Item</th>
                  <th class="py-1 px-1 font-medium text-right w-16 sm:w-20">Paid</th>
                  <th class="py-1 px-1 font-medium text-right w-16 sm:w-20">Due</th>
                  <th class="py-1 pl-1 w-9"><span class="sr-only">Actions</span></th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="row in card.items"
                  :key="row.id"
                  class="border-t border-gray-100 dark:border-slate-700 align-top"
                  :data-testid="`assignment-payment-${row.id}`"
                >
                  <td class="py-2 pr-2 min-w-0">
                    <p class="font-medium text-gray-900 dark:text-gray-100 break-words">{{ row.eventLabel }}</p>
                    <p v-if="row.amountOverride != null" class="text-[11px] leading-4 text-gray-500">Amount {{ formatDue(row.usualAmount) }}</p>
                    <p v-if="playerPlanLabel(row)" class="text-[11px] leading-4 text-gray-600 dark:text-gray-300" :data-testid="`team-player-plan-${row.id}`">{{ playerPlanLabel(row) }}</p>
                    <p
                      v-if="payingId === row.id"
                      class="text-[11px] leading-4 text-primary-700 dark:text-primary-300"
                      :data-testid="`assignment-payment-opening-${row.id}`"
                    >
                      <CheckoutOpeningLabel />
                    </p>
                    <p v-else-if="row.status !== 'unpaid'" class="text-[11px] leading-4 text-gray-500">{{ statusLabel(row.status) }}</p>
                    <p
                      v-if="showPlanOffer(row)"
                      class="text-[11px] leading-4 text-gray-600 dark:text-gray-300"
                      :data-testid="`assignment-payment-plan-offer-${row.id}`"
                    >
                      {{ row.installmentCount }} monthly payments of {{ formatDueCents(playerMonthlyCents(row)) }}
                    </p>
                  </td>
                  <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap" :data-testid="`team-player-paid-${row.id}`">{{ formatTableCents(paidCents(row)) }}</td>
                  <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap" :data-testid="`team-player-due-${row.id}`">{{ formatTableCents(dueCents(row)) }}</td>
                  <td class="py-1 pl-1 text-right">
                    <div
                      v-if="hasItemMenu(row)"
                      class="relative row-menu-root inline-flex"
                      @click.stop
                    >
                      <button
                        type="button"
                        class="p-1 rounded-md text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
                        :aria-label="`Actions for ${row.eventLabel}`"
                        :aria-expanded="openMenuId === row.id"
                        aria-haspopup="menu"
                        :data-testid="`assignment-payment-menu-button-${row.id}`"
                        @click="toggleMenu(row.id, $event)"
                      >
                        <svg viewBox="0 0 24 24" class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
                          <path stroke-linecap="round" d="M4 7h16M4 12h16M4 17h16" />
                        </svg>
                      </button>
                      <div
                        v-if="openMenuId === row.id"
                        class="absolute right-0 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
                        :class="menuOpensUp ? 'bottom-full mb-1' : 'mt-1'"
                        role="menu"
                        :data-testid="`assignment-payment-menu-${row.id}`"
                      >
                        <button
                          v-if="canPay(row)"
                          type="button"
                          class="flex w-full items-center gap-2 text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`assignment-payment-pay-${row.id}`"
                          :disabled="Boolean(payingId)"
                          :aria-busy="payingId === row.id"
                          @click="payFromMenu(row)"
                        >
                          <CheckoutOpeningLabel v-if="payingId === row.id" />
                          <template v-else>Pay</template>
                        </button>
                        <button
                          v-if="canStartPlan(row)"
                          type="button"
                          class="flex w-full items-center gap-2 text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`assignment-payment-plan-${row.id}`"
                          :disabled="Boolean(payingId)"
                          :aria-busy="payingId === row.id"
                          @click="payFromMenu(row, true)"
                        >
                          <CheckoutOpeningLabel v-if="payingId === row.id" />
                          <template v-else>Setup payments</template>
                        </button>
                        <button
                          v-if="canCopyLink(row)"
                          type="button"
                          class="block w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`assignment-payment-copy-${row.id}`"
                          @click="copyFromMenu(row)"
                        >
                          Copy pay link
                        </button>
                        <button
                          v-if="canEditAmount(row)"
                          type="button"
                          class="block w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`assignment-payment-edit-${row.id}`"
                          @click="openEdit(row)"
                        >
                          Edit
                        </button>
                        <button
                          v-if="canCancelPlan(row)"
                          type="button"
                          class="block w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`assignment-payment-cancel-plan-${row.id}`"
                          :disabled="cancelBusy"
                          @click="cancelFromMenu(row)"
                        >
                          {{ cancelBusy ? 'Cancelling...' : 'Cancel remaining installments' }}
                        </button>
                        <button
                          v-if="canRefund(row)"
                          type="button"
                          class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
                          role="menuitem"
                          data-testid="assignment-payment-refund"
                          :disabled="refundBusy"
                          @click="askRefund(row)"
                        >
                          Refund
                        </button>
                      </div>
                    </div>
                  </td>
                </tr>
                <tr class="border-t border-gray-200 dark:border-slate-600 font-medium" :data-testid="`team-player-total-${card.playerId}`">
                  <td class="py-2 pr-2">Total</td>
                  <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap">{{ formatTableCents(card.paidCents) }}</td>
                  <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap">{{ formatTableCents(card.dueCents) }}</td>
                  <td class="py-1 pl-1 text-right">
                    <div
                      v-if="canPayAll(card)"
                      class="relative row-menu-root inline-flex"
                      @click.stop
                    >
                      <button
                        type="button"
                        class="p-1 rounded-md text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
                        :aria-label="`Actions for ${card.playerName} total`"
                        :aria-expanded="openMenuId === `total-${card.playerId}`"
                        aria-haspopup="menu"
                        :data-testid="`team-player-total-menu-button-${card.playerId}`"
                        @click="toggleMenu(`total-${card.playerId}`, $event)"
                      >
                        <svg viewBox="0 0 24 24" class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
                          <path stroke-linecap="round" d="M4 7h16M4 12h16M4 17h16" />
                        </svg>
                      </button>
                      <div
                        v-if="openMenuId === `total-${card.playerId}`"
                        class="absolute right-0 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
                        :class="menuOpensUp ? 'bottom-full mb-1' : 'mt-1'"
                        role="menu"
                        :data-testid="`team-player-total-menu-${card.playerId}`"
                      >
                        <button
                          type="button"
                          class="flex w-full items-center gap-2 text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`team-player-pay-all-${card.playerId}`"
                          :disabled="Boolean(payingId)"
                          :aria-busy="payingId === `all-${card.playerId}`"
                          @click="payAllFromMenu(card)"
                        >
                          <CheckoutOpeningLabel v-if="payingId === `all-${card.playerId}`" />
                          <template v-else>Pay all in full</template>
                        </button>
                      </div>
                    </div>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </template>
        <template v-else>
          <div
            v-for="card in teamCards"
            :key="card.teamId"
            class="card !p-3 sm:!p-4 space-y-2"
            :data-testid="`tournament-team-card-${card.teamId}`"
          >
            <p class="font-medium text-gray-900 dark:text-gray-100" :data-testid="`tournament-team-name-${card.teamId}`">{{ card.teamName }}</p>
            <table class="w-full table-fixed text-sm" :data-testid="`tournament-team-table-${card.teamId}`">
              <thead>
                <tr class="text-left text-xs text-gray-500 dark:text-gray-400">
                  <th class="py-1 pr-2 font-medium">Item</th>
                  <th class="py-1 px-1 font-medium text-right w-16 sm:w-20">Paid</th>
                  <th class="py-1 px-1 font-medium text-right w-16 sm:w-20">Due</th>
                  <th class="py-1 pl-1 w-9"><span class="sr-only">Actions</span></th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="row in card.items"
                  :key="row.id"
                  class="border-t border-gray-100 dark:border-slate-700 align-top"
                  :data-testid="`assignment-payment-${row.id}`"
                >
                  <td class="py-2 pr-2 min-w-0">
                    <p class="font-medium text-gray-900 dark:text-gray-100 break-words">{{ row.eventLabel }}</p>
                    <p
                      v-if="payingId === row.id"
                      class="text-[11px] leading-4 text-primary-700 dark:text-primary-300"
                      :data-testid="`assignment-payment-opening-${row.id}`"
                    >
                      <CheckoutOpeningLabel />
                    </p>
                    <p v-else-if="row.status !== 'unpaid'" class="text-[11px] leading-4 text-gray-500">{{ statusLabel(row.status) }}</p>
                    <p
                      v-else-if="balanceLocked(row)"
                      class="text-[11px] leading-4 text-gray-600 dark:text-gray-300"
                      :data-testid="`tournament-deposit-first-${row.id}`"
                    >
                      Pay the deposit first
                    </p>
                    <p v-if="row.paidAt" class="text-[11px] leading-4 text-gray-500">{{ formatPaymentTime(row.paidAt) }}</p>
                  </td>
                  <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap" :data-testid="`tournament-team-paid-${row.id}`">{{ formatTableCents(paidCents(row)) }}</td>
                  <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap" :data-testid="`tournament-team-due-${row.id}`">{{ formatTableCents(dueCents(row)) }}</td>
                  <td class="py-1 pl-1 text-right">
                    <div
                      v-if="hasItemMenu(row)"
                      class="relative row-menu-root inline-flex"
                      @click.stop
                    >
                      <button
                        type="button"
                        class="p-1 rounded-md text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
                        :aria-label="`Actions for ${row.eventLabel}`"
                        :aria-expanded="openMenuId === row.id"
                        aria-haspopup="menu"
                        :data-testid="`assignment-payment-menu-button-${row.id}`"
                        @click="toggleMenu(row.id, $event)"
                      >
                        <svg viewBox="0 0 24 24" class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
                          <path stroke-linecap="round" d="M4 7h16M4 12h16M4 17h16" />
                        </svg>
                      </button>
                      <div
                        v-if="openMenuId === row.id"
                        class="absolute right-0 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
                        :class="menuOpensUp ? 'bottom-full mb-1' : 'mt-1'"
                        role="menu"
                        :data-testid="`assignment-payment-menu-${row.id}`"
                      >
                        <button
                          v-if="canPay(row)"
                          type="button"
                          class="flex w-full items-center gap-2 text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`assignment-payment-pay-${row.id}`"
                          :disabled="Boolean(payingId)"
                          :aria-busy="payingId === row.id"
                          @click="payFromMenu(row)"
                        >
                          <CheckoutOpeningLabel v-if="payingId === row.id" />
                          <template v-else>Pay</template>
                        </button>
                        <button
                          v-if="canCopyLink(row)"
                          type="button"
                          class="block w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`assignment-payment-copy-${row.id}`"
                          @click="copyFromMenu(row)"
                        >
                          Copy pay link
                        </button>
                        <button
                          v-if="canEditAmount(row)"
                          type="button"
                          class="block w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`assignment-payment-edit-${row.id}`"
                          @click="openEdit(row)"
                        >
                          Edit
                        </button>
                        <button
                          v-if="canRefund(row)"
                          type="button"
                          class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
                          role="menuitem"
                          data-testid="assignment-payment-refund"
                          :disabled="refundBusy"
                          @click="askRefund(row)"
                        >
                          Refund
                        </button>
                      </div>
                    </div>
                  </td>
                </tr>
                <tr class="border-t border-gray-200 dark:border-slate-600 font-medium" :data-testid="`tournament-team-total-${card.teamId}`">
                  <td class="py-2 pr-2">Total</td>
                  <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap">{{ formatTableCents(card.paidCents) }}</td>
                  <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap">{{ formatTableCents(card.dueCents) }}</td>
                  <td class="py-1 pl-1 text-right">
                    <div
                      v-if="canPayAll(card)"
                      class="relative row-menu-root inline-flex"
                      @click.stop
                    >
                      <button
                        type="button"
                        class="p-1 rounded-md text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
                        :aria-label="`Actions for ${card.teamName} total`"
                        :aria-expanded="openMenuId === `total-${card.teamId}`"
                        aria-haspopup="menu"
                        :data-testid="`tournament-team-total-menu-button-${card.teamId}`"
                        @click="toggleMenu(`total-${card.teamId}`, $event)"
                      >
                        <svg viewBox="0 0 24 24" class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
                          <path stroke-linecap="round" d="M4 7h16M4 12h16M4 17h16" />
                        </svg>
                      </button>
                      <div
                        v-if="openMenuId === `total-${card.teamId}`"
                        class="absolute right-0 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
                        :class="menuOpensUp ? 'bottom-full mb-1' : 'mt-1'"
                        role="menu"
                        :data-testid="`tournament-team-total-menu-${card.teamId}`"
                      >
                        <button
                          type="button"
                          class="flex w-full items-center gap-2 text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                          role="menuitem"
                          :data-testid="`tournament-team-pay-all-${card.teamId}`"
                          :disabled="Boolean(payingId)"
                          :aria-busy="payingId === `all-${card.teamId}`"
                          @click="payAllFromMenu(card)"
                        >
                          <CheckoutOpeningLabel v-if="payingId === `all-${card.teamId}`" />
                          <template v-else>Pay all in full</template>
                        </button>
                      </div>
                    </div>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </template>
        <p v-if="!(kind === 'team' ? playerCards.length : teamCards.length)" class="card text-sm text-gray-600 dark:text-gray-300" data-testid="assignment-payments-empty">
          {{ emptyLabel }}
        </p>
      </div>
    </div>
    <CheckoutOpeningOverlay :show="Boolean(payingId)" />

    <div v-if="itemModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="itemModal = null">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="itemModalCrumbs"
          :current="itemModal.itemId ? 'Edit' : 'Create'"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">
          {{ itemModal.itemId ? 'Edit payment item' : 'Create payment item' }}
        </h3>
        <div class="space-y-3 mb-6">
          <div>
            <FormLabel html-for="team-item-name" required>Name</FormLabel>
            <input id="team-item-name" v-model="itemModal.name" class="input-field" data-testid="team-item-modal-name" />
          </div>
          <MoneyField
            id="team-item-amount"
            v-model="itemModal.usualAmount"
            label="Amount"
            required
            testid="team-item-modal-amount"
            :error="itemModalError === moneyFieldHint ? itemModalError : ''"
          />
          <div>
            <FormLabel html-for="team-item-installments">Monthly payments</FormLabel>
            <input id="team-item-installments" v-model="itemModal.installmentCount" class="input-field" type="text" inputmode="numeric" placeholder="Pay in full" data-testid="team-item-modal-installments" />
          </div>
          <FormError :message="itemModalError && itemModalError !== moneyFieldHint ? itemModalError : ''" testid="team-item-modal-error" />
        </div>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" :disabled="itemBusy" @click="itemModal = null">Cancel</button>
          <button
            type="button"
            class="btn btn-primary flex-1"
            :disabled="itemBusy"
            data-testid="team-item-modal-save"
            @click="saveItemModal"
          >
            {{ itemBusy ? 'Saving...' : (itemModal.itemId ? 'Save item' : 'Create') }}
          </button>
        </div>
      </div>
    </div>

    <div v-if="deleteItemTarget" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="deleteItemTarget = null">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="deleteItemCrumbs"
          current="Delete"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Delete this payment item?</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">
          {{ deleteItemTarget.name }} will be removed from the team.
        </p>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" :disabled="itemBusy" @click="deleteItemTarget = null">Cancel</button>
          <button
            type="button"
            class="btn flex-1 bg-red-600 text-white"
            :disabled="itemBusy"
            data-testid="team-item-delete-confirm"
            @click="confirmDeleteItem"
          >
            {{ itemBusy ? 'Deleting...' : 'Delete' }}
          </button>
        </div>
      </div>
    </div>

    <div v-if="editTarget" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="editTarget = null">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="editCrumbs"
          current="Edit"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Edit amount</h3>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
          {{ editTarget.playerName }} · {{ editTarget.eventLabel }}
        </p>
        <div class="mb-6">
          <MoneyField
            :id="`team-player-amount-${editTarget.id}`"
            v-model="playerAmounts[editTarget.id]"
            label="Amount for this player"
            :testid="`team-player-amount-${editTarget.id}`"
            :error="playerAmountError"
          />
        </div>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" :disabled="editBusy" @click="editTarget = null">Cancel</button>
          <button
            type="button"
            class="btn btn-primary flex-1"
            :disabled="editBusy"
            :data-testid="`team-player-amount-save-${editTarget.id}`"
            @click="savePlayerAmount(editTarget)"
          >
            {{ editBusy ? 'Saving...' : 'Save amount' }}
          </button>
        </div>
      </div>
    </div>

    <div v-if="teamAmountTarget" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="teamAmountTarget = null">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="teamAmountCrumbs"
          current="Edit"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Edit team amount</h3>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
          {{ teamAmountTarget.teamName || teamAmountTarget.playerName }}
        </p>
        <div class="space-y-3 mb-6">
          <MoneyField
            :id="`tournament-team-deposit-${teamAmountTarget.teamId}`"
            v-model="teamAmountDrafts[teamAmountTarget.teamId].depositAmount"
            label="Deposit for this team"
            :testid="`tournament-team-deposit-${teamAmountTarget.teamId}`"
            :error="teamAmountError"
          />
          <MoneyField
            :id="`tournament-team-full-${teamAmountTarget.teamId}`"
            v-model="teamAmountDrafts[teamAmountTarget.teamId].fullAmount"
            label="Full amount for this team"
            :testid="`tournament-team-full-${teamAmountTarget.teamId}`"
            :error="teamAmountError"
          />
          <p class="text-xs text-gray-500 dark:text-gray-400">Leave a field blank to use the tournament amount. Set 0 to make that amount free.</p>
        </div>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" :disabled="editBusy" @click="teamAmountTarget = null">Cancel</button>
          <button
            type="button"
            class="btn btn-primary flex-1"
            :disabled="editBusy"
            :data-testid="`tournament-team-amount-save-${teamAmountTarget.teamId}`"
            @click="saveTeamAmount(teamAmountTarget.teamId)"
          >
            {{ editBusy ? 'Saving...' : 'Save team amount' }}
          </button>
        </div>
      </div>
    </div>

    <div v-if="refundTarget" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="refundTarget = null">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="refundCrumbs"
          current="Refund"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Refund this payment?</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">
          {{ refundTarget.playerName }} · {{ formatCents(refundTarget.amountCents) }} will be refunded on the director Stripe account.
        </p>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" :disabled="refundBusy" @click="refundTarget = null">Cancel</button>
          <button
            type="button"
            class="btn flex-1 bg-red-600 text-white"
            :disabled="refundBusy"
            data-testid="assignment-payment-refund-confirm"
            @click="confirmRefund"
          >
            {{ refundBusy ? 'Refunding...' : 'Refund' }}
          </button>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import CheckoutOpeningLabel from '../components/CheckoutOpeningLabel.vue'
import CheckoutOpeningOverlay from '../components/CheckoutOpeningOverlay.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { openOwnDashboard } from '../services/trainingPayments.js'
import {
  cancelTeamInstallments,
  formatCents,
  formatMoney,
  loadTeamCheckoutStatus,
  loadTeamPayments,
  loadTournamentCheckoutStatus,
  loadTournamentPayments,
  refundTeamPayment,
  refundTournamentPayment,
  saveTeamPaymentItem,
  deleteTeamPaymentItem,
  setTeamPlayerItemAmount,
  setTournamentTeamAmounts,
  monthlyAmount,
  startTeamCheckout,
  startTournamentCheckout,
  confirmTeamCheckout,
  confirmTournamentCheckout
} from '../services/assignmentPayments.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'
import { leaveForCheckout } from '../utils/checkoutLeave.js'
import { formatPaymentTime, formatTrainingDate } from '../utils/trainingFormat.js'
import MoneyField from '../components/MoneyField.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'
import { parseInstallmentCount, parseMoney } from '../utils/money.js'

const route = useRoute()
const router = useRouter()
const viewingAsTeamStore = useViewingAsTeamStore()
const teamMembership = useTeamMembershipStore()
const tournamentMembership = useTournamentMembershipStore()
const notificationStore = useNotificationStore()
const { assignmentCrumbs, openProfile } = usePageBreadcrumbs()

const loading = ref(true)
const dashboardBusy = ref(false)
const refundBusy = ref(false)
const payingId = ref('')
const cancelBusy = ref(false)
const editBusy = ref(false)
const itemBusy = ref(false)
const errorMessage = ref('')
const openMenuId = ref(null)
const menuOpensUp = ref(false)
const refundTarget = ref(null)
const editTarget = ref(null)
const teamAmountTarget = ref(null)
const teamAmountError = ref('')
const itemModal = ref(null)
const deleteItemTarget = ref(null)
const statusFilter = ref('all')
const status = reactive({
  connected: false,
  chargesEnabled: false,
  stripeError: '',
  canManageSetup: false,
  canRefund: false,
  canManageItems: false,
  canCancelPlan: false,
  tournamentStaff: false,
  payableTeamIds: [],
  depositAmount: null,
  fullAmount: null,
  balanceDueDate: null,
  items: [],
  teamAmounts: [],
  payments: []
})
const playerAmounts = reactive({})
const teamAmountDrafts = reactive({})

const kind = computed(() => viewingAsTeamStore.currentKind)
const staffViewer = computed(() => (
  kind.value === 'team' ? teamMembership.isStaff : tournamentMembership.isTournamentStaff
))
const tournamentStaffViewOnly = computed(() => (
  kind.value === 'tournament'
  && tournamentMembership.isTournamentStaff
  && !tournamentMembership.isDirector
))
const refundCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!refundBusy.value) refundTarget.value = null } }
])
const editCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!editBusy.value) editTarget.value = null } }
])
const teamAmountCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!editBusy.value) teamAmountTarget.value = null } }
])
const itemModalCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!itemBusy.value) itemModal.value = null } }
])
const deleteItemCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!itemBusy.value) deleteItemTarget.value = null } }
])
const visiblePayments = computed(() => {
  const rows = status.payments.filter(row => {
    if (statusFilter.value === 'all') return true
    return row.status === statusFilter.value
  })
  return rows
})
const itemOrder = computed(() => {
  const order = new Map()
  status.items.forEach((item, index) => order.set(item.id, index))
  return order
})
const playerCards = computed(() => {
  const cards = new Map()
  for (const row of visiblePayments.value) {
    const playerId = row.playerId || row.id
    if (!cards.has(playerId)) {
      cards.set(playerId, {
        playerId,
        playerName: row.playerName,
        onRoster: row.onRoster,
        items: [],
        paidCents: 0,
        dueCents: 0
      })
    }
    const card = cards.get(playerId)
    card.items.push(row)
    card.paidCents += paidCents(row)
    card.dueCents += dueCents(row)
    if (row.onRoster === false) card.onRoster = false
  }
  return [...cards.values()]
    .map(card => ({
      ...card,
      items: [...card.items].sort((left, right) => {
        const leftOrder = itemOrder.value.has(left.itemId) ? itemOrder.value.get(left.itemId) : 999
        const rightOrder = itemOrder.value.has(right.itemId) ? itemOrder.value.get(right.itemId) : 999
        if (leftOrder !== rightOrder) return leftOrder - rightOrder
        return String(left.eventLabel || '').localeCompare(String(right.eventLabel || ''))
      })
    }))
    .sort((left, right) => String(left.playerName || '').localeCompare(String(right.playerName || '')))
})
const tournamentKindOrder = { deposit: 0, full: 1, balance: 2 }
const teamCards = computed(() => {
  const cards = new Map()
  for (const row of visiblePayments.value) {
    const teamId = row.teamId || row.id
    if (!cards.has(teamId)) {
      cards.set(teamId, {
        teamId,
        teamName: row.teamName || row.playerName,
        items: [],
        paidCents: 0,
        dueCents: 0
      })
    }
    const card = cards.get(teamId)
    card.items.push(row)
    card.paidCents += paidCents(row)
    card.dueCents += dueCents(row)
  }
  return [...cards.values()]
    .map(card => ({
      ...card,
      items: [...card.items].sort((left, right) => {
        const leftOrder = tournamentKindOrder[left.paymentKind] ?? 9
        const rightOrder = tournamentKindOrder[right.paymentKind] ?? 9
        if (leftOrder !== rightOrder) return leftOrder - rightOrder
        return String(left.eventLabel || '').localeCompare(String(right.eventLabel || ''))
      })
    }))
    .sort((left, right) => String(left.teamName || '').localeCompare(String(right.teamName || '')))
})
const emptyLabel = computed(() => {
  if (kind.value === 'team' && !status.items.length) return 'No payment items yet.'
  return 'No payments yet.'
})

const statusLabel = (value) => {
  if (value === 'paid') return 'Paid'
  if (value === 'refunded') return 'Refunded'
  return 'Unpaid'
}

const canRefund = (row) => status.canRefund && row?.status === 'paid'
const remainingCents = (row) => Math.max((Number(row?.amountCents) || 0) - (Number(row?.collectedCents) || 0), 0)
const planOpen = (row) => row?.planStatus === 'active' || row?.planStatus === 'past_due'
const linkedPayer = (row) => kind.value === 'team' && Boolean(row?.linkedToViewer)
const teamDepositPaid = (teamId) => {
  const deposit = status.payments.find(item => item.teamId === teamId && item.paymentKind === 'deposit' && Number(item.amountCents) >= 50)
  if (!deposit) return true
  return deposit.status === 'paid'
}
const balanceLocked = (row) => kind.value === 'tournament' && row?.paymentKind === 'balance' && !teamDepositPaid(row.teamId)
const canPayTournamentTeam = (teamId) => (status.payableTeamIds || []).includes(teamId)
const canPay = (row) => (
  row?.status === 'unpaid'
  && remainingCents(row) >= 50
  && (kind.value !== 'team' || linkedPayer(row))
  && (kind.value !== 'team' || row.onRoster !== false)
  && (kind.value !== 'tournament' || !balanceLocked(row))
  && (kind.value !== 'tournament' || canPayTournamentTeam(row.teamId))
  && !tournamentStaffViewOnly.value
  && status.chargesEnabled
)
const playerMonthlyCents = (row) => {
  if (row?.installmentAmountCents) return Number(row.installmentAmountCents)
  const monthly = monthlyAmount(Number(row?.amountCents || 0) / 100, row?.installmentCount)
  return monthly == null ? 0 : Math.round(monthly * 100)
}
const canStartPlan = (row) => (
  linkedPayer(row)
  && row?.status === 'unpaid'
  && row?.onRoster !== false
  && !planOpen(row)
  && Number(row?.collectedCents || 0) === 0
  && Number(row?.installmentCount) >= 2
  && playerMonthlyCents(row) >= 50
  && remainingCents(row) >= 50
  && status.chargesEnabled
)
const showPlanOffer = (row) => (
  linkedPayer(row)
  && row?.status === 'unpaid'
  && row?.onRoster !== false
  && !planOpen(row)
  && Number(row?.installmentCount) >= 2
  && remainingCents(row) >= 50
  && playerMonthlyCents(row) >= 50
  && !status.chargesEnabled
)
const canCancelPlan = (row) => status.canCancelPlan && planOpen(row)
const itemPlanLabel = (item) => {
  const monthly = monthlyAmount(item?.usualAmount, item?.installmentCount)
  if (monthly == null) return ''
  return `${item.installmentCount} monthly payments of ${formatDue(monthly)}`
}
const itemPlanSummary = (item) => itemPlanLabel(item) || 'Pay in full'
const playerPlanLabel = (row) => {
  if (row?.status === 'paid' && row?.planStatus === 'complete') {
    if ((Number(row.installmentsPaid) || 0) >= (Number(row.installmentCount) || 0) && Number(row.installmentCount) >= 2) {
      return `Paid in ${row.installmentCount} monthly payments`
    }
    return 'Paid in full'
  }
  if (planOpen(row)) {
    const monthly = formatDueCents(playerMonthlyCents(row))
    const progress = `${row.installmentsPaid || 0} of ${row.installmentCount} paid · ${monthly} a month`
    if (row.planStatus === 'past_due') return `${progress} · Installment unpaid`
    return `${progress} · Plan active`
  }
  if (row?.planStatus === 'cancelled' && Number(row.collectedCents) > 0) {
    return `Plan cancelled · ${formatDueCents(row.collectedCents)} paid · ${formatDueCents(remainingCents(row))} remaining`
  }
  if (Number(row?.amountCents) < 50) return ''
  const monthly = monthlyAmount(Number(row?.amountCents || 0) / 100, row?.installmentCount)
  if (monthly == null) return ''
  return `${row.installmentCount} monthly payments of ${formatDue(monthly)}`
}
const canCopyLink = (row) => {
  if (kind.value === 'tournament') {
    if (row?.status !== 'unpaid' || Number(row.amountCents) < 50) return false
    if (tournamentStaffViewOnly.value) return false
    return canPayTournamentTeam(row.teamId) || tournamentMembership.isDirector || tournamentMembership.currentRole === 'coach'
  }
  return canPay(row) || (row?.status === 'unpaid' && Number(row.amountCents) >= 50 && (kind.value !== 'team' || row.onRoster !== false))
}
const payAllItems = (card) => {
  const items = card?.items || []
  if (kind.value === 'team') {
    return items.filter(row => canPay(row))
  }
  if (tournamentStaffViewOnly.value || !status.chargesEnabled) return []
  if (!canPayTournamentTeam(card.teamId)) return []
  const unpaid = items.filter(row => row?.status === 'unpaid' && remainingCents(row) >= 50)
  const depositDue = unpaid.some(row => row.paymentKind === 'deposit')
  const depositPaid = teamDepositPaid(card.teamId)
  return unpaid.filter(row => row.paymentKind !== 'balance' || depositPaid || depositDue)
}
const canPayAll = (card) => payAllItems(card).reduce((sum, row) => sum + remainingCents(row), 0) >= 50
const canEditAmount = (row) => {
  if (kind.value === 'team') return status.canManageItems && row?.status === 'unpaid'
  return kind.value === 'tournament' && status.canManageItems
}
const hasItemMenu = (row) => canPay(row) || canStartPlan(row) || canCopyLink(row) || canEditAmount(row) || canCancelPlan(row) || canRefund(row)
const paidCents = (row) => {
  if (row?.status === 'refunded') return 0
  if (row?.status === 'paid') return Number(row?.collectedCents || row?.amountCents || 0)
  return Number(row?.collectedCents || 0)
}
const dueCents = (row) => (row?.status === 'unpaid' ? remainingCents(row) : 0)

const formatDue = (amount) => {
  if (amount == null || amount === '') return 'Free'
  const value = Number(amount)
  if (!Number.isFinite(value) || value <= 0) return 'Free'
  return formatMoney(value)
}
const formatDueCents = (cents) => formatDue(Number(cents || 0) / 100)
const formatTableCents = (cents) => {
  const amount = Number(cents || 0) / 100
  if (!Number.isFinite(amount) || amount <= 0) return '$0'
  return formatMoney(amount)
}

const syncDrafts = () => {
  for (const row of status.payments) {
    playerAmounts[row.id] = row.amountDue == null ? '' : String(row.amountDue)
    if (row.teamId && !teamAmountDrafts[row.teamId]) {
      const override = status.teamAmounts.find(item => item.team_id === row.teamId)
      teamAmountDrafts[row.teamId] = {
        depositAmount: override?.deposit_amount == null ? '' : String(override.deposit_amount),
        fullAmount: override?.full_amount == null ? '' : String(override.full_amount)
      }
    }
  }
}

const openCreateItem = () => {
  openMenuId.value = null
  itemModal.value = { itemId: null, name: '', usualAmount: '', installmentCount: '' }
}
const openEditItem = (item) => {
  openMenuId.value = null
  itemModal.value = {
    itemId: item.id,
    name: item.name || '',
    usualAmount: item.usualAmount == null ? '' : String(item.usualAmount),
    installmentCount: item.installmentCount == null ? '' : String(item.installmentCount)
  }
}
const itemModalError = ref('')
const playerAmountError = ref('')
const moneyFieldHint = 'amount'
const saveItemModal = async () => {
  const draft = itemModal.value
  if (!draft) return
  itemModalError.value = ''
  if (!String(draft.name || '').trim()) {
    itemModalError.value = 'Name is required.'
    return
  }
  const amount = parseMoney(draft.usualAmount)
  if (amount.error) {
    itemModalError.value = amount.error
    return
  }
  const installments = parseInstallmentCount(draft.installmentCount)
  if (installments.error) {
    itemModalError.value = installments.error
    return
  }
  itemBusy.value = true
  try {
    await saveTeamPaymentItem(viewingAsTeamStore.selectedTeamId, {
      itemId: draft.itemId,
      name: draft.name,
      usualAmount: amount.value,
      installmentCount: installments.value
    })
    itemModal.value = null
    await reload()
  } catch (error) {
    itemModalError.value = error.message
    notificationStore.error(draft.itemId ? 'Could Not Save Item' : 'Could Not Add Item', error.message)
  } finally {
    itemBusy.value = false
  }
}
const askDeleteItem = (item) => {
  openMenuId.value = null
  deleteItemTarget.value = item
}
const confirmDeleteItem = async () => {
  const item = deleteItemTarget.value
  if (!item?.id) return
  itemBusy.value = true
  try {
    await deleteTeamPaymentItem(item.id)
    deleteItemTarget.value = null
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Remove Item', error.message)
  } finally {
    itemBusy.value = false
  }
}

const savePlayerAmount = async (row) => {
  playerAmountError.value = ''
  const amount = parseMoney(playerAmounts[row.id], { allowBlank: true })
  if (amount.error) {
    playerAmountError.value = amount.error
    return
  }
  editBusy.value = true
  try {
    await setTeamPlayerItemAmount(row.itemId, row.playerId, amount.value)
    editTarget.value = null
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Save Amount', error.message)
  } finally {
    editBusy.value = false
  }
}

const saveTeamAmount = async (teamId) => {
  teamAmountError.value = ''
  const draft = teamAmountDrafts[teamId] || {}
  const deposit = parseMoney(draft.depositAmount, { allowBlank: true })
  const full = parseMoney(draft.fullAmount, { allowBlank: true })
  if (deposit.error || full.error) {
    teamAmountError.value = deposit.error || full.error
    return
  }
  editBusy.value = true
  try {
    await setTournamentTeamAmounts(viewingAsTeamStore.selectedTournamentId, teamId, draft)
    teamAmountTarget.value = null
    await reload()
  } catch (error) {
    teamAmountError.value = error.message || 'Could not save this team amount.'
    notificationStore.error('Could Not Save Team Amount', error.message)
  } finally {
    editBusy.value = false
  }
}

const toggleMenu = (rowId, event) => {
  if (openMenuId.value === rowId) {
    openMenuId.value = null
    return
  }
  const rect = event?.currentTarget?.getBoundingClientRect?.()
  menuOpensUp.value = Boolean(rect && window.innerHeight - rect.bottom < 200)
  openMenuId.value = rowId
}
const onDocumentClick = (event) => {
  if (event.target.closest?.('.row-menu-root')) return
  openMenuId.value = null
}
const askRefund = (row) => {
  openMenuId.value = null
  refundTarget.value = row
}
const openEdit = (row) => {
  openMenuId.value = null
  if (kind.value === 'tournament') {
    if (!teamAmountDrafts[row.teamId]) {
      const override = status.teamAmounts.find(item => item.team_id === row.teamId)
      teamAmountDrafts[row.teamId] = {
        depositAmount: override?.deposit_amount == null ? '' : String(override.deposit_amount),
        fullAmount: override?.full_amount == null ? '' : String(override.full_amount)
      }
    }
    teamAmountError.value = ''
    teamAmountTarget.value = row
    return
  }
  if (playerAmounts[row.id] == null) {
    playerAmounts[row.id] = row.amountDue == null ? '' : String(row.amountDue)
  }
  editTarget.value = row
}
const payFromMenu = async (row, installments = false) => {
  openMenuId.value = null
  await pay(row, installments)
}
const payAllFromMenu = async (card) => {
  openMenuId.value = null
  await payAll(card)
}
const copyFromMenu = async (row) => {
  openMenuId.value = null
  await copyLink(row)
}
const cancelFromMenu = async (row) => {
  openMenuId.value = null
  await cancelPlan(row)
}

const existingPayLink = (row) => {
  if (!row?.payToken) return ''
  const path = kind.value === 'team' ? 'team' : 'tournament'
  return `${window.location.origin}/${path}/pay/${row.payToken}`
}

const confirmReturnedCheckout = async () => {
  const sessionId = String(route.query.session_id || '')
  if (!sessionId) return
  try {
    if (kind.value === 'team') {
      await confirmTeamCheckout({ sessionId, teamId: viewingAsTeamStore.selectedTeamId })
    } else if (kind.value === 'tournament') {
      await confirmTournamentCheckout({ sessionId, tournamentId: viewingAsTeamStore.selectedTournamentId })
    }
  } catch {
    // The webhook can still mark the items paid if this confirm call fails.
  }
}

const reload = async () => {
  loading.value = true
  errorMessage.value = ''
  try {
    await confirmReturnedCheckout()
    if (kind.value === 'team') {
      await teamMembership.load()
      const teamId = viewingAsTeamStore.selectedTeamId
      if (!teamId) {
        router.replace('/teams')
        return
      }
      const result = await loadTeamPayments(teamId)
      const checkout = teamMembership.isStaff ? result : await loadTeamCheckoutStatus(teamId)
      Object.assign(status, {
        connected: Boolean(checkout.connected),
        chargesEnabled: Boolean(checkout.chargesEnabled),
        stripeError: result.stripeError || '',
        canManageSetup: Boolean(result.canManageSetup),
        canRefund: Boolean(result.canRefund),
        canManageItems: Boolean(result.canManageItems),
        canCancelPlan: Boolean(result.canCancelPlan),
        items: result.items || [],
        payments: result.payments || []
      })
      syncDrafts()
    } else if (kind.value === 'tournament') {
      await tournamentMembership.load()
      const tournamentId = viewingAsTeamStore.selectedTournamentId
      if (!tournamentId) {
        router.replace('/tournaments')
        return
      }
      if (tournamentMembership.isPlayerSide || (!tournamentMembership.isTournamentStaff && !tournamentMembership.isStaff)) {
        router.replace('/home')
        return
      }
      const result = await loadTournamentPayments(tournamentId)
      const checkout = result.tournamentStaff ? result : await loadTournamentCheckoutStatus(tournamentId)
      Object.assign(status, {
        connected: Boolean(checkout.connected),
        chargesEnabled: Boolean(checkout.chargesEnabled),
        stripeError: result.stripeError || '',
        canManageSetup: Boolean(result.canManageSetup),
        canRefund: Boolean(result.canRefund),
        canManageItems: Boolean(result.canManageItems),
        tournamentStaff: Boolean(result.tournamentStaff),
        payableTeamIds: result.payableTeamIds || [],
        depositAmount: result.depositAmount,
        fullAmount: result.fullAmount,
        balanceDueDate: result.balanceDueDate,
        teamAmounts: result.teamAmounts || [],
        payments: result.payments || []
      })
      syncDrafts()
    } else {
      router.replace('/home')
      return
    }
  } catch (error) {
    errorMessage.value = error.message || 'Could not load payments.'
    status.payments = []
  } finally {
    loading.value = false
  }
}

const pay = async (row, installments = false) => {
  payingId.value = row.id
  let leaving = false
  try {
    const result = kind.value === 'team'
      ? await startTeamCheckout({ paymentId: row.id, installments })
      : await startTournamentCheckout({ paymentId: row.id })
    if (leaveForCheckout(result.url)) {
      leaving = true
      return
    }
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Start Checkout', error.message)
  } finally {
    if (!leaving) payingId.value = ''
  }
}

const payAll = async (card) => {
  const cardId = kind.value === 'team' ? card.playerId : card.teamId
  payingId.value = `all-${cardId}`
  let leaving = false
  try {
    const result = kind.value === 'team'
      ? await startTeamCheckout({
        payAll: true,
        teamId: viewingAsTeamStore.selectedTeamId,
        playerId: card.playerId
      })
      : await startTournamentCheckout({
        payAll: true,
        tournamentId: viewingAsTeamStore.selectedTournamentId,
        teamId: card.teamId
      })
    if (leaveForCheckout(result.url)) {
      leaving = true
      return
    }
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Start Checkout', error.message)
  } finally {
    if (!leaving) payingId.value = ''
  }
}

const cancelPlan = async (row) => {
  cancelBusy.value = true
  try {
    await cancelTeamInstallments(row.id)
    notificationStore.success('Installments cancelled', `${row.playerName} has no remaining monthly charges.`)
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Cancel Installments', error.message)
  } finally {
    cancelBusy.value = false
  }
}

const copyLink = async (row) => {
  const link = existingPayLink(row)
  if (!link) return
  try {
    await navigator.clipboard.writeText(link)
    notificationStore.success('Pay link copied', 'The pay link is on the clipboard.')
  } catch {
    notificationStore.error('Could Not Copy Link', 'The pay link could not be copied.')
  }
}

const confirmRefund = async () => {
  const row = refundTarget.value
  if (!row?.id) return
  refundBusy.value = true
  try {
    const result = kind.value === 'team'
      ? await refundTeamPayment(row.id)
      : await refundTournamentPayment(row.id)
    if (!result.refunded) {
      notificationStore.error('Could Not Refund', 'This payment could not be refunded.')
      return
    }
    notificationStore.success('Refunded', `${row.playerName} was refunded.`)
    refundTarget.value = null
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Refund', error.message)
  } finally {
    refundBusy.value = false
  }
}

const openDashboard = async () => {
  dashboardBusy.value = true
  try {
    const result = await openOwnDashboard()
    if (result.url) window.location.assign(result.url)
  } catch (error) {
    notificationStore.error('Could Not Open Stripe', error.message)
  } finally {
    dashboardBusy.value = false
  }
}

onMounted(() => {
  document.addEventListener('click', onDocumentClick)
  reload()
})
onUnmounted(() => {
  document.removeEventListener('click', onDocumentClick)
})
watch(() => [viewingAsTeamStore.selectedTeamId, viewingAsTeamStore.selectedTournamentId], () => reload())
</script>
