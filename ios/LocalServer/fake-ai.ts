// Stands in for the AI, so no test ever costs money. It answers with what it was given.
Deno.serve(async (request) => {
  const asked = await request.json()
  const given: string = asked.messages[0].content
  if (given.includes('the AI is down')) return Response.json({ type: 'error', error: { type: 'invalid_request_error', message: 'down' } }, { status: 400 })
  return Response.json({
    id: 'msg_local', type: 'message', role: 'assistant', model: asked.model, stop_sequence: null,
    stop_reason: given.includes('the AI is cut off') ? 'max_tokens' : 'end_turn',
    usage: { input_tokens: 1, output_tokens: 1 },
    content: [{ type: 'text', text: `You chased it.\n\n${given}` }],
  })
})
