<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-20 md:pb-0">
    <!-- Header -->
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 md:mt-16">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
        <div class="flex flex-col lg:flex-row lg:items-center justify-between space-y-4 lg:space-y-0">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Season Schedule</h1>
            <p class="text-gray-600 dark:text-gray-300">Set seasons, enter games, and mark host, travel, or unavailable dates</p>
          </div>
          
          <div class="flex flex-col sm:flex-row items-start sm:items-center space-y-3 sm:space-y-0 sm:space-x-4">
            <!-- Viewing As Team Selector -->
            <div class="w-full sm:w-auto">
              <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1 uppercase tracking-wide">
                Calendar for
              </label>
              <ViewingAsTeamSelector />
            </div>
            
            <div class="flex flex-col sm:flex-row gap-2 w-full sm:w-auto">
              <button
                @click="openAddGameModal"
                class="btn btn-primary shrink-0 w-full sm:w-auto justify-center"
                :disabled="!viewingAsTeamStore.selectedTeam"
              >
                + Add Game
              </button>
              <button 
                @click="openAddAvailabilityModal"
                class="btn btn-secondary shrink-0 w-full sm:w-auto justify-center"
                :disabled="!viewingAsTeamStore.selectedTeam"
              >
                + Add Availability
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>

    <!-- Calendar Content -->
    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700 mb-6 p-4">
        <div class="space-y-4">
          <div class="flex flex-col sm:flex-row sm:items-start sm:justify-between gap-3">
            <div>
              <h2 class="text-lg font-medium text-gray-900 dark:text-gray-100">Seasons</h2>
              <p class="text-sm text-gray-600 dark:text-gray-300 mt-1">
                This team can have more than one season. Select a season to edit it, or add another.
              </p>
            </div>
            <button type="button" class="btn btn-secondary shrink-0" :disabled="!viewingAsTeamStore.selectedTeam" @click="startNewSeason">
              + Add Season
            </button>
          </div>
          <div v-if="scheduleStore.seasons.length" class="flex flex-wrap gap-2">
            <button
              v-for="season in scheduleStore.seasons"
              :key="season.id"
              type="button"
              class="text-sm px-3 py-1 rounded-full border"
              :class="selectedSeasonId === season.id ? 'bg-primary-600 text-white border-primary-600' : 'bg-white dark:bg-slate-700 text-gray-700 dark:text-gray-200 border-gray-300 dark:border-slate-600'"
              @click="selectSeason(season)"
            >
              {{ season.name }}
            </button>
          </div>
          <p v-if="selectedSeason" class="text-sm text-gray-600 dark:text-gray-300">
            {{ selectedSeason.name }} · {{ formatDateLong(selectedSeason.start_date) }} to {{ formatDateLong(selectedSeason.end_date) }}
          </p>
          <form class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3 w-full" @submit.prevent="saveSeasonWindow">
            <div>
              <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1">Season name</label>
              <input v-model="seasonForm.name" type="text" maxlength="80" class="input-field" placeholder="2026–27" />
            </div>
            <div>
              <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1">Starts</label>
              <input v-model="seasonForm.startDate" type="date" class="input-field" />
            </div>
            <div>
              <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1">Ends</label>
              <input v-model="seasonForm.endDate" type="date" class="input-field" />
            </div>
            <div class="flex items-end gap-2">
              <button type="submit" class="btn btn-primary w-full" :disabled="!viewingAsTeamStore.selectedTeam || seasonSaving">
                {{ seasonSaving ? 'Saving...' : (selectedSeasonId ? 'Update Season' : 'Save Season') }}
              </button>
              <button
                v-if="selectedSeasonId"
                type="button"
                class="btn text-sm px-3 py-2 bg-red-100 text-red-700 hover:bg-red-200 dark:bg-red-900 dark:text-red-200"
                @click="removeSelectedSeason"
              >
                Delete
              </button>
            </div>
          </form>
        </div>
      </div>

      <!-- Calendar Navigation -->
      <div class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700 mb-6">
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
                day.isCurrentMonth && selectedSeason && !day.inSeason ? 'opacity-60' : '',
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
                      {{ event.title || event.type }}
                    </span>
                    <!-- Desktop-only delete button -->
                    <button 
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
          <span class="px-2 py-1 rounded bg-green-100 text-green-800">Available to Host</span>
          <span class="px-2 py-1 rounded bg-blue-100 text-blue-800">Available to Travel</span>
          <span class="px-2 py-1 rounded bg-red-100 text-red-800">Unavailable</span>
        </div>
      </div>

      <!-- Upcoming Events -->
      <div class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700">
        <div class="p-4 border-b border-gray-200 dark:border-slate-700">
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">Upcoming Games and Availability</h3>
        </div>
        <div class="p-4">
          <div v-if="upcomingEvents.length === 0" class="text-center py-8">
            <svg class="w-12 h-12 mx-auto mb-4 text-gray-300 dark:text-gray-600" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z" />
            </svg>
            <p class="text-gray-500 dark:text-gray-400">No upcoming games or availability</p>
            <div class="flex flex-col sm:flex-row gap-2 justify-center mt-4">
              <button @click="openAddGameModal" class="btn btn-primary">Add Game</button>
              <button @click="openAddAvailabilityModal" class="btn btn-secondary">Add Availability</button>
            </div>
          </div>

          <div v-else class="space-y-3">
            <div 
              v-for="event in upcomingEvents.slice(0, 12)" 
              :key="event.kind + '-' + event.id"
              class="flex items-center justify-between p-3 bg-gray-50 dark:bg-slate-700 rounded-lg"
            >
              <div class="flex-1">
                <h4 class="font-medium text-gray-900 dark:text-gray-100">{{ event.title }}</h4>
                <p class="text-sm text-gray-600 dark:text-gray-400">
                  {{ event.formattedDate }}
                  <span v-if="event.displayTime && event.displayTime !== 'No time specified'"> at {{ event.displayTime }}</span>
                  <span v-if="event.duration && event.displayTime !== 'All Day' && event.type !== 'travel' && event.kind !== 'game'"> ({{ event.duration }}h)</span>
                </p>
                <p v-if="event.kind === 'game' && event.location" class="text-xs text-gray-500 dark:text-gray-500">{{ event.location }}</p>
                <p class="text-xs text-gray-500 dark:text-gray-500">{{ event.team }}</p>
              </div>
              <div class="flex space-x-2">
                <button 
                  @click="editEvent(event)"
                  class="btn btn-secondary text-xs px-2 py-1"
                >
                  Edit
                </button>
                <button 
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

    <!-- Add/Edit Game Modal -->
    <div v-if="showGameModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full max-h-[85vh] overflow-y-auto shadow-2xl">
        <div class="p-6">
          <div class="flex items-center justify-between mb-6">
            <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">
              {{ editingGame ? 'Edit Game' : 'Add Game' }}
            </h3>
            <button @click="closeGameModal" class="text-gray-400 hover:text-gray-600 dark:text-gray-500 dark:hover:text-gray-300">
              <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
              </svg>
            </button>
          </div>
          <form @submit.prevent="saveGame" class="space-y-4">
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Opponent</label>
              <input v-model="gameForm.opponentName" type="text" required maxlength="100" class="input-field" placeholder="Opponent team name" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Date</label>
              <input v-model="gameForm.date" type="date" required class="input-field" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Time</label>
              <input v-model="gameForm.time" type="time" class="input-field" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Location</label>
              <input v-model="gameForm.location" type="text" maxlength="120" class="input-field" placeholder="Rink, field, or city" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Notes</label>
              <textarea v-model="gameForm.notes" rows="3" class="input-field" placeholder="Home or away, tournament, or other details"></textarea>
            </div>
            <div class="flex space-x-3 pt-4 pb-4">
              <button type="button" @click="closeGameModal" class="btn btn-secondary flex-1">Cancel</button>
              <button type="submit" :disabled="loading" class="btn btn-primary flex-1">
                {{ loading ? 'Saving...' : (editingGame ? 'Update Game' : 'Add Game') }}
              </button>
            </div>
          </form>
        </div>
      </div>
    </div>

    <!-- Add/Edit Availability Modal -->
    <div v-if="showAddAvailabilityModal || (editingEvent && editingEvent.kind !== 'game')" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
              <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full max-h-[85vh] overflow-y-auto shadow-2xl">
        <div class="p-6">
          <div class="flex items-center justify-between mb-6">
            <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">
              {{ editingEvent ? 'Edit Event' : 'Add Availability' }}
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

          <form @submit.prevent="saveEvent" class="space-y-4">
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
                    {{ viewingAsTeamStore.selectedTeam.sport?.name }} • {{ viewingAsTeamStore.selectedTeam.age_group }}
                  </div>
                </div>
              </div>
            </div>

            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Type</label>
              <select v-model="eventForm.type" required class="input-field" @change="resetFormForType">
                <option value="available">Available to Host</option>
                <option value="travel">Available to Travel</option>
                <option value="unavailable">Unavailable</option>
              </select>
            </div>

            <!-- Date Selection -->
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">
                {{ eventForm.type === 'travel' ? 'Date(s)' : 'Date' }}
              </label>
              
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
                  <label class="block text-xs text-gray-500 dark:text-gray-400 mb-1">Start Date</label>
                  <div class="relative">
                    <input
                      v-model="eventForm.startDate"
                      type="date"
                      required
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
                  <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Start Time</label>
                  <div class="relative">
                    <input
                      v-model="eventForm.time"
                      type="time"
                      :required="eventForm.type === 'available' && !eventForm.allDay"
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
                  <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Duration (hours)</label>
                  <select v-model="eventForm.duration" :required="!eventForm.allDay" class="input-field">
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
    <div v-if="showEventDetailModal && selectedEventForDetail" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-sm w-full shadow-2xl">
        <div class="p-6">
          <div class="flex items-center justify-between mb-4">
            <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">Event Details</h3>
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
                {{ selectedEventForDetail.kind === 'game' ? 'Scheduled Game' :
                   selectedEventForDetail.type === 'available' ? 'Available to Host' : 
                   selectedEventForDetail.type === 'travel' ? 'Available to Travel' : 'Unavailable' }}
              </p>
            </div>

            <div v-if="selectedEventForDetail.kind === 'game'">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Opponent</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">{{ selectedEventForDetail.opponent_name }}</p>
            </div>

            <div v-if="selectedEventForDetail.kind === 'game' && selectedEventForDetail.location">
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Location</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">{{ selectedEventForDetail.location }}</p>
            </div>

            <!-- Date -->
            <div>
              <p class="text-sm font-medium text-gray-600 dark:text-gray-400">Date</p>
              <p class="text-lg text-gray-900 dark:text-gray-100">
                {{ new Date(selectedEventForDetail.date).toLocaleDateString('en-US', {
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
                {{ new Date('2000-01-01T' + String(selectedEventForDetail.time).slice(0, 8)).toLocaleTimeString('en-US', {
                  hour: 'numeric',
                  minute: '2-digit'
                }) }}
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
              @click="editEvent(selectedEventForDetail); closeEventDetailModal()"
              class="btn btn-primary flex-1"
            >
              Edit
            </button>
            <button 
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
import { ref, reactive, computed, onMounted, watch } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useScheduleStore } from '../stores/schedule.js'
import { useNotificationStore } from '../stores/notifications.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import ViewingAsTeamSelector from '../components/ViewingAsTeamSelector.vue'

const teamStore = useTeamStore()
const scheduleStore = useScheduleStore()
const notificationStore = useNotificationStore()
const viewingAsTeamStore = useViewingAsTeamStore()

const showAddAvailabilityModal = ref(false)
const showGameModal = ref(false)
const editingEvent = ref(null)
const editingGame = ref(null)
const showEventDetailModal = ref(false)
const selectedEventForDetail = ref(null)
const currentDate = ref(new Date())
const events = ref([])
const loading = ref(false)
const seasonSaving = ref(false)

const seasonForm = reactive({
  name: '',
  startDate: '',
  endDate: ''
})

const gameForm = reactive({
  opponentName: '',
  date: '',
  time: '',
  location: '',
  notes: ''
})

const selectedSeasonId = ref(null)
const selectedSeason = computed(() => scheduleStore.seasons.find(season => season.id === selectedSeasonId.value) || null)
const activeSeason = computed(() => selectedSeason.value || scheduleStore.currentSeason())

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
    const dayEvents = events.value.filter(event => event.date === dateStr)
    const season = selectedSeason.value || activeSeason.value
    
    days.push({
      day,
      isCurrentMonth: true,
      date: dateStr,
      events: dayEvents,
      inSeason: !season || (dateStr >= season.start_date && dateStr <= season.end_date),
      isToday: new Date().toDateString() === new Date(currentYear.value, currentMonth.value, day).toDateString()
    })
  }
  
  return days
})

// Since we're only loading one team's calendar now, no filtering needed
const filteredEvents = computed(() => events.value)

const upcomingEvents = computed(() => {
  // Get today's date at midnight for proper comparison
  const today = new Date()
  today.setHours(0, 0, 0, 0)
  
  return events.value
    .filter(event => {
      const eventDate = new Date(event.date)
      eventDate.setHours(0, 0, 0, 0)
      return eventDate >= today
    })
    .sort((a, b) => new Date(a.date) - new Date(b.date))
    .map(event => ({
      ...event,
      formattedDate: new Date(event.date).toLocaleDateString('en-US', {
        month: 'short',
        day: 'numeric'
      }),
      displayTime: event.time ? new Date('2000-01-01T' + String(event.time).slice(0, 8)).toLocaleTimeString('en-US', {
        hour: 'numeric',
        minute: '2-digit'
      }) : (event.all_day ? 'All Day' : 'No time specified')
    }))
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

const closeModal = () => {
  showAddAvailabilityModal.value = false
  editingEvent.value = null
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
  gameForm.opponentName = ''
  gameForm.date = getTodayDate()
  gameForm.time = ''
  gameForm.location = ''
  gameForm.notes = ''
}

const openAddGameModal = () => {
  editingGame.value = null
  resetGameForm()
  if (activeSeason.value?.start_date && getTodayDate() < activeSeason.value.start_date) {
    gameForm.date = activeSeason.value.start_date
  }
  showGameModal.value = true
}

const closeGameModal = () => {
  showGameModal.value = false
  editingGame.value = null
  resetGameForm()
}

const fillSeasonForm = (season) => {
  selectedSeasonId.value = season?.id || null
  seasonForm.name = season?.name || ''
  seasonForm.startDate = season?.start_date || ''
  seasonForm.endDate = season?.end_date || ''
}

const selectSeason = (season) => {
  fillSeasonForm(season)
}

const startNewSeason = () => {
  fillSeasonForm(null)
}

const saveSeasonWindow = async () => {
  const teamId = viewingAsTeamStore.selectedTeamId
  if (!teamId) return
  seasonSaving.value = true
  const result = await scheduleStore.saveSeason(teamId, seasonForm, selectedSeasonId.value)
  seasonSaving.value = false
  if (!result.error) {
    fillSeasonForm(result.data)
  }
}

const removeSelectedSeason = async () => {
  const teamId = viewingAsTeamStore.selectedTeamId
  if (!teamId || !selectedSeasonId.value) return
  if (!confirm('Remove this season? Games already entered stay on the calendar.')) return
  const result = await scheduleStore.deleteSeason(teamId, selectedSeasonId.value)
  if (!result.error) {
    fillSeasonForm(scheduleStore.currentSeason())
  }
}

const saveGame = async () => {
  const teamId = viewingAsTeamStore.selectedTeamId
  if (!teamId) return
  loading.value = true
  const season = scheduleStore.seasons.find(item => item.start_date <= gameForm.date && item.end_date >= gameForm.date)
  const result = await scheduleStore.saveGame(teamId, {
    ...gameForm,
    seasonId: season?.id || activeSeason.value?.id || null
  }, editingGame.value?.id || null)
  loading.value = false
  if (!result.error) {
    closeGameModal()
    await loadTeamCalendar()
  }
}

const editEvent = (event) => {
  if (event.kind === 'game') {
    editingGame.value = event
    gameForm.opponentName = event.opponent_name || ''
    gameForm.date = event.date || ''
    gameForm.time = event.time && event.time.length >= 5 ? event.time.slice(0, 5) : (event.time || '')
    gameForm.location = event.location || ''
    gameForm.notes = event.notes || ''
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

const openEventDetailModal = (event) => {
  selectedEventForDetail.value = event
  showEventDetailModal.value = true
}

const closeEventDetailModal = () => {
  showEventDetailModal.value = false
  selectedEventForDetail.value = null
}

const handleEventClick = (event) => {
  // On mobile, open detail modal; on desktop, edit directly
  if (window.innerWidth < 768) { // md breakpoint
    openEventDetailModal(event)
  } else {
    editEvent(event)
  }
}

const saveEvent = async () => {
  loading.value = true
  
  try {
    // Validate required fields based on type
    if (!eventForm.startDate) {
      throw new Error('Start date is required')
    }
    
    if (eventForm.type === 'available' && !eventForm.allDay) {
      if (!eventForm.time) {
        throw new Error('Start time is required for hosting availability when not all-day')
      }
      if (!eventForm.duration) {
        throw new Error('Duration is required for hosting availability')
      }
    }
    
    if (!viewingAsTeamStore.selectedTeamId) {
      throw new Error('Team selection is required')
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
    default: return teamName
  }
}

const formatDateLong = (dateStr) => {
  const [year, month, day] = dateStr.split('-').map(Number)
  return new Date(year, month - 1, day).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    year: 'numeric'
  })
}

const mapGameEvent = (game, teamName) => ({
  ...game,
  kind: 'game',
  type: 'game',
  team: teamName,
  title: `Game vs ${game.opponent_name}`,
  all_day: !game.time
})

const loadTeamCalendar = async () => {
  try {
    loading.value = true
    events.value = []
    
    // Only load calendar for the selected viewing team
    if (!viewingAsTeamStore.selectedTeamId) {
      fillSeasonForm(null)
      loading.value = false
      return
    }
    
    const teamId = viewingAsTeamStore.selectedTeamId
    const [result] = await Promise.all([
      teamStore.getTeamAvailability(teamId),
      scheduleStore.loadTeamSchedule(teamId)
    ])
    if (result.error) {
      console.error('Error loading calendar for team:', teamId, result.error)
      loading.value = false
      return
    }

    fillSeasonForm(scheduleStore.currentSeason())
    
    const teamName = viewingAsTeamStore.selectedTeam.name
    const teamEvents = result.data.map(availability => ({
      ...availability,
      kind: 'availability',
      team: teamName,
      title: getEventTitle(availability.type, teamName)
    }))
    const gameEvents = scheduleStore.games.map(game => mapGameEvent(game, teamName))
    
    events.value = [...teamEvents, ...gameEvents]
  } catch (error) {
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
    game: 'bg-purple-100 text-purple-800 border-purple-200'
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
  const date = new Date(dateStr);
  return date.toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
};

onMounted(async () => {
  await teamStore.loadUserTeams()
  await loadTeamCalendar()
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