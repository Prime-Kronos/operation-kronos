import json
import os
import secrets
import uuid
from datetime import datetime, timezone
from typing import Any

from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, Field

app = FastAPI(title="AI Roblox Operator", version="1.2.0")

PALETTES = {"blue", "purple", "green", "dark", "orange"}
ALLOWED_ACTIONS = {
    "create_gui", "delete_gui", "set_gui_color",
    "set_gui_title", "add_button", "clear_generated_gui",
}
MAX_ACTIONS = 8


class PlanRequest(BaseModel):
    command: str = Field(min_length=1, max_length=500)


def require_operator_token(token: str | None) -> None:
    expected = os.getenv("OPERATOR_API_TOKEN")
    if not expected:
        raise HTTPException(503, "OPERATOR_API_TOKEN is not configured")
    if not token or not secrets.compare_digest(token, expected):
        raise HTTPException(401, "Invalid operator token")


def get_db():
    url = os.getenv("DATABASE_URL")
    if not url:
        return None
    import psycopg
    return psycopg.connect(url)


def ensure_schema(db) -> None:
    with db.cursor() as cur:
        cur.execute("""
            CREATE TABLE IF NOT EXISTS operator_tasks (
                task_id TEXT PRIMARY KEY,
                command TEXT NOT NULL,
                plan JSONB NOT NULL,
                created_at TIMESTAMPTZ NOT NULL
            )
        """)


def validate_plan(plan: Any) -> dict:
    if not isinstance(plan, dict) or not isinstance(plan.get("actions"), list):
        raise ValueError("Model returned an invalid plan")
    clean = []
    for action in plan["actions"][:MAX_ACTIONS]:
        if not isinstance(action, dict) or action.get("type") not in ALLOWED_ACTIONS:
            continue
        kind = action["type"]
        item = {"type": kind}
        if kind in {"create_gui", "set_gui_title"}:
            item["title"] = str(action.get("title", "AI Generated GUI"))[:40]
        elif kind == "set_gui_color":
            color = str(action.get("color", "blue")).lower()
            item["color"] = color if color in PALETTES else "blue"
        elif kind == "add_button":
            item["label"] = str(action.get("label", "New Button"))[:28]
        clean.append(item)
    return {"actions": clean}


@app.get("/")
def root():
    return {
        "name": "AI Roblox Operator",
        "status": "online",
        "scope": "Roblox Studio local GUI assistant",
    }


@app.get("/health")
def health():
    return {"ok": True}


@app.post("/plan")
def create_plan(
    req: PlanRequest,
    operator_token: str | None = Header(default=None, alias="X-Operator-Token"),
):
    require_operator_token(operator_token)
    api_key = os.getenv("GROQ_API_KEY")
    if not api_key:
        raise HTTPException(503, "GROQ_API_KEY is not configured")

    from groq import Groq

    client = Groq(api_key=api_key)
    system = (
        "You are an assistant that controls ONLY a generated GUI in the user's "
        "own Roblox Studio test experience. Return JSON only with an actions array. "
        "Allowed actions: create_gui(title), delete_gui(), set_gui_color(color), "
        "set_gui_title(title), add_button(label), clear_generated_gui(). "
        "Color must be one of blue, purple, green, dark, orange. "
        "Never generate or execute code, scripts, commands, HTTP requests, or "
        "arbitrary Roblox instances. Never control characters, accounts, inventory, "
        "other players, or third-party games. Never delete or edit existing game "
        "objects or scripts. If the request is outside scope, return {\"actions\":[]}."
    )
    try:
        completion = client.chat.completions.create(
            model=os.getenv("GROQ_MODEL", "llama-3.3-70b-versatile"),
            messages=[
                {"role": "system", "content": system},
                {"role": "user", "content": req.command},
            ],
            temperature=0.2,
            response_format={"type": "json_object"},
        )
        plan = validate_plan(json.loads(completion.choices[0].message.content))
    except Exception as exc:
        raise HTTPException(502, f"Planner failed: {type(exc).__name__}")

    task_id = str(uuid.uuid4())
    created_at = datetime.now(timezone.utc)
    db = get_db()
    if db:
        try:
            with db:
                ensure_schema(db)
                with db.cursor() as cur:
                    cur.execute(
                        """
                        INSERT INTO operator_tasks(task_id, command, plan, created_at)
                        VALUES (%s, %s, %s, %s)
                        """,
                        (task_id, req.command, json.dumps(plan), created_at),
                    )
        finally:
            db.close()

    return {
        "task_id": task_id,
        "created_at": created_at.isoformat(),
        "plan": plan,
    }


@app.get("/tasks/{task_id}")
def get_task(
    task_id: str,
    operator_token: str | None = Header(default=None, alias="X-Operator-Token"),
):
    require_operator_token(operator_token)
    db = get_db()
    if not db:
        raise HTTPException(503, "DATABASE_URL is not configured")
    try:
        with db.cursor() as cur:
            cur.execute(
                "SELECT task_id, command, plan, created_at "
                "FROM operator_tasks WHERE task_id = %s",
                (task_id,),
            )
            row = cur.fetchone()
            if not row:
                raise HTTPException(404, "Task not found")
            return {
                "task_id": row[0],
                "command": row[1],
                "plan": row[2],
                "created_at": row[3].isoformat(),
            }
    finally:
        db.close()
