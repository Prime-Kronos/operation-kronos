# AI Roblox Operator

A developer-owned Roblox Studio test assistant. Natural-language requests are converted by Groq into a small, validated action plan. The Roblox server script only previews approved actions in your own test experience.

## Safety and scope
- For your own Roblox Studio experience and test place only.
- No Delta executor, exploit injection, third-party game automation, anti-cheat bypass, account/session automation, or arbitrary Lua execution.
- Supported demo actions: `say`, `look_at`, `move_to_marker`, `collect_test_item`, `wait`.

## Backend
Set `GROQ_API_KEY` and `DATABASE_URL` in Render environment variables. `DATABASE_URL` is optional; without it, plans are returned but not persisted.

Build: `pip install -r requirements.txt`
Start: `uvicorn app.main:app --host 0.0.0.0 --port $PORT`

Endpoints:
- `GET /health`
- `POST /plan` with `{"command":"Say hello and move to the blue marker"}`
- `GET /tasks/{task_id}`

## Roblox Studio
Place `roblox/OperatorClient.server.lua` in `ServerScriptService` in your own test experience. It demonstrates safe plan validation and output; connect it to your own trusted backend integration only after adding authentication and request verification.
