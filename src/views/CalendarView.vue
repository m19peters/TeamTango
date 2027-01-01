<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900">
    <!-- Header -->
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-3 md:py-4">
        <Breadcrumbs class="mb-1 md:mb-2" :parents="assignmentCrumbs" current="Calendar" />
        <div class="flex flex-col gap-3 lg:flex-row lg:items-end lg:justify-between">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Calendar</h1>
            <p class="text-sm text-gray-600 dark:text-gray-300">
              {{ canEditCalendar ? 'Enter games, practices, and other events, and mark host, travel, or unavailable dates' : 'Team schedule for your rostered teams' }}
            </p>
          </div>
          
          <div class="flex flex-col sm:flex-row sm:items-end gap-2">
            
            <div class="flex items-center gap-2">
              <div v-if="canEditCalendar" class="relative add-menu-root" ref="addMenuRef">
                <button
                  type="button"
                  class="btn btn-primary inline-flex items-center justify-center"
                  :disabled="!viewingAsTeamStore.selectedTeam"
                  :aria-expanded="showAddMenu"
                  aria-haspopup="menu"
                  @click="toggleAddMenu"
                >
                  + Add
                </button>
                <div
                  v-if="showAddMenu"
                  class="absolute left-0 sm:left-auto sm:right-0 mt-1 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg z-20 py-1"
                  role="menu"
                >
                  <button
                    type="button"
                    class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                    role="menuitem"
                    @click="chooseAdd('event')"
                  >
                    Event
                  </button>
                  <button
                    type="button"
                    class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                    role="menuitem"
                    @click="chooseAdd('availability')"
                  >
                    Availability
                  </button>
                </div>
              </div>
              <button
                type="button"
                class="btn btn-secondary inline-flex items-center justify-center"
                @click="showAdvancedFilters = !showAdvancedFilters"
              >
                <svg class="w-4 h-4 mr-2 shrink-0" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                  <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 6V4m0 2a2 2 0 100 4m0-4a2 2 0 110 4m-6 8a2 2 0 100-4m0 4a2 2 0 100 4m0-4v2m0-6V4m6 6v10m6-2a2 2 0 100-4m0 4a2 2 0 100 4m0-4v2m0-6V4" />
                </svg>
                Filters
              </button>
              <button
                v-if="canEditCalendar"
                type="button"
                class="btn btn-secondary text-sm"
                :disabled="!viewingAsTeamStore.selectedTeam"
                @click="openExportModal"
              >
                Export
              </button>
              <button
                v-else
                type="button"
                class="btn btn-secondary text-sm"
                :disabled="!viewingAsTeamStore.selectedTeam"
                @click="downloadPlayerCalendar"
              >
                Download calendar
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>

    <div v-if="showAdvancedFilters" class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
        <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-4">Filters</h3>
        <div class="grid grid-cols-1 md:grid-cols-4 gap-4">
          <div>
            <label for="event-type-filter" class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Event Type</label>
            <select id="event-type-filter" v-model="eventTypeFilter" class="input-field">
              <option value="">All Types</option>
              <option value="game">Game</option>
              <option value="practice">Practice</option>
              <option value="other">Other</option>
              <option value="available">Available to Host</option>
              <option value="travel">Available to Travel</option>
              <option value="unavailable">Unavailable</option>
            </select>
          </div>
        </div>
      </div>
    </div>

    <!-- Calendar Content -->
    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
      <div class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 mb-4">
        <div class="inline-flex rounded-lg border border-gray-200 dark:border-slate-600 overflow-hidden w-full sm:w-auto">
          <button
            type="button"
            class="flex-1 sm:flex-none px-4 py-2 text-sm font-medium"
            :class="viewMode === 'calendar' ? 'bg-primary-600 text-white' : 'bg-white dark:bg-slate-800 text-gray-700 dark:text-gray-200'"
            @click="viewMode = 'calendar'"
          >
            Calendar
          </button>
          <button
            type="button"
            class="flex-1 sm:flex-none px-4 py-2 text-sm font-medium"
            :class="viewMode === 'list' ? 'bg-primary-600 text-white' : 'bg-white dark:bg-slate-800 text-gray-700 dark:text-gray-200'"
            @click="viewMode = 'list'"
          >
            List
          </button>
        </div>
      </div>

      <!-- Calendar Navigation -->
      <div v-if="viewMode === 'calendar'" class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700 mb-6">
        <div class="flex items-center justify-between p-4 border-b border-gray-200 dark:border-slate-700">
          <button 
            @click="previousMonth"
            class="btn btn-ghost"
          >
            ← Previous
          </button>
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">
            {{ monthNames[currentMonth] }} {{ currentYear }}
          </h2>
          <button 
            @click="nextMonth"
            class="btn btn-ghost"
          >
            Next →
          </button>
        </div>

        <!-- Calendar Grid -->
        <div class="p-4">
          <!-- Days of week header -->
          <div class="grid grid-cols-7 gap-1 mb-2">
            <div 
              v-for="day in daysOfWeek" 
              :key="day"
              class="p-2 text-center text-xs font-medium text-gray-500 dark:text-gray-400"
            >
              {{ day }}
            </div>
          </div>

          <!-- Calendar days -->
          <div class="grid grid-cols-7 gap-1">
            <div 
              v-for="(day, index) in calendarDays" 
              :key="index"
              :class="[
                'p-2 min-h-[80px] border border-gray-200 dark:border-slate-600 rounded',
                day.isCurrentMonth ? 'bg-white dark:bg-slate-700' : 'bg-gray-50 dark:bg-slate-800',
                day.isToday ? 'ring-2 ring-primary-500' : ''
              ]"
            >
              <div v-if="day.day" class="h-full">
                <div :class="[
                  'text-sm font-medium mb-1',
                  day.isToday ? 'text-primary-600 dark:text-primary-400' : 'text-gray-900 dark:text-gray-100'
                ]">
                  {{ day.day }}
                </div>
                <div class="space-y-1">
                  <div 
                    v-for="event in day.events.slice(0, 2)" 
                    :key="event.kind + '-' + event.id"
                    :class="[
                      'text-xs p-1 rounded truncate cursor-pointer flex items-center justify-between group',
                      getEventTypeClass(event.type)
                    ]"
                    @click="handleEventClick(event)"
                  >
                    <span class="flex-1 truncate">
                      {{ eventChipLabel(event) }}
                    </span>
                    <!-- Desktop-only delete button -->
                    <button 
                      v-if="canEditCalendar"
                      @click.stop="deleteEvent(event)"
                      class="hidden md:block opacity-0 group-hover:opacity-100 ml-1 text-red-600 hover:text-red-800 transition-opacity"
                      title="Delete"
                    >
                      ×
                    </button>
                  </div>
                  <div 
                    v-if="day.events.length > 2" 
                    class="text-xs text-gray-500 dark:text-gray-400"
                  >
                    +{{ day.events.length - 2 }} more
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
        <div class="px-4 pb-4 flex flex-wrap gap-3 text-xs">
          <span class="px-2 py-1 rounded bg-purple-100 text-purple-800">Game</span>
          <span class="px-2 py-1 rounded bg-amber-100 text-amber-800">Practice</span>
          <span class="px-2 py-1 rounded bg-slate-200 text-slate-800">Other</span>
          <span class="px-2 py-1 rounded bg-green-100 text-green-800">Available to Host</span>
          <span class="px-2 py-1 rounded bg-blue-100 text-blue-800">Available to Travel</span>
          <span class="px-2 py-1 rounded bg-red-100 text-red-800">Unavailable</span>
        </div>
      </div>

      <!-- List view -->
      <div v-if="viewMode === 'list'" class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700 mb-6">
        <div class="p-4 border-b border-gray-200 dark:border-slate-700">
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">Event list</h3>
        </div>
        <div class="p-4">
          <div v-if="listEvents.length === 0" class="text-center py-8">
            <p class="text-gray-500 dark:text-gray-400">No events match this view</p>
            <div v-if="canEditCalendar" class="relative inline-block mt-4 add-menu-root">
              <button
                type="button"
                class="btn btn-primary"
                :disabled="!viewingAsTeamStore.selectedTeam"
                @click="toggleAddMenu"
              >
                + Add
              </button>
              <div
                v-if="showAddMenu"
                class="absolute left-1/2 -translate-x-1/2 mt-1 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg z-20 py-1 text-left"
                role="menu"
              >
                <button type="button" class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700" role="menuitem" @click="chooseAdd('event')">Event</button>
                <button type="button" class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700" role="menuitem" @click="chooseAdd('availability')">Availability</button>
              </div>
            </div>
          </div>
          <div v-else class="space-y-3">
            <div
              v-for="event in listEvents"
              :key="event.kind + '-' + event.id"
              class="flex flex-col sm:flex-row sm:items-center justify-between gap-3 p-3 bg-gray-50 dark:bg-slate-700 rounded-lg"
            >
              <div class="flex-1 min-w-0">
                <div class="flex flex-wrap items-center gap-2 mb-1">
                  <span class="text-xs px-2 py-1 rounded" :class="getEventTypeClass(event.type)">{{ eventTypeLabel(event) }}</span>
                  <h4 class="font-medium text-gray-900 dark:text-gray-100">{{ event.title }}</h4>
                </div>
                <p class="text-sm text-gray-600 dark:text-gray-400">
                  {{ event.formattedDate }}
                  <span v-if="event.displayTime && event.displayTime !== 'No time specified'"> at {{ event.displayTime }}</span>
                  <span v-if="event.duration && event.displayTime !== 'All Day' && event.type !== 'travel' && event.kind !== 'game'"> ({{ event.duration }}h)</span>
                </p>
                <p v-if="event.kind === 'game'" class="text-xs text-gray-500 dark:text-gray-400">
                  <span v-if="event.type === 'game'">{{ event.home_or_away === 'away' ? 'Away' : 'Home' }}</span>
                  <span v-if="event.duration_minutes">{{ event.type === 'game' ? ', ' : '' }}{{ event.duration_minutes }} min</span>
                  <span v-if="event.location">, {{ event.location }}</span>
                </p>
                <p v-if="event.tournament_event_id" class="text-xs text-primary-700 dark:text-primary-300">{{ tournamentGameLabel(event) }}</p>
                <p v-if="formatOutcome(event)" class="text-sm font-medium text-gray-800 dark:text-gray-100 mt-1">
                  {{ formatOutcome(event) }}
                </p>
                <p class="text-xs text-gray-500 dark:text-gray-400">{{ event.team }}</p>
              </div>
              <div v-if="canEditCalendar" class="flex flex-wrap gap-2">
                <button
                  v-if="event.kind === 'game' && event.type === 'game'"
                  @click="recordOutcome(event)"
                  class="btn btn-secondary text-xs px-2 py-1"
                >
                  Record outcome
                </button>
                <button 
                  v-if="!event.tournament_event_id"
                  @click="editEvent(event)"
                  class="btn btn-secondary text-xs px-2 py-1"
                >
                  Edit
                </button>
                <button 
                  v-if="!event.tournament_event_id"
                  @click="deleteEvent(event)"
                  class="btn text-xs px-2 py-1 bg-red-100 text-red-700 hover:bg-red-200 dark:bg-red-900 dark:text-red-200 dark:hover:bg-red-800"
                >
                  Delete
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>

      <!-- Upcoming Events -->
      <div v-if="viewMode === 'calendar'" class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700">
        <div class="p-4 border-b border-gray-200 dark:border-slate-700">
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">Upcoming events and availability</h3>
        </div>
        <div class="p-4">
          <div v-if="upcomingEvents.length === 0" class="text-center py-8">
            <svg class="w-12 h-12 mx-auto mb-4 text-gray-300 dark:text-gray-600" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z" />
            </svg>
            <p class="text-gray-500 dark:text-gray-400">No upcoming events or availability</p>
            <div v-if="canEditCalendar" class="relative inline-block mt-4 add-menu-root">
              <button
                type="button"
                class="btn btn-primary"
                :disabled="!viewingAsTeamStore.selectedTeam"
                @click="toggleAddMenu"
              >
                + Add
              </button>
              <div
                v-if="showAddMenu"
                class="absolute left-1/2 -translate-x-1/2 mt-1 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg z-20 py-1 text-left"
                role="menu"
              >
                <button type="button" class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700" role="menuitem" @click="chooseAdd('event')">Event</button>
                <button type="button" class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700" role="menuitem" @click="chooseAdd('availability')">Availability</button>
              </div>
            </div>
          </div>

          <div v-else class="space-y-3">
            <div 
              v-for="event in upcomingEvents.slice(0, 12)" 
              :key="event.kind + '-' + event.id"
              class="flex flex-col sm:flex-row sm:items-center justify-between gap-3 p-3 bg-gray-50 dark:bg-slate-700 rounded-lg"
            >
              <div class="flex-1">
                <h4 class="font-medium text-gray-900 dark:text-gray-100">{{ event.title }}</h4>
                <p class="text-sm text-gray-600 dark:text-gray-400">
                  {{ event.formattedDate }}
                  <span v-if="event.displayTime && event.displayTime !== 'No time specified'"> at {{ event.displayTime }}</span>
                  <span v-if="event.duration && event.displayTime !== 'All Day' && event.type !== 'travel' && event.kind !== 'game'"> ({{ event.duration }}h)</span>
                </p>
                <p v-if="event.kind === 'game'" class="text-xs text-gray-500 dark:text-gray-400">
                  <span v-if="event.type === 'game'">{{ event.home_or_away === 'away' ? 'Away' : 'Home' }}</span>
                  <span v-if="event.duration_minutes">{{ event.type === 'game' ? ', ' : '' }}{{ event.duration_minutes }} min</span>
                  <span v-if="event.location">, {{ event.location }}</span>
                </p>
                <p v-if="event.tournament_event_id" class="text-xs text-primary-700 dark:text-primary-300">{{ tournamentGameLabel(event) }}</p>
                <p v-if="formatOutcome(event)" class="text-sm font-medium text-gray-800 dark:text-gray-100 mt-1">
                  {{ formatOutcome(event) }}
                </p>
                <p class="text-xs text-gray-500 dark:text-gray-400">{{ event.team }}</p>
              </div>
              <div v-if="canEditCalendar" class="flex flex-wrap gap-2">
                <button
                  v-if="event.kind === 'game' && event.type === 'game'"
                  @click="recordOutcome(event)"
                  class="btn btn-secondary text-xs px-2 py-1"
                >
                  Record outcome
                </button>
                <button 
                  v-if="!event.tournament_event_id"
                  @click="editEvent(event)"
                  class="btn btn-secondary text-xs px-2 py-1"
                >
                  Edit
                </button>
                <button 
                  v-if="!event.tournament_event_id"
                  @click="deleteEvent(event)"
                  class="btn text-xs px-2 py-1 bg-red-100 text-red-700 hover:bg-red-200 dark:bg-red-900 dark:text-red-200 dark:hover:bg-red-800"
                >
                  Delete
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>

    <ScheduleExportModal v-if="showExportModal" @close="closeExportModal" />

    <!-- Add/Edit Game Modal -->
    <div v-if="showGameModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="closeGameModal">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md md:max-w-lg w-full max-h-[85vh] overflow-hidden shadow-2xl flex flex-col">
        <div class="px-6 pt-5">
          <Breadcrumbs class="mb-3" :parents="editorCrumbs(closeGameModal)" :current="gameModalTitle" testid="modal-breadcrumbs" />
          <div class="flex items-center justify-between mb-4">
            <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">
              {{ gameModalTitle }}
            </h3>
            <button @click="closeGameModal" class="text-gray-400 hover:text-gray-600 dark:text-gray-500 dark:hover:text-gray-300">
              <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
              </svg>
            </button>
          </div>
        </div>
          <form novalidate @submit.prevent="saveGame" class="flex flex-col min-h-0 flex-1">
            <div class="px-6 space-y-4 overflow-y-auto min-h-0">
            <div>
              <FormLabel html-for="scheduled-event-type" required>Event type</FormLabel>
              <select id="scheduled-event-type" v-model="gameForm.eventType" class="input-field" :disabled="recordingOutcome">
                <option value="game">Game</option>
                <option value="practice">Practice</option>
                <option value="other">Other</option>
              </select>
            </div>
            <div v-if="gameForm.eventType === 'game'">
              <OpponentLookup
                :team-id="viewingAsTeamStore.selectedTeamId"
                :query="gameForm.opponentName"
                :selected-team="selectedOpponent"
                :creating="creatingOpponent"
                :create-name="gameForm.createName"
                :create-email="gameForm.contactEmail"
                :disabled="recordingOutcome"
                @update:query="gameForm.opponentName = $event"
                @update:create-name="gameForm.createName = $event"
                @update:create-email="gameForm.contactEmail = $event"
                @select="onOpponentSelected"
                @create="onCreateOpponent"
              />
            </div>
            <div v-if="inviteLink" class="rounded-lg border border-gray-200 dark:border-slate-600 p-3 space-y-2" data-testid="opponent-invite-link">
              <p class="text-sm text-gray-700 dark:text-gray-200">Share this invite link. TeamTango does not send the email.</p>
              <p class="text-xs break-all text-gray-700 dark:text-gray-200">{{ inviteLink }}</p>
              <button type="button" class="btn btn-secondary text-sm" data-testid="copy-opponent-invite" @click="copyInviteLink">Copy link</button>
            </div>
            <div v-if="gameForm.eventType !== 'game'">
              <FormLabel :required="gameForm.eventType === 'other'">Title</FormLabel>
              <input v-model="gameForm.title" type="text" maxlength="120" class="input-field" :placeholder="gameForm.eventType === 'practice' ? 'Practice' : 'Event title'" />
            </div>
            <div>
              <FormLabel required>Date</FormLabel>
              <input v-model="gameForm.date" type="date" class="input-field" :disabled="recordingOutcome" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Time</label>
              <input v-model="gameForm.time" type="time" class="input-field" :disabled="recordingOutcome" />
            </div>
            <div class="grid grid-cols-2 gap-4">
              <div v-if="gameForm.eventType === 'game'">
                <FormLabel required>Home or Away</FormLabel>
                <select v-model="gameForm.homeOrAway" class="input-field" :disabled="recordingOutcome">
                  <option value="home">Home</option>
                  <option value="away">Away</option>
                </select>
              </div>
              <div :class="gameForm.eventType === 'game' ? '' : 'col-span-2'">
                <FormLabel required>Duration (minutes)</FormLabel>
                <input v-model.number="gameForm.durationMinutes" type="number" min="1" max="720" class="input-field" :disabled="recordingOutcome" />
              </div>
            </div>
            <div>
              <FormLabel>Location</FormLabel>
              <LocationSearch v-model="gameForm.location" :disabled="recordingOutcome" require-place @place="onGamePlace" @unavailable="gamePlacesReady = false" />
            </div>
            <div v-if="gameForm.eventType === 'game'" class="space-y-4 rounded-lg border border-gray-200 dark:border-slate-600 p-3">
              <p class="text-sm font-medium text-gray-700 dark:text-gray-300">Game outcome</p>
              <div>
                <label for="game-outcome" class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Result</label>
                <select id="game-outcome" v-model="gameForm.outcome" class="input-field">
                  <option value="">Not recorded</option>
                  <option value="win">Win</option>
                  <option value="loss">Loss</option>
                  <option value="tie">Tie</option>
                </select>
              </div>
              <div class="grid grid-cols-2 gap-4">
                <div>
                  <label for="team-score" class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Our score</label>
                  <input id="team-score" v-model="gameForm.teamScore" type="number" min="0" class="input-field" placeholder="Optional" />
                </div>
                <div>
                  <label for="opponent-score" class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Opponent score</label>
                  <input id="opponent-score" v-model="gameForm.opponentScore" type="number" min="0" class="input-field" placeholder="Optional" />
                </div>
              </div>
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Notes</label>
              <textarea v-model="gameForm.notes" rows="2" class="input-field" placeholder="Tournament or other details" :disabled="recordingOutcome"></textarea>
            </div>
            <FormError :message="gameFormError" testid="calendar-event-error" />
            </div>
            <div class="flex space-x-3 p-6 border-t border-gray-200 dark:border-slate-700">
              <button type="button" @click="closeGameModal" class="btn btn-secondary flex-1">{{ inviteLink ? 'Done' : 'Cancel' }}</button>
              <button v-if="!inviteLink" type="submit" :disabled="loading" class="btn btn-primary flex-1">
                {{ loading ? 'Saving...' : (recordingOutcome ? 'Save outcome' : (editingGame ? 'Update event' : 'Add event')) }}
              </button>
            </div>
          </form>
      </div>
    </div>

    <!-- Add/Edit Availability Modal -->
    <div v-if="showAddAvailabilityModal || (editingEvent && editingEvent.kind !== 'game')" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="closeModal">
              <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full max-h-[85vh] overflow-y-auto shadow-2xl">
        <div class="p-6">
          <Breadcrumbs class="mb-3" :parents="editorCrumbs(closeModal)" :current="editingEvent ? 'Edit event' : 'Add availability'" testid="modal-breadcrumbs" />
          <div class="flex items-center justify-between mb-6">
            <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">
              {{ editingEvent ? 'Edit event' : 'Add availability' }}
            </h3>
            <button 
              @click="closeModal"
              class="text-gray-400 hover:text-gray-600 dark:text-gray-500 dark:hover:text-gray-300"
            >
              <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
              </svg>
            </button>
          </div>

          <form novalidate @submit.prevent="saveEvent" class="space-y-4">
            <!-- Team Display -->
            <div v-if="viewingAsTeamStore.selectedTeam" class="bg-gray-50 dark:bg-slate-700 rounded-lg p-4">
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Team</label>
              <div class="flex items-center space-x-3">
                <div class="flex-shrink-0">
                  <div v-if="viewingAsTeamStore.selectedTeam.logo_url" 
                       class="w-8 h-8 rounded-full overflow-hidden border border-gray-200 dark:border-slate-600">
                    <img :src="viewingAsTeamStore.selectedTeam.logo_url" 
                         :alt="`${viewingAsTeamStore.selectedTeam.name} logo`" 
                         class="w-full h-full object-cover">
                  </div>
                  <div v-else 
                       class="w-8 h-8 rounded-full bg-gradient-to-br from-primary-500 to-primary-600 flex items-center justify-center text-white text-xs font-bold">
                    {{ viewingAsTeamStore.selectedTeam.name.charAt(0).toUpperCase() }}
                  </div>
                </div>
                <div>
                  <div class="font-medium text-gray-900 dark:text-gray-100">{{ viewingAsTeamStore.selectedTeam.name }}</div>
                  <div class="text-xs text-gray-500 dark:text-gray-400">
                    {{ [viewingAsTeamStore.selectedTeam.sport?.name, viewingAsTeamStore.selectedTeam.age_group, genderLabel(viewingAsTeamStore.selectedTeam.gender)].filter(Boolean).join(', ') }}
                  </div>
                </div>
              </div>
            </div>

            <div>
              <FormLabel required>Type</FormLabel>
              <select v-model="eventForm.type" class="input-field" @change="resetFormForType">
                <option value="available">Available to Host</option>
                <option value="travel">Available to Travel</option>
                <option value="unavailable">Unavailable</option>
              </select>
            </div>

            <!-- Date Selection -->
            <div>
              <FormLabel required>{{ eventForm.type === 'travel' ? 'Date(s)' : 'Date' }}</FormLabel>
              
              <!-- Quick Weekend Buttons for Travel -->
              <div v-if="eventForm.type === 'travel'" class="mb-3">
                <p class="text-xs text-gray-500 dark:text-gray-400 mb-2">Quick Actions:</p>
                <div class="flex flex-wrap gap-2">
                  <button 
                    type="button"
                    @click="addEveryWeekendThisMonth"
                    class="btn btn-secondary text-xs px-3 py-1"
                  >
                    All Weekends This Month
                  </button>
                </div>
              </div>

              <div class="grid grid-cols-2 gap-4">
                <div>
                  <div class="relative">
                    <input
                      v-model="eventForm.startDate"
                      type="date"
                      :min="getTodayDate()"
                      class="input-field pr-10 cursor-pointer"
                      autocomplete="off"
                      @click="focusDateInput"
                    />
                    <div class="absolute inset-y-0 right-0 flex items-center pr-3 pointer-events-none">
                      <svg class="w-4 h-4 text-gray-400" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z" />
                      </svg>
                    </div>
                  </div>
                  <!-- Quick date buttons -->
                  <div class="flex flex-wrap gap-1 mt-2">
                    <button 
                      type="button"
                      @click="setDateToday"
                      class="text-xs px-2 py-1 bg-gray-100 dark:bg-slate-700 text-gray-600 dark:text-gray-300 rounded hover:bg-gray-200 dark:hover:bg-slate-600 transition-colors"
                    >
                      Today
                    </button>
                    <button 
                      type="button"
                      @click="setDateTomorrow"
                      class="text-xs px-2 py-1 bg-gray-100 dark:bg-slate-700 text-gray-600 dark:text-gray-300 rounded hover:bg-gray-200 dark:hover:bg-slate-600 transition-colors"
                    >
                      Tomorrow
                    </button>
                    <button 
                      type="button"
                      @click="setDateNextWeekend"
                      class="text-xs px-2 py-1 bg-gray-100 dark:bg-slate-700 text-gray-600 dark:text-gray-300 rounded hover:bg-gray-200 dark:hover:bg-slate-600 transition-colors"
                    >
                      Next Weekend
                    </button>
                  </div>
                </div>
                <div v-if="eventForm.type === 'travel' || eventForm.type === 'available'">
                  <label class="block text-xs text-gray-500 dark:text-gray-400 mb-1">End Date (Optional)</label>
                  <div class="relative">
                    <input
                      v-model="eventForm.endDate"
                      type="date"
                      class="input-field pr-10 cursor-pointer"
                      :min="eventForm.startDate || getTodayDate()"
                      autocomplete="off"
                      @click="focusDateInput"
                    />
                    <div class="absolute inset-y-0 right-0 flex items-center pr-3 pointer-events-none">
                      <svg class="w-4 h-4 text-gray-400" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z" />
                      </svg>
                    </div>
                  </div>
                  <p class="text-xs text-gray-500 dark:text-gray-400 mt-1">
                    Creates individual entries for each date
                  </p>
                </div>
              </div>

              <!-- Selected Dates Preview -->
              <div v-if="selectedDatesPreview.length > 1" class="mt-3 p-3 bg-blue-50 dark:bg-blue-900/20 rounded-lg">
                <p class="text-sm font-medium text-blue-800 dark:text-blue-200 mb-2">
                  Will create {{ selectedDatesPreview.length }} availability entries:
                </p>
                <div class="flex flex-wrap gap-1">
                  <span 
                    v-for="date in selectedDatesPreview.slice(0, 10)" 
                    :key="date"
                    class="text-xs bg-blue-100 dark:bg-blue-800 text-blue-800 dark:text-blue-200 px-2 py-1 rounded"
                  >
                    {{ formatDateShort(date) }}
                  </span>
                  <span v-if="selectedDatesPreview.length > 10" class="text-xs text-blue-600 dark:text-blue-400">
                    +{{ selectedDatesPreview.length - 10 }} more
                  </span>
                </div>
              </div>
            </div>

            <!-- Time Selection - Only for Host Availability -->
            <div v-if="eventForm.type === 'available'">
              <div class="flex items-center space-x-3 mb-3">
                <input
                  v-model="eventForm.allDay"
                  type="checkbox"
                  id="allDay"
                  class="rounded border-gray-300 text-primary-600 focus:ring-primary-500"
                />
                <label for="allDay" class="text-sm font-medium text-gray-700 dark:text-gray-300">
                  All Day Availability
                </label>
              </div>

              <div v-if="!eventForm.allDay" class="grid grid-cols-2 gap-4">
                <div>
                  <FormLabel required>Start Time</FormLabel>
                  <div class="relative">
                    <input
                      v-model="eventForm.time"
                      type="time"
                      class="input-field pr-10 cursor-pointer"
                      autocomplete="off"
                      @click="focusTimeInput"
                    />
                    <div class="absolute inset-y-0 right-0 flex items-center pr-3 pointer-events-none">
                      <svg class="w-4 h-4 text-gray-400" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z" />
                      </svg>
                    </div>
                  </div>
                  <!-- Quick time buttons -->
                  <div class="flex flex-wrap gap-1 mt-2">
                    <button 
                      type="button"
                      @click="setTime('09:00')"
                      class="text-xs px-2 py-1 bg-gray-100 dark:bg-slate-700 text-gray-600 dark:text-gray-300 rounded hover:bg-gray-200 dark:hover:bg-slate-600 transition-colors"
                    >
                      9 AM
                    </button>
                    <button 
                      type="button"
                      @click="setTime('10:00')"
                      class="text-xs px-2 py-1 bg-gray-100 dark:bg-slate-700 text-gray-600 dark:text-gray-300 rounded hover:bg-gray-200 dark:hover:bg-slate-600 transition-colors"
                    >
                      10 AM
                    </button>
                    <button 
                      type="button"
                      @click="setTime('14:00')"
                      class="text-xs px-2 py-1 bg-gray-100 dark:bg-slate-700 text-gray-600 dark:text-gray-300 rounded hover:bg-gray-200 dark:hover:bg-slate-600 transition-colors"
                    >
                      2 PM
                    </button>
                    <button 
                      type="button"
                      @click="setTime('18:00')"
                      class="text-xs px-2 py-1 bg-gray-100 dark:bg-slate-700 text-gray-600 dark:text-gray-300 rounded hover:bg-gray-200 dark:hover:bg-slate-600 transition-colors"
                    >
                      6 PM
                    </button>
                    <button 
                      type="button"
                      @click="setTime('19:00')"
                      class="text-xs px-2 py-1 bg-gray-100 dark:bg-slate-700 text-gray-600 dark:text-gray-300 rounded hover:bg-gray-200 dark:hover:bg-slate-600 transition-colors"
                    >
                      7 PM
                    </button>
                  </div>
                </div>

                <div>
                  <FormLabel required>Duration (hours)</FormLabel>
                  <select v-model="eventForm.duration" class="input-field">
                    <option value="1">1 hour</option>
                    <option value="1.5">1.5 hours</option>
                    <option value="2">2 hours</option>
                    <option value="2.5">2.5 hours</option>
                    <option value="3">3 hours</option>
                    <option value="4">4 hours</option>
                    <option value="6">6 hours</option>
                    <option value="8">8 hours</option>
                  </select>
                </div>
              </div>
            </div>

            <FormError :message="availabilityFormError" testid="calendar-availability-error" />

            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Notes (Optional)</label>
              <textarea
                v-model="eventForm.notes"
                rows="3"
                class="input-field"
                placeholder="Additional information..."
              ></textarea>
            </div>

            <div class="flex space-x-3 pt-4 pb-4">
              <button 
                type="button"
                @click="closeModal"
                class="btn btn-secondary flex-1"
              >
                Cancel
              </button>
              <button 
                type="submit"
                :disabled="loading"
                class="btn btn-primary flex-1"
              >
                {{ loading ? 'Saving...' : (editingEvent ? 'Update' : 'Add') }}
              </button>
            </div>
          </form>
        </div>
      </div>
    </div>

    <!-- Event Detail Modal (Mobile-First) -->
    <div v-if="showEventDetailModal && selectedEventForDetail" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="closeEventDetailModal">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-sm w-full shadow-2xl">
        <div class="p-6">
          <Breadcrumbs class="mb-3" :parents="[{ label: 'Calendar', onClick: closeEventDetailModal }]" current="Event details" testid="modal-breadcrumbs" />
          <div class="flex items-center justify-between mb-4">
            <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">Event details</h3>
            <button 
              @click="closeEventDetailModal"
              class="text-gray-400 hover:text-gray-600 dark:hover:text-gray-300"
            >
              <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
              </svg>
            </button>
          </div>

          <div class="space-y-4">
            <!-- Event Type -->
            <div>
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Type</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">
                {{ eventTypeLabel(selectedEventForDetail) }}
              </p>
            </div>

            <div v-if="selectedEventForDetail.kind === 'game' && selectedEventForDetail.type === 'game'">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Opponent</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">{{ selectedEventForDetail.opponent_name }}</p>
            </div>

            <div v-if="selectedEventForDetail.tournament_event_id">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Tournament game</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">{{ gameTypeLabel(selectedEventForDetail.game_type) }}</p>
            </div>

            <div v-if="selectedEventForDetail.kind === 'game' && selectedEventForDetail.type !== 'game'">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Title</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">{{ selectedEventForDetail.title }}</p>
            </div>

            <div v-if="formatOutcome(selectedEventForDetail)">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Outcome</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">{{ formatOutcome(selectedEventForDetail) }}</p>
            </div>

            <div v-if="selectedEventForDetail.kind === 'game' && selectedEventForDetail.location">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Location</p>
              <a
                v-if="eventDirectionsUrl"
                :href="eventDirectionsUrl"
                target="_blank"
                rel="noopener noreferrer"
                class="inline-block text-lg text-primary-700 dark:text-primary-300 underline underline-offset-2"
              >
                {{ selectedEventForDetail.location }}
              </a>
              <p v-else class="text-lg text-gray-900 dark:text-gray-100">{{ selectedEventForDetail.location }}</p>
              <p v-if="eventDirectionsUrl" class="text-sm text-gray-500 dark:text-gray-400">Directions</p>
            </div>

            <!-- Date -->
            <div>
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Date</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">
                {{ formatCalendarDate(selectedEventForDetail.date, {
                  weekday: 'long',
                  year: 'numeric',
                  month: 'long',
                  day: 'numeric'
                }) }}
              </p>
            </div>

            <!-- Time -->
            <div v-if="selectedEventForDetail.time">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Time</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">
                {{ formatClockTime(selectedEventForDetail.time) }}
                <span v-if="selectedEventForDetail.duration && selectedEventForDetail.type !== 'travel'">
                  ({{ selectedEventForDetail.duration }}h)
                </span>
              </p>
            </div>
            <div v-else-if="selectedEventForDetail.all_day">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Time</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">All Day</p>
            </div>

            <!-- Notes -->
            <div v-if="selectedEventForDetail.notes">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Notes</p>
              <p class="text-gray-900 dark:text-gray-100">{{ selectedEventForDetail.notes }}</p>
            </div>

            <!-- Team -->
            <div>
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Team</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">{{ selectedEventForDetail.team }}</p>
            </div>
          </div>

          <!-- Action Buttons -->
          <div class="flex space-x-3 pt-6">
            <button 
              @click="closeEventDetailModal"
              class="btn btn-secondary flex-1"
            >
              Close
            </button>
            <button
              v-if="canEditCalendar && selectedEventForDetail.kind === 'game' && selectedEventForDetail.type === 'game'"
              @click="openFromDetail(recordOutcome)"
              class="btn btn-secondary flex-1"
            >
              Outcome
            </button>
            <button 
              v-if="canEditCalendar && !selectedEventForDetail.tournament_event_id"
              @click="openFromDetail(editEvent)"
              class="btn btn-primary flex-1"
            >
              Edit
            </button>
            <button 
              v-if="canEditCalendar && !selectedEventForDetail.tournament_event_id"
              @click="deleteEvent(selectedEventForDetail)"
              class="btn text-sm px-3 py-2 bg-red-100 text-red-700 hover:bg-red-200 dark:bg-red-900 dark:text-red-200 dark:hover:bg-red-800 rounded-lg font-medium transition-colors"
            >
              Delete
            </button>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, reactive, computed, onMounted, onUnmounted, watch } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useScheduleStore } from '../stores/schedule.js'
import { startSessionCheck } from '../utils/session.js'
import { useNotificationStore } from '../stores/notifications.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import ScheduleExportModal from '../components/ScheduleExportModal.vue'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import LocationSearch from '../components/LocationSearch.vue'
import OpponentLookup from '../components/OpponentLookup.vue'
import { useProfileStore } from '../stores/profile.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { gameTypeLabel } from '../stores/tournamentManage.js'
import { buildIcs, downloadExport } from '../utils/scheduleExport.js'
import { directionsUrl } from '../utils/mapsNavigation.js'
import { useRosterStore } from '../stores/roster.js'
import { genderLabel } from '../data/teamGender.js'
import { formatClockTime } from '../utils/clockTime.js'
import { formatCalendarDate, parseCalendarDate } from '../utils/calendarDate.js'
import FormError from '../components/FormError.vue'
import FormLabel from '../components/FormLabel.vue'
import { supabase } from '../config/supabase.js'
import { resolveRecentGameResult } from '../utils/gameResult.js'

const teamStore = useTeamStore()
const scheduleStore = useScheduleStore()
const notificationStore = useNotificationStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const profileStore = useProfileStore()
const rosterStore = useRosterStore()
const teamMembership = useTeamMembershipStore()
const canEditCalendar = computed(() => teamMembership.isStaff)

const showAddAvailabilityModal = ref(false)
const showGameModal = ref(false)
const showExportModal = ref(false)
const showAddMenu = ref(false)
const addMenuRef = ref(null)
const showAdvancedFilters = ref(false)
const viewMode = ref('calendar')
const eventTypeFilter = ref('')
const editingEvent = ref(null)
const editingGame = ref(null)
const recordingOutcome = ref(false)
const showEventDetailModal = ref(false)
const selectedEventForDetail = ref(null)
const currentDate = ref(new Date())
const events = ref([])
const loading = ref(false)
const gameForm = reactive({
  eventType: 'game',
  title: '',
  opponentName: '',
  opponentTeamId: '',
  createUnofficial: false,
  createName: '',
  contactEmail: '',
  date: '',
  time: '',
  homeOrAway: 'home',
  durationMinutes: 60,
  location: '',
  notes: '',
  outcome: '',
  teamScore: '',
  opponentScore: ''
})
const selectedOpponent = ref(null)
const creatingOpponent = ref(false)
const inviteLink = ref('')

// Use teams from store
const teams = computed(() => teamStore.userTeams)

const eventForm = reactive({
  teamId: '',
  type: 'available',
  startDate: '',
  endDate: '',
  time: '',
  duration: '2',
  allDay: false,
  notes: ''
})

// Watch for team changes and update form
watch(() => viewingAsTeamStore.selectedTeamId, (newTeamId) => {
  // Only update if we have a valid team ID, don't clear it if it becomes null temporarily
  if (newTeamId) {
    eventForm.teamId = newTeamId
  }
}, { immediate: true })

// Calendar related computed properties
const currentMonth = computed(() => currentDate.value.getMonth())
const currentYear = computed(() => currentDate.value.getFullYear())

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
]

const daysInMonth = computed(() => new Date(currentYear.value, currentMonth.value + 1, 0).getDate())
const firstDayOfMonth = computed(() => new Date(currentYear.value, currentMonth.value, 1).getDay())

const daysOfWeek = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']

const calendarDays = computed(() => {
  const days = []
  
  // Add empty cells for days before the first day of the month
  for (let i = 0; i < firstDayOfMonth.value; i++) {
    days.push({ day: null, isCurrentMonth: false, events: [] })
  }
  
  // Add days of the current month
  for (let day = 1; day <= daysInMonth.value; day++) {
    const dateStr = `${currentYear.value}-${String(currentMonth.value + 1).padStart(2, '0')}-${String(day).padStart(2, '0')}`
    const dayEvents = filteredEvents.value.filter(event => event.date === dateStr)
    
    days.push({
      day,
      isCurrentMonth: true,
      date: dateStr,
      events: dayEvents,
      isToday: new Date().toDateString() === new Date(currentYear.value, currentMonth.value, day).toDateString()
    })
  }
  
  return days
})

const filteredEvents = computed(() => {
  if (!eventTypeFilter.value) return events.value
  return events.value.filter(event => event.type === eventTypeFilter.value)
})

const formatEventForList = (event) => ({
  ...event,
  formattedDate: formatCalendarDate(event.date),
  displayTime: event.time ? formatClockTime(event.time) : (event.all_day ? 'All Day' : 'No time specified')
})

const listEvents = computed(() => {
  return [...filteredEvents.value]
    .sort((a, b) => {
      const dateCmp = String(a.date).localeCompare(String(b.date))
      if (dateCmp !== 0) return dateCmp
      return String(a.time || '').localeCompare(String(b.time || ''))
    })
    .map(formatEventForList)
})

const upcomingEvents = computed(() => {
  // Get today's date at midnight for proper comparison
  const today = new Date()
  today.setHours(0, 0, 0, 0)
  
  return filteredEvents.value
    .filter(event => {
      const eventDate = parseCalendarDate(event.date) || new Date(event.date)
      eventDate.setHours(0, 0, 0, 0)
      return eventDate >= today
    })
    .sort((a, b) => (parseCalendarDate(a.date) || new Date(a.date)) - (parseCalendarDate(b.date) || new Date(b.date)))
    .map(formatEventForList)
})

// Computed property for date range preview
const selectedDatesPreview = computed(() => {
  if (!eventForm.startDate) return []
  
  // Parse dates without timezone conversion
  const parseDate = (dateStr) => {
    const [year, month, day] = dateStr.split('-').map(Number)
    return new Date(year, month - 1, day)
  }
  
  const formatDate = (date) => {
    const y = date.getFullYear()
    const m = String(date.getMonth() + 1).padStart(2, '0')
    const d = String(date.getDate()).padStart(2, '0')
    return `${y}-${m}-${d}`
  }
  
  const startDate = parseDate(eventForm.startDate)
  const endDate = eventForm.endDate ? parseDate(eventForm.endDate) : startDate
  
  const dates = []
  let current = new Date(startDate)
  
  // Special handling for weekend-only selections (when using quick weekend buttons)
  const isWeekendOnlySelection = eventForm.type === 'travel' && 
                                 eventForm.endDate && 
                                 eventForm.startDate !== eventForm.endDate &&
                                 isLikelyWeekendSelection(eventForm.startDate, eventForm.endDate)
  
  console.log('Preview - isWeekendOnlySelection:', isWeekendOnlySelection)
  console.log('Preview - start:', eventForm.startDate, 'end:', eventForm.endDate)
  
  while (current <= endDate) {
    const currentDateStr = formatDate(current)
    
    if (isWeekendOnlySelection) {
      const dayOfWeek = current.getDay()
      // Only include Friday (5), Saturday (6), and Sunday (0)
      if (dayOfWeek === 5 || dayOfWeek === 6 || dayOfWeek === 0) {
        dates.push(currentDateStr)
      }
    } else {
      // For single dates or host availability, include all dates
      dates.push(currentDateStr)
    }
    current.setDate(current.getDate() + 1)
  }
  
  console.log('Preview - selected dates:', dates)
  return dates
})

// Helper function to detect if this is likely a weekend-only selection
const isLikelyWeekendSelection = (startDateStr, endDateStr) => {
  // Parse dates without timezone conversion
  const parseDate = (dateStr) => {
    const [year, month, day] = dateStr.split('-').map(Number)
    return new Date(year, month - 1, day)
  }
  
  const startDate = parseDate(startDateStr)
  const endDate = parseDate(endDateStr)
  const daysDiff = Math.ceil((endDate - startDate) / (1000 * 60 * 60 * 24))
  
  // If the selection spans more than 7 days, it's likely a month-wide weekend selection
  // Or if it starts on a Friday, it's likely a weekend selection
  return daysDiff > 7 || startDate.getDay() === 5
}

const { assignmentCrumbs } = usePageBreadcrumbs()
const detailReturnEvent = ref(null)

const closeModal = () => {
  detailReturnEvent.value = null
  showAddAvailabilityModal.value = false
  editingEvent.value = null
  availabilityFormError.value = ''
  resetForm()
}

const resetForm = () => {
  Object.keys(eventForm).forEach(key => {
    if (key === 'type') {
      eventForm[key] = 'available'
    } else if (key === 'duration') {
      eventForm[key] = '2'
    } else if (key === 'allDay') {
      eventForm[key] = false
    } else {
      eventForm[key] = ''
    }
  })
}

const getTodayDate = () => {
  return new Date().toISOString().split('T')[0]
}

const openAddAvailabilityModal = () => {
  closeAddMenu()
  editingEvent.value = null
  // Reset the form first
  resetFormForType()
  // Set today as default start date
  eventForm.startDate = getTodayDate()
  // Ensure team ID is set from the selected viewing team
  eventForm.teamId = viewingAsTeamStore.selectedTeamId || ''
  // Open the modal
  showAddAvailabilityModal.value = true
}

// Helper functions for quick date/time selection
const focusDateInput = (event) => {
  try {
    event.target.showPicker?.()
  } catch (error) {
    // Fallback for browsers that don't support showPicker
    event.target.focus()
  }
}

const focusTimeInput = (event) => {
  try {
    event.target.showPicker?.()
  } catch (error) {
    // Fallback for browsers that don't support showPicker
    event.target.focus()
  }
}

const setDateToday = () => {
  eventForm.startDate = getTodayDate()
}

const setDateTomorrow = () => {
  const tomorrow = new Date()
  tomorrow.setDate(tomorrow.getDate() + 1)
  eventForm.startDate = tomorrow.toISOString().split('T')[0]
}

const setDateNextWeekend = () => {
  const today = new Date()
  const nextSaturday = new Date(today)
  nextSaturday.setDate(today.getDate() + (6 - today.getDay() + 7) % 7)
  if (nextSaturday.getDay() === today.getDay() && nextSaturday.getDate() === today.getDate()) {
    nextSaturday.setDate(nextSaturday.getDate() + 7)
  }
  eventForm.startDate = nextSaturday.toISOString().split('T')[0]
}

const setTime = (timeString) => {
  eventForm.time = timeString
}

const resetFormForType = () => {
  // Reset common fields
  eventForm.startDate = ''
  eventForm.endDate = ''
  eventForm.allDay = false
  eventForm.notes = ''
  
  // Set appropriate defaults based on type
  if (eventForm.type === 'available') {
    eventForm.time = '09:00' // Default start time for hosting
    eventForm.duration = '2'
  } else if (eventForm.type === 'travel') {
    eventForm.time = ''
    eventForm.duration = ''
  } else {
    eventForm.time = ''
    eventForm.duration = '2'
  }
}

const resetGameForm = () => {
  gameForm.eventType = 'game'
  gameForm.title = ''
  gameForm.opponentName = ''
  gameForm.opponentTeamId = ''
  gameForm.createUnofficial = false
  gameForm.createName = ''
  gameForm.contactEmail = ''
  gameForm.date = getTodayDate()
  gameForm.time = ''
  gameForm.homeOrAway = 'home'
  gameForm.durationMinutes = 60
  gameForm.location = ''
  gamePlaceId.value = null
  gameFormError.value = ''
  gameForm.notes = ''
  gameForm.outcome = ''
  gameForm.teamScore = ''
  gameForm.opponentScore = ''
  selectedOpponent.value = null
  creatingOpponent.value = false
  inviteLink.value = ''
}

const onOpponentSelected = (team) => {
  selectedOpponent.value = team
  creatingOpponent.value = false
  gameForm.createUnofficial = false
  gameForm.opponentTeamId = team?.id || ''
  if (team?.name) gameForm.opponentName = team.name
}

const onCreateOpponent = () => {
  creatingOpponent.value = true
  selectedOpponent.value = null
  gameForm.createUnofficial = true
  gameForm.opponentTeamId = ''
  gameForm.createName = gameForm.opponentName || gameForm.createName
  gameForm.opponentName = ''
}

const copyInviteLink = async () => {
  if (!inviteLink.value) return
  await navigator.clipboard.writeText(inviteLink.value)
  notificationStore.success('Copied', 'Invite link copied.')
}

const toggleAddMenu = () => {
  if (!viewingAsTeamStore.selectedTeam) return
  showAddMenu.value = !showAddMenu.value
}

const closeAddMenu = () => {
  showAddMenu.value = false
}

const chooseAdd = (kind) => {
  closeAddMenu()
  if (kind === 'availability') {
    openAddAvailabilityModal()
    return
  }
  openAddGameModal()
}

const onDocumentClick = (event) => {
  if (!showAddMenu.value) return
  if (event.target.closest?.('.add-menu-root')) return
  closeAddMenu()
}

const openAddGameModal = () => {
  closeAddMenu()
  editingGame.value = null
  recordingOutcome.value = false
  resetGameForm()
  showGameModal.value = true
}

const openExportModal = () => {
  if (!viewingAsTeamStore.selectedTeam) return
  closeAddMenu()
  showExportModal.value = true
}

const closeExportModal = () => {
  showExportModal.value = false
}

const gameModalTitle = computed(() => (editingGame.value ? (recordingOutcome.value ? 'Record outcome' : 'Edit event') : 'Add event'))

const closeGameModal = async () => {
  const shouldReload = Boolean(inviteLink.value)
  detailReturnEvent.value = null
  showGameModal.value = false
  editingGame.value = null
  recordingOutcome.value = false
  resetGameForm()
  if (shouldReload) await loadTeamCalendar()
}

const fillScheduledForm = (event) => {
  editingGame.value = event
  gameForm.eventType = event.event_type || event.type || 'game'
  gameForm.title = event.title_raw || (event.type === 'practice' || event.type === 'other' ? (event.title || '') : '')
  gameForm.opponentName = event.opponent_name || ''
  gameForm.opponentTeamId = event.opponent_team_id || ''
  gameForm.createUnofficial = false
  gameForm.createName = ''
  gameForm.contactEmail = ''
  selectedOpponent.value = event.opponent_team_id
    ? { id: event.opponent_team_id, name: event.opponent_name, listing_status: 'unofficial' }
    : null
  creatingOpponent.value = false
  inviteLink.value = ''
  gameForm.date = event.date || ''
  gameForm.time = event.time && event.time.length >= 5 ? event.time.slice(0, 5) : (event.time || '')
  gameForm.homeOrAway = event.home_or_away === 'away' ? 'away' : 'home'
  gameForm.durationMinutes = event.duration_minutes || 60
  gameForm.location = event.location || ''
  gamePlaceId.value = event.location ? 'existing' : null
  gameFormError.value = ''
  gameForm.notes = event.notes || ''
  gameForm.outcome = event.outcome || ''
  gameForm.teamScore = event.team_score ?? ''
  gameForm.opponentScore = event.opponent_score ?? ''
}

const recordOutcome = (event) => {
  recordingOutcome.value = true
  fillScheduledForm(event)
  showGameModal.value = true
  requestAnimationFrame(() => {
    document.getElementById('game-outcome')?.scrollIntoView({ block: 'center' })
  })
}

const gameFormError = ref('')
const availabilityFormError = ref('')
const gamePlacesReady = ref(true)
const gamePlaceId = ref(null)
const onGamePlace = (place) => {
  gamePlaceId.value = place?.placeId || (gamePlacesReady.value ? null : 'typed')
}
const saveGame = async () => {
  const teamId = viewingAsTeamStore.selectedTeamId
  if (!teamId) return
  gameFormError.value = ''
  if (!gameForm.date) {
    gameFormError.value = 'Date is required.'
    return
  }
  if (gameForm.eventType === 'other' && !String(gameForm.title || '').trim()) {
    gameFormError.value = 'Title is required.'
    return
  }
  if (gameForm.durationMinutes === '' || gameForm.durationMinutes == null) {
    gameFormError.value = 'Duration is required.'
    return
  }
  if (gameForm.eventType === 'game' && !gameForm.homeOrAway) {
    gameFormError.value = 'Home or Away is required.'
    return
  }
  if (gameForm.eventType === 'game' && !gameForm.opponentTeamId && !gameForm.createUnofficial) {
    gameFormError.value = 'Choose an opponent or create a team.'
    return
  }
  if (gameForm.eventType === 'game' && gameForm.createUnofficial && !String(gameForm.createName || gameForm.opponentName || '').trim()) {
    gameFormError.value = 'Opponent name is required.'
    return
  }
  if (String(gameForm.location || '').trim() && gamePlacesReady.value && !gamePlaceId.value) {
    gameFormError.value = 'Choose a location from the place list.'
    return
  }
  loading.value = true
  const result = await scheduleStore.saveGame(teamId, gameForm, editingGame.value?.id || null)
  loading.value = false
  if (result.error) {
    gameFormError.value = result.error.message || 'Could not save this event.'
    return
  }
  if (!result.error) {
    if (result.inviteToken) {
      inviteLink.value = scheduleStore.opponentInviteLink(result.inviteToken)
      await loadTeamCalendar()
      return
    }
    await closeGameModal()
    await loadTeamCalendar()
  }
}

const editEvent = (event) => {
  if (event.kind === 'game') {
    recordingOutcome.value = false
    fillScheduledForm(event)
    showGameModal.value = true
    return
  }
  editingEvent.value = event
  Object.keys(eventForm).forEach(key => {
    if (key === 'startDate') {
      eventForm[key] = event.date || ''
    } else if (key === 'endDate') {
      eventForm[key] = '' // Clear end date for editing single events
    } else if (key === 'allDay') {
      eventForm[key] = event.all_day || false
    } else if (key === 'teamId') {
      eventForm[key] = event.team_id || ''
    } else {
      eventForm[key] = event[key] || (key === 'duration' ? '2' : (key === 'type' ? 'available' : ''))
    }
  })
}

const deleteEvent = async (event) => {
  if (confirm('Are you sure you want to delete this event?')) {
    try {
      const result = event.kind === 'game'
        ? await scheduleStore.deleteGame(viewingAsTeamStore.selectedTeamId, event.id)
        : await teamStore.deleteTeamAvailability(event.id)
      if (result.error) throw result.error
      
      events.value = events.value.filter(e => !(e.id === event.id && e.kind === event.kind))
      
      // Close event detail modal if open
      if (showEventDetailModal.value && selectedEventForDetail.value?.id === event.id) {
        closeEventDetailModal()
      }
    } catch (error) {
      console.error('Error deleting event:', error)
      notificationStore.error('Delete Failed', error.message)
    }
  }
}

const eventDirectionsUrl = computed(() => {
  const location = selectedEventForDetail.value?.location
  if (!location) return ''
  const agent = typeof navigator === 'undefined' ? '' : navigator.userAgent
  const iPadOs = typeof navigator !== 'undefined' && navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1
  return directionsUrl(location, iPadOs ? 'iPad' : agent)
})

const openEventDetailModal = (event) => {
  selectedEventForDetail.value = event
  showEventDetailModal.value = true
}

const closeEventDetailModal = () => {
  showEventDetailModal.value = false
  selectedEventForDetail.value = null
}

const openFromDetail = (open) => {
  const event = selectedEventForDetail.value
  open(event)
  closeEventDetailModal()
  detailReturnEvent.value = event
}

const editorCrumbs = (close) => {
  const crumbs = [{ label: 'Calendar', onClick: close }]
  const event = detailReturnEvent.value
  if (event && !inviteLink.value) {
    crumbs.push({
      label: 'Event details',
      onClick: () => {
        close()
        openEventDetailModal(event)
      }
    })
  }
  return crumbs
}

const handleEventClick = (event) => {
  // On mobile, open detail modal; on desktop, edit directly
  if (window.innerWidth < 768 || event.tournament_event_id) { // md breakpoint
    openEventDetailModal(event)
  } else {
    editEvent(event)
  }
}

const saveEvent = async () => {
  availabilityFormError.value = ''
  loading.value = true
  
  try {
    // Validate required fields based on type
    if (!eventForm.startDate) {
      throw new Error('Start date is required.')
    }
    
    if (eventForm.type === 'available' && !eventForm.allDay) {
      if (!eventForm.time) {
        throw new Error('Start time is required for hosting availability when not all-day.')
      }
      if (!eventForm.duration) {
        throw new Error('Duration is required for hosting availability.')
      }
    }
    
    if (!viewingAsTeamStore.selectedTeamId) {
      throw new Error('Team selection is required.')
    }
    
    // Ensure eventForm has the current selected team
    if (!eventForm.teamId) {
      eventForm.teamId = viewingAsTeamStore.selectedTeamId
    }

    // Get all dates to create availability for
    const datesToCreate = selectedDatesPreview.value

    if (editingEvent.value) {
      // Update existing availability (single date only)
      const formData = {
        teamId: eventForm.teamId,
        type: eventForm.type,
        date: eventForm.startDate,
        allDay: eventForm.allDay,
        time: eventForm.allDay ? null : eventForm.time,
        duration: eventForm.allDay ? null : eventForm.duration,
        notes: eventForm.notes
      }

      const result = await teamStore.updateTeamAvailability(editingEvent.value.id, formData)
      if (result.error) throw result.error
      
      // Update the event in local array
      const index = events.value.findIndex(e => e.id === editingEvent.value.id)
      if (index !== -1) {
        events.value[index] = {
          ...result.data,
          team: getTeamName(eventForm.teamId),
          title: getEventTitle(eventForm.type, getTeamName(eventForm.teamId))
        }
        
        // Force reactivity update by triggering a new array reference
        events.value = [...events.value]
      }
    } else {
      // Create new availability entries (one for each date)
      const createdEvents = []
      let successCount = 0
      let errorCount = 0
      let lastError = null
      
      for (const date of datesToCreate) {
        const formData = {
          teamId: eventForm.teamId,
          type: eventForm.type,
          date: date,
          allDay: eventForm.allDay,
          time: eventForm.allDay ? null : eventForm.time,
          duration: eventForm.allDay ? null : eventForm.duration,
          notes: eventForm.notes
        }
        // Suppress individual notifications for batch operations
        const suppressNotification = datesToCreate.length > 1
        const result = await teamStore.addTeamAvailability(eventForm.teamId, formData, suppressNotification)
        
        if (result.error) {
          console.error('Error creating availability:', result.error)
          errorCount++
          lastError = result.error
          // Continue with other dates instead of failing completely
          continue
        }
        const newEvent = {
          ...result.data,
          team: getTeamName(eventForm.teamId),
          title: getEventTitle(eventForm.type, getTeamName(eventForm.teamId))
        }
        createdEvents.push(newEvent)
        successCount++
      }
      
      // Add all new events to the local array
      events.value.push(...createdEvents)
      
      // Force reactivity update by triggering a new array reference
      events.value = [...events.value]
      
      // Show consolidated notification for batch operations
      if (datesToCreate.length > 1) {
        if (successCount > 0 && errorCount === 0) {
          notificationStore.success('Availability Added', `Successfully added ${successCount} availability entries.`)
        } else if (successCount > 0 && errorCount > 0) {
          notificationStore.warning('Partially Completed', `Added ${successCount} entries. ${errorCount} failed.`)
        } else if (errorCount > 0) {
          throw lastError // This will be caught by the outer try-catch
        }
      }
      
      // If there were any errors and no successes, throw the last error
      if (errorCount > 0 && successCount === 0) {
        throw lastError
      }
    }
    
    closeModal()
  } catch (error) {
    console.error('Error saving event:', error)
    availabilityFormError.value = error.message || 'Could not save this availability.'
    notificationStore.error('Save Failed', error.message)
  } finally {
    loading.value = false
  }
}

const getTeamName = (teamId) => {
  const team = teams.value.find(t => t.id === teamId)
  return team?.name || ''
}

const getEventTitle = (type, teamName) => {
  switch (type) {
    case 'available': return `Available to Host - ${teamName}`
    case 'travel': return `Available to Travel - ${teamName}`
    case 'unavailable': return `Unavailable - ${teamName}`
    case 'game': return `Game`
    case 'practice': return 'Practice'
    case 'other': return 'Other'
    default: return teamName
  }
}

const eventTypeLabel = (event) => {
  if (!event) return ''
  if (event.kind === 'game') {
    if (event.type === 'practice') return 'Practice'
    if (event.type === 'other') return 'Other'
    return 'Game'
  }
  if (event.type === 'available') return 'Available to Host'
  if (event.type === 'travel') return 'Available to Travel'
  if (event.type === 'unavailable') return 'Unavailable'
  return event.type
}

const formatOutcome = (event) => {
  if (!event || event.kind !== 'game' || event.type !== 'game') return ''
  const labels = { win: 'Win', loss: 'Loss', tie: 'Tie' }
  const result = labels[event.outcome] || ''
  const hasScore = event.team_score != null && event.opponent_score != null
  const score = hasScore ? `${event.team_score}-${event.opponent_score}` : ''
  const teamResult = [result, score].filter(Boolean).join(' ')
  if (event.tournament_event_id && event.director_team_score != null) {
    const official = `Official ${event.director_team_score}-${event.director_opponent_score}`
    if (event.result_disputed) return `${teamResult ? teamResult + ' · ' : ''}${official} · Disputed`
    return teamResult ? `${teamResult} · ${official}` : official
  }
  if (event.result_disputed) return teamResult ? `${teamResult} · Disputed` : 'Disputed'
  if (event.result_unofficial) return teamResult ? `Unofficial: ${teamResult}` : 'Unofficial result'
  return teamResult
}

const tournamentGameLabel = (event) => {
  if (!event?.tournament_event_id) return ''
  return `Tournament game · ${gameTypeLabel(event.game_type)}`
}

const eventChipLabel = (event) => {
  const outcome = formatOutcome(event)
  const base = outcome ? `${event.title || event.type}, ${outcome}` : (event.title || event.type)
  if (event.tournament_event_id) return `${base}, ${gameTypeLabel(event.game_type)}`
  return base
}

const mapGameEvent = (game, teamName) => {
  const type = game.event_type || 'game'
  const title = type === 'game'
    ? `Game vs ${game.opponent_name}`
    : (game.title || (type === 'practice' ? 'Practice' : 'Other'))
  return {
    ...game,
    kind: 'game',
    type,
    team: teamName,
    title,
    title_raw: game.title || '',
    all_day: !game.time
  }
}

const downloadPlayerCalendar = () => {
  const team = viewingAsTeamStore.selectedTeam
  if (!team) return
  const games = scheduleStore.games || []
  downloadExport({
    filename: `${team.name.replace(/\s+/g, '-').toLowerCase()}-schedule.ics`,
    mime: 'text/calendar;charset=utf-8',
    text: buildIcs(team, games)
  })
}

const loadOpponentSides = async (teamId, games) => {
  const sides = {}
  const statuses = {}
  const gameIds = [...new Set((games || []).map(game => game.game_id).filter(Boolean))]
  const opponentIds = [...new Set((games || []).map(game => game.opponent_team_id).filter(Boolean))]
  if (!teamId) return { sides, statuses }
  if (gameIds.length) {
    const { data, error } = await supabase
      .from('team_games')
      .select('team_id, game_id, outcome, team_score, opponent_score')
      .in('game_id', gameIds)
      .neq('team_id', teamId)
    if (error) {
      console.error('Error loading opponent game results:', error)
    } else {
      for (const side of data || []) {
        if (side.game_id && !sides[side.game_id]) sides[side.game_id] = side
      }
    }
  }
  if (opponentIds.length) {
    const { data, error } = await supabase
      .from('teams')
      .select('id, listing_status')
      .in('id', opponentIds)
    if (error) {
      console.error('Error loading opponent listing status:', error)
    } else {
      for (const row of data || []) statuses[row.id] = row.listing_status
    }
  }
  return { sides, statuses }
}

const loadTeamCalendar = async () => {
  const isCurrent = startSessionCheck()
  try {
    loading.value = true
    events.value = []
    
    // Only load calendar for the selected viewing team
    if (!viewingAsTeamStore.selectedTeamId) {
      loading.value = false
      return
    }
    
    const teamId = viewingAsTeamStore.selectedTeamId
    const [result] = await Promise.all([
      teamStore.getTeamAvailability(teamId),
      scheduleStore.loadTeamSchedule(teamId)
    ])
    if (!isCurrent()) return
    if (result.error) {
      console.error('Error loading calendar for team:', teamId, result.error)
      loading.value = false
      return
    }

    const teamName = viewingAsTeamStore.selectedTeam.name
    const teamEvents = result.data.map(availability => ({
      ...availability,
      kind: 'availability',
      team: teamName,
      title: getEventTitle(availability.type, teamName)
    }))
    const { sides: opponentSides, statuses: opponentStatuses } = await loadOpponentSides(teamId, scheduleStore.games)
    if (!isCurrent()) return
    const gameEvents = scheduleStore.games.map(game => {
      const mapped = mapGameEvent(game, teamName)
      const opponentStatus = game.opponent_team_id ? opponentStatuses[game.opponent_team_id] : null
      const resolved = resolveRecentGameResult(game, opponentSides[game.game_id], opponentStatus)
      mapped.result_disputed = Boolean(resolved.disputed)
      mapped.result_unofficial = Boolean(resolved.unofficial)
      return mapped
    })
    
    events.value = [...teamEvents, ...gameEvents]
  } catch (error) {
    if (!isCurrent()) return
    console.error('Error loading team calendar:', error)
    notificationStore.error('Loading Failed', 'Failed to load calendar data')
  } finally {
    loading.value = false
  }
}

const previousMonth = () => {
  currentDate.value = new Date(currentYear.value, currentMonth.value - 1, 1)
}

const nextMonth = () => {
  currentDate.value = new Date(currentYear.value, currentMonth.value + 1, 1)
}

const goToToday = () => {
  currentDate.value = new Date()
}

const getEventTypeClass = (type) => {
  const classes = {
    available: 'bg-green-100 text-green-800 border-green-200',
    travel: 'bg-blue-100 text-blue-800 border-blue-200',
    unavailable: 'bg-red-100 text-red-800 border-red-200',
    game: 'bg-purple-100 text-purple-800 border-purple-200',
    practice: 'bg-amber-100 text-amber-800 border-amber-200',
    other: 'bg-slate-200 text-slate-800 border-slate-300'
  }
  return classes[type] || classes.available
}

const addEveryWeekendThisMonth = () => {
  // Use the calendar's current displayed month, not today's month
  const year = currentYear.value
  const month = currentMonth.value
  
  // Get first and last day of current displayed month
  const firstDay = new Date(year, month, 1)
  const lastDay = new Date(year, month + 1, 0)
  
  // Find all complete Friday-Sunday weekend ranges in the month
  const weekendRanges = []
  let current = new Date(firstDay)
  
  while (current <= lastDay) {
    const dayOfWeek = current.getDay()
    
    // If we find a Friday, create a weekend range
    if (dayOfWeek === 5) {
      const friday = new Date(current)
      const saturday = new Date(current)
      saturday.setDate(friday.getDate() + 1)
      const sunday = new Date(current)
      sunday.setDate(friday.getDate() + 2)
      
      // Make sure all three days are within the month
      if (sunday.getMonth() === month) {
        // Format dates without timezone conversion
        const formatDate = (date) => {
          const y = date.getFullYear()
          const m = String(date.getMonth() + 1).padStart(2, '0')
          const d = String(date.getDate()).padStart(2, '0')
          return `${y}-${m}-${d}`
        }
        
        weekendRanges.push({
          start: formatDate(friday),
          end: formatDate(sunday)
        })
      }
    }
    current.setDate(current.getDate() + 1)
  }
  
  if (weekendRanges.length > 0) {
    // Use the first Friday and last Sunday across all weekend ranges
    eventForm.startDate = weekendRanges[0].start
    eventForm.endDate = weekendRanges[weekendRanges.length - 1].end
    
    // Ensure team ID is preserved
    if (!eventForm.teamId && viewingAsTeamStore.selectedTeamId) {
      eventForm.teamId = viewingAsTeamStore.selectedTeamId
    }
  }
}

const generateDates = (startDate, endDate) => {
  const dates = [];
  let current = new Date(startDate);
  while (current <= endDate) {
    dates.push(current.toISOString().slice(0, 10));
    current.setDate(current.getDate() + 1);
  }
  return dates;
};

const formatDateShort = (dateStr) => {
  return formatCalendarDate(dateStr, { month: 'short', day: 'numeric' });
};

onMounted(async () => {
  document.addEventListener('click', onDocumentClick)
  await profileStore.loadProfile()
  await teamMembership.load()
  await teamStore.loadUserTeams()
  await rosterStore.loadRosterContext()
  viewingAsTeamStore.validateSelection()
  await loadTeamCalendar()
})

onUnmounted(() => {
  document.removeEventListener('click', onDocumentClick)
})

// Watch for viewing team changes and reload calendar
watch(() => viewingAsTeamStore.selectedTeamId, () => {
  loadTeamCalendar()
}, { immediate: false })
</script>

<style scoped>
/* Enhanced date/time input styling for better desktop experience */
input[type="date"], input[type="time"] {
  position: relative;
  background-image: none;
}

/* Webkit browsers date/time input styling */
input[type="date"]::-webkit-calendar-picker-indicator,
input[type="time"]::-webkit-calendar-picker-indicator {
  position: absolute;
  right: 8px;
  top: 50%;
  transform: translateY(-50%);
  width: 16px;
  height: 16px;
  opacity: 0;
  cursor: pointer;
}

/* Firefox date/time input styling */
input[type="date"]::-moz-calendar-picker-indicator,
input[type="time"]::-moz-time-picker-indicator {
  opacity: 0;
  cursor: pointer;
}

/* Ensure the custom icons are visible */
.input-field:focus + div svg,
.input-field:hover + div svg {
  @apply text-primary-500;
}

/* Improve hover state for date/time inputs */
input[type="date"]:hover,
input[type="time"]:hover {
  @apply border-primary-300 dark:border-primary-600;
}

/* Active state styling */
input[type="date"]:focus,
input[type="time"]:focus {
  @apply ring-2 ring-primary-500 ring-opacity-50 border-primary-500;
}
</style> 