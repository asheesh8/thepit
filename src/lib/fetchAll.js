const PAGE = 1000

/**
 * Every row of a query. The database sends 1,000 at most per request, so this
 * asks page by page. `makeQuery` builds the query afresh for each page and must
 * sort on something unique, or rows can repeat or go missing between pages.
 */
export async function fetchAll(makeQuery) {
  const rows = []
  for (let from = 0; ; from += PAGE) {
    const { data, error } = await makeQuery().range(from, from + PAGE - 1)
    if (error) return { data: null, error }
    rows.push(...(data || []))
    if ((data || []).length < PAGE) return { data: rows, error: null }
  }
}
