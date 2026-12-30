import { defineStore } from 'pinia'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { startSessionCheck } from '../utils/session.js'
import { geocodeAddress } from '../services/geocoding.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'

export const TRAINING_SKILLS = ['beginner', 'intermediate', 'advanced', 'elite']

export const useTrainingStore = defineStore('trainings', () => {
  const trainings = ref([])
  const viewedTraining = ref(null)
  const loading = ref(false)
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  const attachSports = async (rows) => {
    const sportIds = [...new Set((rows || []).map(row => row.sport_id).filter(Boolean))]
    if (!sportIds.length) return (rows || []).map(row => ({ ...row, sports: null }))
    const { data } = await supabase.from('sports').select('id, name').in('id', sportIds)
    const sportsById = Object.fromEntries((data || []).map(sport => [sport.id, sport]))
    return (rows || []).map(row => ({ ...row, sports: sportsById[row.sport_id] || null }))
  }

  const loadMyTrainings = async () => {
    if (!authStore.user?.id) {
      trainings.value = []
      return { error: null }
    }
    const isCurrent = startSessionCheck()
    loading.value = true
    try {
      const { data, error } = await supabase.rpc('get_my_trainings')
      if (error) throw error
      if (!isCurrent()) return { error: null }
      trainings.value = await attachSports(data || [])
      return { error: null }
    } catch (error) {
      if (!isCurrent()) return { error: null }
      console.error('Error loading trainings:', error)
      notificationStore.error('Loading Failed', 'Failed to load trainings.')
      return { error }
    } finally {
      if (isCurrent()) loading.value = false
    }
  }

  const loadTraining = async (trainingId) => {
    if (!trainingId) return { data: null, error: null }
    const { data, error } = await supabase.rpc('get_training', { training_uuid: trainingId })
    if (error || !data) return { data: null, error }
    const [row] = await attachSports([data])
    viewedTraining.value = row
    const index = trainings.value.findIndex(item => item.id === row.id)
    if (index >= 0) trainings.value[index] = row
    else trainings.value = [...trainings.value, row]
    return { data: row, error: null }
  }

  const saveTraining = async (form, trainingId = null) => {
    try {
      if (!authStore.user?.id) throw new Error('Sign in to manage trainings')
      if (!form.name?.trim()) throw new Error('Training name is required')
      if (!form.sportId) throw new Error('Choose a sport')
      const payload = {
        name: form.name.trim(),
        sport_id: form.sportId,
        description: form.description?.trim() || null
      }
      const query = trainingId
        ? supabase.from('trainings').update(payload).eq('id', trainingId)
        : supabase.from('trainings').insert([{ ...payload, user_id: authStore.user.id }])
      const { data, error } = await query.select('*').single()
      if (error) throw error
      await loadMyTrainings()
      notificationStore.success('Training saved', data.name)
      return { data, error: null }
    } catch (error) {
      notificationStore.error('Training Save Failed', error.message)
      return { data: null, error }
    }
  }

  const deleteTraining = async (trainingId) => {
    const { error } = await supabase.rpc('delete_training', { p_training_id: trainingId })
    if (error) {
      notificationStore.error('Could Not Delete Training', error.message)
      return { error }
    }
    trainings.value = trainings.value.filter(row => row.id !== trainingId)
    if (viewedTraining.value?.id === trainingId) viewedTraining.value = null
    return { error: null }
  }

  const resolveLocation = async (label, placeId = null) => {
    const result = await geocodeAddress(label)
    return {
      location: label,
      placeId,
      latitude: result?.latitude ?? null,
      longitude: result?.longitude ?? null
    }
  }

  const clear = () => {
    trainings.value = []
    viewedTraining.value = null
    loading.value = false
  }

  return {
    trainings,
    viewedTraining,
    loading,
    loadMyTrainings,
    loadTraining,
    saveTraining,
    deleteTraining,
    resolveLocation,
    clear
  }
})
