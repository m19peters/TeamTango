// Sport-specific age and level labels from docs/sport-structure.md.
// Existing teams may still hold older shared labels; callers keep those visible.

const yearly = (start, end, prefix = false) => {
  const labels = []
  for (let age = start; age <= end; age += 1) {
    labels.push(prefix ? `U${age}` : `${age}U`)
  }
  return labels
}

export const SPORT_OPTIONS = {
  Hockey: {
    ageGroups: [
      '6U', '8U', '10U', '12U', '13-only', '14U', '15-only', '16U', '18U', '19U',
      'U7', 'U9', 'U11', 'U13', 'U15', 'U18', 'U21'
    ],
    levels: ['Tier I', 'Tier II', 'AAA', 'AA', 'A', 'B', 'House']
  },
  Baseball: {
    ageGroups: [
      ...yearly(4, 18),
      'Tee Ball', 'Minor League', 'Majors', 'Intermediate 50/70', 'Junior', 'Senior'
    ],
    levels: ['Open', 'Major', 'AAA', 'AA', 'A', 'Recreational']
  },
  Basketball: {
    ageGroups: [
      ...yearly(7, 14),
      '15U/9th', '16U/10th', '17U/11th', '19U/12th',
      '2nd Grade', '3rd Grade', '4th Grade', '5th Grade', '6th Grade',
      '7th Grade', '8th Grade', '9th Grade', '10th Grade', '11th Grade', '12th Grade'
    ],
    levels: ['Division I', 'Division II', 'Division III']
  },
  Football: {
    ageGroups: [
      ...yearly(5, 18),
      'Tiny-Mite', 'Mitey-Mite', 'Junior Peewee', 'Peewee',
      'Junior Varsity', 'Varsity', 'Junior Bantam', 'Bantam',
      'High School'
    ],
    levels: ['DI', 'DII', 'DIII']
  },
  Soccer: {
    ageGroups: yearly(6, 19, true),
    levels: ['Recreational', 'Select', 'Premier', 'ECNL']
  },
  Lacrosse: {
    ageGroups: ['6U', '8U', '10U', '12U', '14U', 'High School'],
    levels: ['AA', 'A', 'B', 'C', 'Recreational']
  },
  Softball: {
    ageGroups: [
      ...yearly(6, 16),
      '18U',
      'Tee Ball', 'Minor League', 'Majors', 'Junior', 'Senior'
    ],
    levels: ['USA ES', 'A', 'B', 'C', 'Rec/All-Star']
  },
  Volleyball: {
    ageGroups: yearly(8, 18),
    levels: ['Open', 'National', 'USA', 'Liberty', 'American', 'Freedom', 'Patriot', 'Club']
  },
  'Field Hockey': {
    ageGroups: ['U8', 'U10', 'U12', 'U14', 'U16', 'U19', 'High School'],
    levels: ['High', 'Medium', 'Low']
  }
}

const LEGACY_AGE_GROUPS = [
  '6U', '7U', '8U', '9U', '10U', '11U', '12U', '13U', '14U', '15U', '16U', '17U', '18U', '18+'
]
const LEGACY_LEVELS = ['Beginner', 'Intermediate', 'Advanced', 'Elite']

export function getSportAgeGroups(sportName) {
  if (!sportName) return []
  return SPORT_OPTIONS[sportName]?.ageGroups || LEGACY_AGE_GROUPS
}

export function getSportLevels(sportName) {
  if (!sportName) return []
  return SPORT_OPTIONS[sportName]?.levels || LEGACY_LEVELS
}

export function withCurrentValue(options, currentValue) {
  if (!currentValue || options.includes(currentValue)) {
    return options
  }
  return [...options, currentValue]
}

export function skillDistance(sportName, left, right) {
  if (!left || !right) return null
  if (left === right) return 0
  const levels = getSportLevels(sportName)
  const leftIndex = levels.indexOf(left)
  const rightIndex = levels.indexOf(right)
  if (leftIndex === -1 || rightIndex === -1) return null
  return Math.abs(leftIndex - rightIndex)
}

function parseAgeNumber(ageGroup) {
  if (!ageGroup) return null
  if (ageGroup === '18+' || /high school/i.test(ageGroup)) return 18
  if (/tee ball/i.test(ageGroup)) return 5
  const match = String(ageGroup).match(/(\d+)/)
  return match ? parseInt(match[1], 10) : null
}

export function ageDistance(sportName, left, right) {
  if (!left || !right) return 99
  if (left === right) return 0
  const ages = getSportAgeGroups(sportName)
  const leftIndex = ages.indexOf(left)
  const rightIndex = ages.indexOf(right)
  if (leftIndex !== -1 && rightIndex !== -1) {
    return Math.abs(leftIndex - rightIndex)
  }
  const leftAge = parseAgeNumber(left)
  const rightAge = parseAgeNumber(right)
  if (leftAge == null || rightAge == null) return 99
  return Math.abs(leftAge - rightAge)
}
