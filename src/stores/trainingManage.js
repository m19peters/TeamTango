import { defineStore } from 'pinia'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useNotificationStore } from './notifications.js'
import { payLinkFor, refundSignup, startCheckout } from '../services/trainingPayments.js'
import { leaveForCheckout } from '../utils/checkoutLeave.js'

export const useTrainingManageStore = defineStore('trainingManage', () => {
  const events = ref([])
  const roster = ref([])
  const registrations = ref([])
  const notificationStore = useNotificationStore()

  const loadEvents = async (trainingId, upcomingOnly = false) => {
    if (!trainingId) {
      events.value = []
      return []
    }
    const { data, error } = await supabase.rpc('list_training_events', {
      p_training_id: trainingId,
      p_upcoming_only: upcomingOnly
    })
    if (error) {
      notificationStore.error('Could Not Load Events', error.message)
      events.value = []
      return []
    }
    events.value = data || []
    return events.value
  }

  const saveEvent = async (payload) => {
    const { data, error } = await supabase.rpc('save_training_event', payload)
    if (error) {
      notificationStore.error('Could Not Save Event', error.message)
      return { error }
    }
    return { data, error: null }
  }

  const deleteEvent = async (eventId) => {
    const { error } = await supabase.rpc('delete_training_event', { p_event_id: eventId })
    if (error) {
      notificationStore.error('Could Not Delete Event', error.message)
      return { error }
    }
    return { error: null }
  }

  const loadRoster = async (trainingId) => {
    if (!trainingId) {
      roster.value = []
      return []
    }
    const { data, error } = await supabase
      .from('training_roster')
      .select('id, training_id, player_id, created_at, player:players(id, first_name, last_name, avatar_url)')
      .eq('training_id', trainingId)
      .order('created_at', { ascending: true })
    if (error) {
      notificationStore.error('Could Not Load Roster', error.message)
      roster.value = []
      return []
    }
    roster.value = data || []
    return roster.value
  }

  const loadRegistrations = async (trainingId) => {
    if (!trainingId) {
      registrations.value = []
      return []
    }
    const { data, error } = await supabase
      .from('training_registrations')
      .select('id, event_id, training_id, player_id, status, payment_status, amount_cents, pay_token, created_at, player:players(id, first_name, last_name, avatar_url), event:training_events(id, event_date, event_time, location, max_players, cost)')
      .eq('training_id', trainingId)
      .order('created_at', { ascending: false })
    if (error) {
      notificationStore.error('Could Not Load Registrations', error.message)
      registrations.value = []
      return []
    }
    registrations.value = data || []
    return registrations.value
  }

  const register = async (payload) => {
    const { data, error } = await supabase.rpc('register_training_event', payload)
    if (error) {
      notificationStore.error('Could Not Register', error.message)
      return { error }
    }
    notificationStore.success(data?.status === 'waitlisted' ? 'Wait list' : 'Registered', data?.status === 'waitlisted' ? 'This event is full. You are on the wait list. You are not charged.' : 'You are registered.')
    return { data, error: null }
  }

  const checkoutRegistration = async (registration) => {
    if (!registration?.id || registration.status !== 'registered' || registration.payment_status === 'paid') {
      return { skipped: true }
    }
    try {
      const result = await startCheckout({ registrationId: registration.id, token: registration.pay_token })
      if (leaveForCheckout(result.url)) {
        return { redirected: true }
      }
      return result
    } catch (error) {
      notificationStore.error('Could Not Start Checkout', error.message)
      return { error }
    }
  }

  const addRosterPlayer = async (trainingId, { firstName, lastName, playerId = null } = {}) => {
    const { data, error } = await supabase.rpc('staff_add_training_roster_player', {
      p_training_id: trainingId,
      p_first_name: firstName || null,
      p_last_name: lastName || null,
      p_player_id: playerId
    })
    if (error) {
      notificationStore.error('Could Not Roster Player', error.message)
      return { error }
    }
    await loadRoster(trainingId)
    return { data, error: null }
  }

  const staffRegister = async (eventId, playerId) => {
    const { data, error } = await supabase.rpc('staff_register_training_player', {
      p_event_id: eventId,
      p_player_id: playerId
    })
    if (error) {
      notificationStore.error('Could Not Register Player', error.message)
      return { error }
    }
    const payLink = data?.id && data.payment_status !== 'paid' ? await payLinkFor(data.id) : null
    return { data, error: null, payLink }
  }

  const cancelRegistration = async (eventId, playerId) => {
    const { data: current } = await supabase
      .from('training_registrations')
      .select('id, payment_status, status')
      .eq('event_id', eventId)
      .eq('player_id', playerId)
      .maybeSingle()
    if (current?.payment_status === 'paid') {
      try {
        await refundSignup({ eventId, playerId })
      } catch (refundError) {
        notificationStore.error('Could Not Refund', refundError.message)
        return { error: refundError }
      }
    }
    const { error } = await supabase.rpc('cancel_training_registration', {
      p_event_id: eventId,
      p_player_id: playerId
    })
    if (error) {
      notificationStore.error('Could Not Cancel', error.message)
      return { error }
    }
    return { error: null }
  }

  const removeFromRoster = async (trainingId, playerId) => {
    const { error } = await supabase.rpc('remove_training_roster_player', {
      p_training_id: trainingId,
      p_player_id: playerId
    })
    if (error) {
      notificationStore.error('Could Not Remove Player', error.message)
      return { error }
    }
    return { error: null }
  }

  const clear = () => {
    events.value = []
    roster.value = []
    registrations.value = []
  }

  return {
    events,
    roster,
    registrations,
    loadEvents,
    saveEvent,
    deleteEvent,
    loadRoster,
    loadRegistrations,
    register,
    checkoutRegistration,
    addRosterPlayer,
    staffRegister,
    cancelRegistration,
    removeFromRoster,
    clear
  }
})
