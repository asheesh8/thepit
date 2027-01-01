// A rule in dollars, as a percent of the account. Kept to four decimals, so
// $1,250 on a $50,000 account reads 2.5 and not 3.
export function toPercent(amount, size) {
  const pct = (Number(amount) / Number(size)) * 100
  return Number.isFinite(pct) ? Number(pct.toFixed(4)) : 0
}

// A percent typed in the form, back to dollars. `saved` is the account being
// edited: a rule nobody touched keeps the exact dollars it already had.
export function ruleAmount(size, pct, saved) {
  if (saved && Number(saved.size) === size && Number(pct) === toPercent(saved.amount, saved.size)) {
    return saved.amount
  }
  return Math.round(size * Number(pct)) / 100
}

// Blank means the fallback. 0 is a real balance: a blown account.
export function balanceOr(balance, fallback) {
  return String(balance ?? '').trim() === '' ? fallback : Number(balance)
}

export function payoutTotals(rows) {
  const sum = (...types) => rows
    .filter(row => types.includes(row.type))
    .reduce((total, row) => total + Number(row.amount || 0), 0)
  const received = sum('payout')
  const paid = sum('fee', 'reset')
  return { received, paid, net: received - paid }
}
