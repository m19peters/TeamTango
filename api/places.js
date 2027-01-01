import { createClient } from '@supabase/supabase-js'

function normalizeSupabaseUrl(rawUrl) {
  if (!rawUrl) return ''
  return rawUrl.replace(/\/+$/, '').replace(/\/rest\/v1$/, '')
}

async function readBody(req) {
  if (req.body && typeof req.body === 'object') return req.body
  const chunks = []
  for await (const chunk of req) chunks.push(chunk)
  const raw = Buffer.concat(chunks).toString('utf8')
  return raw ? JSON.parse(raw) : {}
}

const component = (components, type, short = false) => {
  const match = (components || []).find(item => (item.types || []).includes(type))
  if (!match) return ''
  return short ? (match.shortText || match.longText || '') : (match.longText || match.shortText || '')
}

async function requireUser(accessToken) {
  const supabaseUrl = normalizeSupabaseUrl(process.env.VITE_SUPABASE_URL || process.env.SUPABASE_URL || '')
  const supabaseAnonKey = process.env.VITE_SUPABASE_ANON_KEY || process.env.SUPABASE_ANON_KEY || ''
  if (!supabaseUrl || !supabaseAnonKey) {
    return { error: { status: 503, body: { error: 'Sign-in check is not configured.' } } }
  }
  if (!accessToken) {
    return { error: { status: 401, body: { error: 'Sign in to search places.' } } }
  }
  const supabase = createClient(supabaseUrl, supabaseAnonKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  })
  const { data, error } = await supabase.auth.getUser(accessToken)
  if (error || !data?.user) {
    return { error: { status: 401, body: { error: 'Sign in to search places.' } } }
  }
  const apiKey = process.env.GOOGLE_PLACES_API_KEY
  if (!apiKey) {
    return { error: { status: 503, body: { error: 'Place search is not configured.' } } }
  }
  return { apiKey }
}

export async function loadPlaceDetails({ placeId, accessToken }) {
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  const id = String(placeId || '').trim()
  if (!id) return { status: 400, body: { error: 'Choose a place from the list.' } }

  const response = await fetch(`https://places.googleapis.com/v1/places/${encodeURIComponent(id)}`, {
    headers: {
      'X-Goog-Api-Key': auth.apiKey,
      'X-Goog-FieldMask': 'id,displayName,formattedAddress,addressComponents,location'
    }
  })
  if (!response.ok) {
    const detail = await response.text()
    console.error('Place details failed:', response.status, detail.slice(0, 300))
    return { status: 502, body: { error: 'Place details failed.' } }
  }
  const payload = await response.json()
  const components = payload.addressComponents || []
  return {
    status: 200,
    body: {
      placeId: payload.id || id,
      label: payload.formattedAddress || payload.displayName?.text || '',
      name: payload.displayName?.text || '',
      city: component(components, 'locality') || component(components, 'postal_town') || component(components, 'sublocality'),
      state: component(components, 'administrative_area_level_1', true),
      zip: component(components, 'postal_code'),
      address: payload.formattedAddress || '',
      latitude: payload.location?.latitude ?? null,
      longitude: payload.location?.longitude ?? null
    }
  }
}

export async function searchPlaces({ query, accessToken }) {
  const supabaseUrl = normalizeSupabaseUrl(process.env.VITE_SUPABASE_URL || process.env.SUPABASE_URL || '')
  const supabaseAnonKey = process.env.VITE_SUPABASE_ANON_KEY || process.env.SUPABASE_ANON_KEY || ''
  if (!supabaseUrl || !supabaseAnonKey) {
    return { status: 503, body: { error: 'Sign-in check is not configured.' } }
  }
  if (!accessToken) {
    return { status: 401, body: { error: 'Sign in to search places.' } }
  }

  const supabase = createClient(supabaseUrl, supabaseAnonKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  })
  const { data, error } = await supabase.auth.getUser(accessToken)
  if (error || !data?.user) {
    return { status: 401, body: { error: 'Sign in to search places.' } }
  }

  const apiKey = process.env.GOOGLE_PLACES_API_KEY
  if (!apiKey) {
    return { status: 503, body: { error: 'Place search is not configured.' } }
  }

  const input = String(query || '').trim()
  if (input.length < 2) {
    return { status: 200, body: { suggestions: [] } }
  }

  const response = await fetch('https://places.googleapis.com/v1/places:autocomplete', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Goog-Api-Key': apiKey,
      'X-Goog-FieldMask': 'suggestions.placePrediction.placeId,suggestions.placePrediction.text,suggestions.placePrediction.structuredFormat'
    },
    body: JSON.stringify({
      input: input.slice(0, 120),
      includedRegionCodes: ['us', 'ca']
    })
  })

  if (!response.ok) {
    const detail = await response.text()
    console.error('Places autocomplete failed:', response.status, detail.slice(0, 300))
    return { status: 502, body: { error: 'Place search failed.' } }
  }

  const payload = await response.json()
  const suggestions = (payload.suggestions || [])
    .map(item => item.placePrediction)
    .filter(Boolean)
    .map(prediction => ({
      placeId: prediction.placeId,
      label: prediction.text?.text || prediction.structuredFormat?.mainText?.text || '',
      name: prediction.structuredFormat?.mainText?.text || prediction.text?.text || '',
      detail: prediction.structuredFormat?.secondaryText?.text || ''
    }))
    .filter(item => item.label)

  return { status: 200, body: { suggestions } }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }

  try {
    const body = await readBody(req)
    const header = req.headers.authorization || ''
    const accessToken = header.startsWith('Bearer ') ? header.slice(7) : ''
    const result = body.placeId
      ? await loadPlaceDetails({ placeId: body.placeId, accessToken })
      : await searchPlaces({ query: body.query, accessToken })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Place search error:', error)
    res.status(500).json({ error: 'Place search failed.' })
  }
}
