import base64
import json
import logging
import os
import time
import uuid as uuidlib
from datetime import datetime, timedelta, timezone
from decimal import Decimal

import boto3
from boto3.dynamodb.conditions import Attr, Key
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

TABLE_NAME = os.environ["TABLE_NAME"]

CATEGORIES = [
    c.strip()
    for c in os.environ.get("CATEGORIES", "School,Work,Physical Activity,Personal,Others").split(",")
    if c.strip()
]

DEFAULT_UTC_OFFSET_HOURS = int(os.environ.get("DEFAULT_UTC_OFFSET_HOURS", "8"))
ALLOWED_ORIGIN = os.environ.get("ALLOWED_ORIGIN", "*")

table = boto3.resource("dynamodb").Table(TABLE_NAME)

STATUSES = {"completed", "incomplete"}
MAX_TS = 99_999_999_999


# ---------- helpers ----------
class ApiError(Exception):
    def __init__(self, status, message):
        super().__init__(message)
        self.status, self.message = status, message


def _json_default(o):
    if isinstance(o, Decimal):
        return int(o) if o == o.to_integral_value() else float(o)
    raise TypeError(f"Cannot serialize {type(o)}")


def respond(status, body=None):
    return {
        "statusCode": status,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": ALLOWED_ORIGIN,
        },
        "body": json.dumps(body if body is not None else {}, default=_json_default),
    }


def get_body(event):
    raw = event.get("body") or "{}"
    if event.get("isBase64Encoded"):
        raw = base64.b64decode(raw).decode()
    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        raise ApiError(400, "Body must be valid JSON")
    if not isinstance(data, dict):
        raise ApiError(400, "Body must be a JSON object")
    return data


def get_user(event):
    """The app sends the user id as uuid (userUuid still accepted): ?uuid=... on GET/DELETE, JSON body on POST/PATCH."""
    q = event.get("queryStringParameters") or {}
    uid = q.get("uuid") or q.get("userUuid")
    if not uid:
        body = get_body(event)
        uid = body.get("uuid") or body.get("userUuid")
    if not uid:
        raise ApiError(401, "Missing uuid")
    return str(uid)


def get_task_id(event, body):
    """taskId from the URL (/tasks/{taskId}) or from the JSON body (/tasks/update, /tasks/delete)."""
    tid = (event.get("pathParameters") or {}).get("taskId") or body.get("taskId")
    tid = str(tid or "").strip()
    if not tid:
        raise ApiError(400, "taskId is required")
    return tid


def parse_iso(value, field):
    """ISO-8601 -> (epoch seconds, date string). No UTC offset = assume DEFAULT_UTC_OFFSET_HOURS."""
    text = str(value or "").strip().replace("Z", "+00:00").replace(" ", "+")
    try:
        dt = datetime.fromisoformat(text)
    except ValueError:
        raise ApiError(400, f"{field} must be ISO-8601, e.g. 2026-12-10T17:00:00")
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone(timedelta(hours=DEFAULT_UTC_OFFSET_HOURS)))
    return int(dt.timestamp()), dt.date().isoformat()


def iso_utc(ts):
    return datetime.fromtimestamp(ts, timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def as_bool(v):
    return v if isinstance(v, bool) else str(v).strip().lower() == "true"


def clean_title(v):
    v = str(v or "").strip()
    if not 1 <= len(v) <= 120:
        raise ApiError(400, "title is required (1-120 characters)")
    return v


def clean_description(v):
    v = str(v or "").strip()
    if len(v) > 1000:
        raise ApiError(400, "description must be 1000 characters or fewer")
    return v


def clean_category(v):
    v = str(v or "").strip().lower()
    for c in CATEGORIES:
        if c.lower() == v:
            return c
    raise ApiError(400, f"category must be one of: {', '.join(CATEGORIES)}")


def encode_token(key):
    return base64.urlsafe_b64encode(json.dumps(key, default=_json_default).encode()).decode()


def decode_token(token, user):
    if not token:
        return None
    try:
        key = json.loads(base64.urlsafe_b64decode(token.encode()))
    except Exception:
        raise ApiError(400, "Invalid nextToken")
    if key.get("uuid") != user:
        raise ApiError(400, "Invalid nextToken")
    return key


def serialize(item, now=None):
    """DynamoDB item -> the JSON keys TaskModel.fromJson reads."""
    due = item.get("dueAt")
    completed = item.get("status") == "completed"
    return {
        "taskId": item["taskid"],
        "uuid": item["uuid"],
        "userUuid": item["uuid"],  # remove once the app no longer reads "userUuid"
        "title": item.get("title", ""),
        "description": item.get("description", ""),
        "category": item.get("category", "Others"),
        # returned exactly as the app sent it, so the app shows the same time it saved
        "dueDate": item.get("dueDate") or (iso_utc(int(due)) if due is not None else None),
        "isCompleted": completed,
        "status": "Complete" if completed else "Incomplete",
        "createdAt": str(item.get("createdAt", "")),
        "completedAt": item.get("completedAt"),
        "removeStartingDate": item.get("removeStartingDate"),
    }


def load_task(user, taskid):
    item = table.get_item(Key={"uuid": user, "taskid": taskid}).get("Item")
    if not item:
        raise ApiError(404, "Task not found")
    return item


# ---------- routes ----------
def create_task(event, user):
    body = get_body(event)
    raw_due = str(body.get("dueDate") or "").strip()
    due, task_date = parse_iso(raw_due, "dueDate")
    category = clean_category(body.get("category"))
    now = int(time.time())
    item = {
        "uuid": user,
        "taskid": str(uuidlib.uuid4()),  # the app's own taskId is ignored; the app uses the one returned in data
        "title": clean_title(body.get("title")),
        "description": clean_description(body.get("description")),
        "category": category,
        "taskDate": task_date,
        "dueDate": raw_due,
        "dueAt": due,
        "categoryDueAt": f"{category}#{due:011d}",
        "status": "incomplete",
        "createdAt": iso_utc(now),
        "updatedAt": now,
    }
    table.put_item(Item=item, ConditionExpression="attribute_not_exists(taskid)")
    return respond(200, {"message": "Task logged!", "data": serialize(item, now)})


def list_tasks(event, user):
    q = event.get("queryStringParameters") or {}
    status = q.get("status")
    if status and status not in STATUSES:
        raise ApiError(400, "status must be one of: completed, incomplete")
    category = clean_category(q["category"]) if q.get("category") else None
    order = q.get("order", "asc")
    if order not in ("asc", "desc"):
        raise ApiError(400, "order must be asc or desc")
    try:
        limit = max(1, min(int(q.get("limit", 1000)), 1000))
    except ValueError:
        raise ApiError(400, "limit must be an integer")

    now = int(time.time())
    lo = parse_iso(q["from"], "from")[0] if q.get("from") else 0
    hi = parse_iso(q["to"], "to")[0] if q.get("to") else MAX_TS
    if lo > hi:
        return respond(200, {"tasks": [], "nextToken": None})

    if category:
        kwargs = {
            "IndexName": "byCategory",
            "KeyConditionExpression": Key("uuid").eq(user)
            & Key("categoryDueAt").between(f"{category}#{lo:011d}", f"{category}#{hi:011d}"),
        }
    else:
        kwargs = {
            "IndexName": "byDueAt",
            "KeyConditionExpression": Key("uuid").eq(user) & Key("dueAt").between(lo, hi),
        }
    kwargs["ScanIndexForward"] = order == "asc"
    if status:
        kwargs["FilterExpression"] = Attr("status").eq("completed" if status == "completed" else "incomplete")

    items, last = [], decode_token(q.get("nextToken"), user)
    for _ in range(20):  # filters can return short pages, so keep reading up to the limit
        if last:
            kwargs["ExclusiveStartKey"] = last
        kwargs["Limit"] = limit - len(items)
        r = table.query(**kwargs)
        items += r["Items"]
        last = r.get("LastEvaluatedKey")
        if not last or len(items) >= limit:
            break

    today_str = datetime.now(timezone(timedelta(hours=DEFAULT_UTC_OFFSET_HOURS))).date().isoformat()
    visible_items = [
        i for i in items
        if not i.get("removeStartingDate") or str(i["removeStartingDate"]) > today_str
    ]

    return respond(200, {
        "tasks": [serialize(i, now) for i in visible_items],
        "nextToken": encode_token(last) if last else None,
    })


def update_task(event, user):
    body = get_body(event)
    taskid = get_task_id(event, body)
    editable = {"title", "description", "category", "dueDate", "isCompleted", "removeStartingDate"}
    if not (set(body) & editable):
        raise ApiError(400, f"Provide one or more of: {', '.join(sorted(editable))}")

    current = load_task(user, taskid)
    now = int(time.time())
    changes, removes = {"updatedAt": now}, []

    if "title" in body:
        changes["title"] = clean_title(body["title"])
    if "description" in body:
        changes["description"] = clean_description(body["description"])
    if "removeStartingDate" in body:
        val = str(body["removeStartingDate"] or "").strip()
        if val:
            changes["removeStartingDate"] = val
        else:
            removes.append("removeStartingDate")
    category, due = current.get("category"), current.get("dueAt")
    if "category" in body:
        category = changes["category"] = clean_category(body["category"])
    if "dueDate" in body:
        raw = str(body["dueDate"]).strip()
        due, changes["taskDate"] = parse_iso(raw, "dueDate")
        changes["dueAt"], changes["dueDate"] = due, raw
    if ("category" in body or "dueDate" in body) and category and due is not None:
        changes["categoryDueAt"] = f"{category}#{int(due):011d}"
    if "isCompleted" in body:
        if as_bool(body["isCompleted"]):
            changes["status"], changes["completedAt"] = "completed", now
        else:
            changes["status"] = "incomplete"
            removes.extend(["completedAt", "approvedBy", "approvalStatus", "proofImageKey"])

    names = {f"#{k}": k for k in [*changes, *removes]}
    expr = "SET " + ", ".join(f"#{k} = :{k}" for k in changes)
    if removes:
        expr += " REMOVE " + ", ".join(f"#{k}" for k in removes)
    r = table.update_item(
        Key={"uuid": user, "taskid": taskid},
        UpdateExpression=expr,
        ExpressionAttributeNames=names,
        ExpressionAttributeValues={f":{k}": v for k, v in changes.items()},
        ConditionExpression="attribute_exists(taskid)",
        ReturnValues="ALL_NEW",
    )
    return respond(200, {"message": "Task updated.", "data": serialize(r["Attributes"], now)})


def delete_task(event, user):
    taskid = get_task_id(event, get_body(event))
    table.delete_item(Key={"uuid": user, "taskid": taskid})  # no error if it is already gone
    return respond(200, {"message": "Task deleted."})


ROUTES = {
    "GET /tasks": list_tasks,
    "POST /tasks": create_task,
    "POST /tasks/update": update_task,
    "POST /tasks/delete": delete_task,
    "PATCH /tasks/{taskId}": update_task,
    "DELETE /tasks/{taskId}": delete_task,
}


def lambda_handler(event, context):
    try:
        handler = ROUTES.get(f"{event.get('httpMethod')} {event.get('resource')}")
        if not handler:
            raise ApiError(404, "Route not found")
        return handler(event, get_user(event))
    except ApiError as e:
        return respond(e.status, {"error": e.message})
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return respond(404, {"error": "Task not found"})
        logger.exception("AWS error")
        return respond(500, {"error": "Internal server error"})
    except Exception:
        logger.exception("Unhandled error")
        return respond(500, {"error": "Internal server error"})