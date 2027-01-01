import { reactive, ref } from 'vue'

export function useFormErrors() {
  const errors = reactive({})
  const summary = ref('')

  const clearErrors = () => {
    Object.keys(errors).forEach((key) => { delete errors[key] })
    summary.value = ''
  }

  const setError = (field, message) => {
    errors[field] = message
  }

  const fail = (message = 'Fix the marked fields, then try again.') => {
    summary.value = message
    return false
  }

  const finish = () => {
    const first = Object.values(errors).find(Boolean)
    if (!first) {
      summary.value = ''
      return true
    }
    summary.value = first
    return false
  }

  return { errors, summary, clearErrors, setError, fail, finish }
}

export const requiredText = (value, label) => {
  if (value == null || String(value).trim() === '') return `${label} is required.`
  return ''
}
