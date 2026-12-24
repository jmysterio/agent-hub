# AI features

Read this before designing or changing any feature that calls an AI model. The security rules for AI are in [security.md](security.md), rules 5 and 7; this file asks how your design meets them.

## Look first

Read how `onyx` or `OpenJarvis` handles something similar before designing ours.

## Design checklist

Answer each of these in the design proposal:

1. **Job:** what the model does, in one sentence, and why plain code can't do it.
2. **Data:** what goes to the model, and which tier of the AI data policy in CLAUDE.md it falls under. Local model or cloud?
3. **Cost:** rough cost per call and per month at my real usage, and where the hard spending cap is set ([rule 7](security.md#7-uploads-and-ai)).
4. **Untrusted input:** which inputs come from outside (web, email, files, user text), and how each is kept apart from the system prompt ([rule 7](security.md#7-uploads-and-ai)).
5. **Tools and permissions:** what the model can do (call tools, write files, send messages), and where the app asks for an OK first ([rule 7](security.md#7-uploads-and-ai)).
6. **Output:** use structured output (JSON with a schema) when code consumes the result. Validate it before use.
7. **Fallback:** what the app does when the model fails, times out, is rate-limited or returns nonsense. The app must still work without AI.

## Evals (required)

- Every AI feature gets a small eval set: 10–20 sample inputs with expected outputs or pass/fail rules. Include tricky cases and at least one prompt-injection attempt (attack 13 in [security.md](security.md)).
- Run the evals before every change to the prompt, model or settings, and record the score in `docs/decisions.md`.
- Never claim an AI feature "works" from one good-looking answer.

## Logging

- Log each call to an outside model the way [rule 5](security.md#5-privacy) says.
- Log errors and fallbacks so I can see how often AI fails.

## Learning

AI features are my main learning area. In learn mode, explain each decision above in plain words and add it to `docs/decisions.md`.
