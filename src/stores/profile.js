import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'

const PROFILE_SELECT = 'id, email, first_name, last_name, theme_preference, account_kind, avatar_url, rankings_sport_id, rankings_age_group, rankings_gender, rankings_skill_level, rankings_team_name'

export const useProfileStore = defineStore('profile', () => {
  const profile = ref(null)
  const loading = ref(true)
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  const accountKind = computed(() => profile.value?.account_kind || 'manager')
  const isPlayerSide = computed(() => accountKind.value === 'player')
  const displayName = computed(() => {
    const full = `${profile.value?.first_name || ''} ${profile.value?.last_name || ''}`.trim()
    return full || 'Your profile'
  })

  const loadProfile = async () => {
    if (!authStore.user?.id) {
      profile.value = null
      return { data: null, error: null }
    }

    loading.value = true
    try {
      const { data, error } = await supabase
        .from('user_profiles')
        .select(PROFILE_SELECT)
        .eq('id', authStore.user.id)
        .maybeSingle()

      if (error) throw error

      if (!data) {
        const kind = authStore.user.user_metadata?.account_kind === 'player' ? 'player' : 'manager'
        const { data: inserted, error: insertError } = await supabase
          .from('user_profiles')
          .insert([{
            id: authStore.user.id,
            email: authStore.user.email || '',
            account_kind: kind
          }])
          .select(PROFILE_SELECT)
          .single()
        if (insertError) throw insertError
        profile.value = inserted
        return { data: inserted, error: null }
      }

      profile.value = data
      return { data, error: null }
    } catch (error) {
      console.error('Error loading profile:', error)
      profile.value = {
        id: authStore.user.id,
        email: authStore.user.email || '',
        account_kind: authStore.user.user_metadata?.account_kind === 'player' ? 'player' : 'manager'
      }
      return { data: profile.value, error }
    } finally {
      loading.value = false
    }
  }

  const validateImage = (file) => {
    const allowedTypes = ['image/jpeg', 'image/png', 'image/gif', 'image/webp']
    if (!allowedTypes.includes(file.type)) {
      throw new Error('Please upload a JPEG, PNG, GIF, or WebP image')
    }
    if (file.size > 5 * 1024 * 1024) {
      throw new Error('File size must be less than 5MB')
    }
  }

  const uploadAvatarFile = async (file, folder) => {
    validateImage(file)
    const fileExt = file.name.split('.').pop().toLowerCase()
    const fileName = `${folder}/avatar.${fileExt}`
    const { error: uploadError } = await supabase.storage
      .from('profile-avatars')
      .upload(fileName, file, { cacheControl: '3600', upsert: true })
    if (uploadError) throw uploadError
    const { data: urlData } = supabase.storage.from('profile-avatars').getPublicUrl(fileName)
    return `${urlData.publicUrl}?t=${Date.now()}`
  }

  const saveOwnProfile = async ({ firstName, lastName, photoFile }) => {
    try {
      let avatarUrl = profile.value?.avatar_url || null
      if (photoFile) {
        avatarUrl = await uploadAvatarFile(photoFile, `users/${authStore.user.id}`)
      }
      const { data, error } = await supabase.rpc('update_own_profile', {
        first_name_text: firstName || '',
        last_name_text: lastName || '',
        avatar_url_text: avatarUrl
      })
      if (error) throw error
      await loadProfile()
      notificationStore.success('Profile Saved', 'Your name and photo were updated.')
      return { data, error: null }
    } catch (error) {
      notificationStore.error('Could Not Save Profile', error.message)
      return { data: null, error }
    }
  }

  const saveRankingsDefault = async ({ sportId, ageGroup, gender, skillLevel, teamName }) => {
    if (!authStore.user?.id) return { error: null }
    const { error } = await supabase
      .from('user_profiles')
      .update({
        rankings_sport_id: sportId || null,
        rankings_age_group: ageGroup || null,
        rankings_gender: gender || null,
        rankings_skill_level: skillLevel || null,
        rankings_team_name: teamName || null
      })
      .eq('id', authStore.user.id)
    if (error) {
      console.error('Error saving rankings default:', error)
      return { error }
    }
    if (profile.value) {
      profile.value = {
        ...profile.value,
        rankings_sport_id: sportId || null,
        rankings_age_group: ageGroup || null,
        rankings_gender: gender || null,
        rankings_skill_level: skillLevel || null,
        rankings_team_name: teamName || null
      }
    }
    return { error: null }
  }

  const savePlayerAvatar = async (playerId, photoFile) => {
    try {
      const avatarUrl = await uploadAvatarFile(photoFile, `players/${playerId}`)
      const { error } = await supabase.rpc('set_player_avatar', {
        player_uuid: playerId,
        avatar_url_text: avatarUrl
      })
      if (error) throw error
      return { data: avatarUrl, error: null }
    } catch (error) {
      notificationStore.error('Could Not Save Photo', error.message)
      return { data: null, error }
    }
  }

  const clearProfile = () => {
    profile.value = null
  }

  return {
    profile,
    loading,
    accountKind,
    isPlayerSide,
    displayName,
    loadProfile,
    saveOwnProfile,
    saveRankingsDefault,
    savePlayerAvatar,
    clearProfile
  }
})
