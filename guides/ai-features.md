# AI features

Read this before designing or changing any feature that calls an AI model.

## Look first

Read how `onyx` or `OpenJarvis` handles something similar before designing ours.

## Design checklist

Answer each of these in the design proposal:

1. **Job:** what the model does, in one sentence, and why plain code can't do it.
2. **Data:** what goes to the model, and which tier of the AI data policy in CLAUDE.md it falls under. Local model or cloud?
3. **Cost:** rough cost per call and per month at my real usage. Set a hard cap on any API key.
4. **Untrusted input:** which inputs come from outside (web, email, files, user text). Treat them as data, never instructions. Keep them clearly separated from the system prompt.
5. **Tools and permissions:** if the model can act (call tools, write files, send messages), give it the least power it needs. Anything destructive or outward-facing needs my confirmation in the app. Never give tools to a model that reads untrusted content without that confirmation step.
6. **Output:** use structured output (JSON with a schema) when code consumes the result. Validate it before use.
7. **Fallback:** what the app does when the model fails, times out, is rate-limited or returns nonsense. The app must still work without AI.

## Evals (required)

- Every AI feature gets a small eval set: 10–20 sample inputs with expected outputs or pass/fail rules. Include tricky cases and at least one prompt-injection attempt.
- Run the evals before every change to the prompt, model or settings, and record the score in `docs/decisions.md`.
- Never claim an AI feature "works" from one good-looking answer.

## Logging

- Log what was sent to an outside model (which feature, when, roughly how much), but never the personal content itself and never secrets.
- Log errors and fallbacks so I can see how often AI fails.

## Learning

AI features are my main learning area. In learn mode, explain each decision above in plain words and add it to `docs/decisions.md`.
