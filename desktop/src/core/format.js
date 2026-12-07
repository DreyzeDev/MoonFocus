export function time(seconds) {
  if (!Number.isFinite(seconds) || seconds < 0) return '0:00'
  const s = Math.floor(seconds)
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`
}

export const compact = (n) => new Intl.NumberFormat('en', { notation: 'compact' }).format(n)

export function greeting(date = new Date()) {
  const hour = date.getHours()
  if (hour >= 5 && hour < 12) return 'Good morning'
  if (hour >= 12 && hour < 18) return 'Good afternoon'
  return hour >= 18 && hour < 23 ? 'Good evening' : 'Late night listening'
}
