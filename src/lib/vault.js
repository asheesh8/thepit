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

const TRAILING_FIRM = /\b(topstep|apex)/i

// How much drawdown is used, and the balance at which the account fails.
// 'trailing' follows the highest balance, and can stop rising at a set level.
// 'static', or no choice yet, counts from the starting balance.
export function drawdownStatus(acct) {
  const size = Number(acct.account_size)
  const max = Number(acct.max_drawdown)
  const balance = Number(acct.current_balance)
  if (acct.drawdown_type !== 'trailing') {
    return { trailing: false, used: Math.max(0, size - balance) }
  }
  const highest = Number(acct.highest_balance ?? Math.max(size, balance))
  const stopsAt = acct.drawdown_stops_at == null ? Infinity : Number(acct.drawdown_stops_at)
  const failsAt = Math.min(highest - max, stopsAt)
  const left = Math.max(0, balance - failsAt)
  return { trailing: true, highest, failsAt, left, used: Math.max(0, max - left) }
}

// No choice yet, at a firm that usually follows the highest balance.
export function mayLookSafer(acct) {
  return !acct.drawdown_type && TRAILING_FIRM.test(acct.firm_name || '')
    && !['failed', 'withdrawn'].includes(acct.status)
}

// The highest balance to save. One the trader just typed is kept as it is.
// Otherwise it goes up with the balance and never down.
export function nextHighest(typed, saved, balance, size) {
  const blank = String(typed ?? '').trim() === ''
  if (!blank && (saved == null || Number(typed) !== Number(saved))) return Number(typed)
  return Math.max(blank ? size : Number(saved), balance)
}
