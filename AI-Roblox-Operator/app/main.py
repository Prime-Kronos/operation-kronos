import json
import os
import secrets
import uuid
from datetime import datetime, timezone
from typing import Any

from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, Field

app = FastAPI(title="AI Roblox Operator", version="1.1.0")

ALLOWED_ACTIONS = {"say", "look_at", "move_to_marker", "collect_test_item", "wait"}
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
        item = {"type": action["type"]}
        if item["type"] == "say":
            item["text"] = str(action.get("text", "Hello from Operator"))[:120]
        elif item["type"] == "look_at":
            item["target"] = str(action.get("target", "workspace"))[:40]
        elif item["type"] == "move_to_marker":
            item["marker"] = str(action.get("marker", "BlueMarker"))[:40]
        elif item["type"] == "collect_test_item":
            item["item"] = str(action.get("item", "TestItem"))[:40]
        elif item["type"] == "wait":
            try:
                item["seconds"] = max(0, min(5, float(action.get("seconds", 1))))
            except (TypeError, ValueError):
                item["seconds"] = 1
        clean.append(item)
    return {"actions": clean}


@app.get("/")
def root():
    return {
        "name": "AI Roblox Operator",
        "status": "online",
        "scope": "Roblox Studio owned test experiences",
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
        "You are a planner for a developer-owned Roblox Studio test experience. "
        "Return JSON only with an actions array. Allowed action types only: "
        "say(text), look_at(target), move_to_marker(marker), "
        "collect_test_item(item), wait(seconds). "
        "Never generate Lua or code. Never propose actions in third-party games, "
        "account automation, exploits, anti-cheat bypass, or unauthorized access. "
        'If a request is outside scope, return {"actions":[]}.'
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
