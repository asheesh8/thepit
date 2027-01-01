// Stands in for the AI, so no test ever costs money. It answers with what it was given.
Deno.serve(async (request) => {
  const asked = await request.json()
  const given: string = asked.messages[0].content
  if (given.includes('the AI is down')) return Response.json({ type: 'error', error: { type: 'invalid_request_error', message: 'down' } }, { status: 400 })
  const answer = { message: '', verdict: 'You chased it.', happened: given, right: 'You logged it.', next: 'Wait for the sweep.' }
  if (given.includes('nothing to praise')) answer.right = ''
  // Both at once, to see that the kind words win.
  if (given.includes('in real trouble')) answer.message = 'This matters more than any trade.\n\nTalk to someone you trust.'
  if (given.includes('half an answer')) answer.next = ''
  const text = asked.output_config?.format?.type === 'json_schema' ? JSON.stringify(answer) : `You chased it.\n\n${given}`
  return Response.json({
    id: 'msg_local', type: 'message', role: 'assistant', model: asked.model, stop_sequence: null,
    stop_reason: given.includes('the AI is cut off') ? 'max_tokens' : 'end_turn',
    usage: { input_tokens: 1, output_tokens: 1 },
    content: [{ type: 'text', text }],
  })
})
