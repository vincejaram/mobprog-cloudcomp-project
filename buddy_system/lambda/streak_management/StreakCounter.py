import json
import os
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import boto3
from boto3.dynamodb.conditions import Attr
from botocore.exceptions import ClientError

TABLE_NAME = os.environ["TABLE_NAME"]
TIMEZONE = ZoneInfo("Asia/Manila")

MAX_FREEZES = 2
MAX_RESTORES = 1

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(TABLE_NAME)


def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Headers": "Content-Type",
            "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
        },
        "body": json.dumps(body, default=str),
    }


def parse_body(event):
    body = event.get("body") or {}
    if isinstance(body, str):
        body = json.loads(body) if body else {}
    return body


def streak_key(uuid, friend_uuid=None):
    """Scopes the DynamoDB partition key per friend pair without altering table schema."""
    if friend_uuid and str(friend_uuid).strip():
        return f"{uuid}#{str(friend_uuid).strip()}"
    return uuid


def format_streak_payload(item, uuid, friend_uuid=None):
    """Ensures the returned object always exposes clean uuid and friendUuid fields."""
    payload = dict(item)
    payload["uuid"] = uuid
    if friend_uuid:
        payload["friendUuid"] = friend_uuid
    return payload


def default_streak(uuid, friend_uuid=None):
    item = {
        "uuid": streak_key(uuid, friend_uuid),
        "ownerUuid": uuid,
        "currentStreak": 0,
        "longestStreak": 0,
        "lastCompletedDate": None,
        "freezeBalance": 1,
        "restoreBalance": 1,
        "streakStatus": "inactive",
        "qualificationStreak": 0,
        "completionHistory": [],
        "freezeHistory": [],
        "restoreHistory": [],
        "rewardMilestones": [],
    }
    if friend_uuid:
        item["friendUuid"] = friend_uuid
    return item


def get_streak(uuid, friend_uuid=None):
    key = streak_key(uuid, friend_uuid)
    result = table.get_item(Key={"uuid": key})
    item = result.get("Item")

    if not item:
        return format_streak_payload(
            default_streak(uuid, friend_uuid), uuid, friend_uuid
        )

    item.setdefault("freezeBalance", 1)
    item.setdefault("restoreBalance", 1)
    item.setdefault("currentStreak", 0)
    item.setdefault("longestStreak", 0)
    item.setdefault("qualificationStreak", 0)
    item.setdefault("completionHistory", [])
    item.setdefault("freezeHistory", [])
    item.setdefault("restoreHistory", [])
    item.setdefault("rewardMilestones", [])

    if int(item["currentStreak"]) > 0:
        item["streakStatus"] = "active"
    else:
        item.setdefault("streakStatus", "inactive")

    return format_streak_payload(item, uuid, friend_uuid)


def award_milestone_rewards(item, old_streak, new_streak):
    """
    Milestone 1 = Freeze
    Milestone 2 = Restore
    Milestone 3 = Freeze
    Milestone 4 = Restore
    """
    claimed = set(int(x) for x in item.get("rewardMilestones", []))

    old_milestone = old_streak // 7
    new_milestone = new_streak // 7

    for milestone in range(old_milestone + 1, new_milestone + 1):
        if milestone in claimed:
            continue

        if milestone % 2 == 1:
            balance = int(item.get("freezeBalance", 0))
            if balance < MAX_FREEZES:
                item["freezeBalance"] = balance + 1
            reward = "freeze"
        else:
            balance = int(item.get("restoreBalance", 0))
            if balance < MAX_RESTORES:
                item["restoreBalance"] = balance + 1
            reward = "restore"

        claimed.add(milestone)
        print(
            "Milestone processed:",
            milestone,
            "Reward:",
            reward,
            "Inventory:",
            item.get("freezeBalance", 0),
            item.get("restoreBalance", 0),
        )

    item["rewardMilestones"] = sorted(claimed)


def get_history(uuid, friend_uuid=None):
    item = get_streak(uuid, friend_uuid)
    payload = {
        "uuid": uuid,
        "completionHistory": item.get("completionHistory", []),
        "freezeHistory": item.get("freezeHistory", []),
        "restoreHistory": item.get("restoreHistory", []),
        "rewardMilestones": item.get("rewardMilestones", []),
    }
    if friend_uuid:
        payload["friendUuid"] = friend_uuid
    return payload


def get_streak_status(uuid, friend_uuid=None):
    item = get_streak(uuid, friend_uuid)
    payload = {
        "uuid": uuid,
        "currentStreak": int(item.get("currentStreak", 0)),
        "longestStreak": int(item.get("longestStreak", 0)),
        "lastCompletedDate": item.get("lastCompletedDate"),
        "freezeBalance": int(item.get("freezeBalance", 1)),
        "restoreBalance": int(item.get("restoreBalance", 1)),
        "streakStatus": item.get("streakStatus", "inactive"),
        "qualificationStreak": int(item.get("qualificationStreak", 0)),
        "brokenStreak": int(item.get("brokenStreak", 0)),
        "brokenLastCompletedDate": item.get("brokenLastCompletedDate"),
        "brokenDate": item.get("brokenDate"),
        "updatedAt": item.get("updatedAt"),
    }
    if friend_uuid:
        payload["friendUuid"] = friend_uuid
    return payload


def record_completion(uuid, completed_date, friend_uuid=None):
    key = streak_key(uuid, friend_uuid)
    result = table.get_item(Key={"uuid": key})
    item = result.get("Item") or default_streak(uuid, friend_uuid)

    # Ensure DynamoDB primary key matches the composite key
    item["uuid"] = key
    item["ownerUuid"] = uuid
    if friend_uuid:
        item["friendUuid"] = friend_uuid

    current_streak = int(item.get("currentStreak", 0))
    longest_streak = int(item.get("longestStreak", 0))
    qualification_streak = int(item.get("qualificationStreak", 0))

    item.setdefault("freezeBalance", 1)
    item.setdefault("restoreBalance", 1)
    item.setdefault("completionHistory", [])
    item.setdefault("freezeHistory", [])
    item.setdefault("restoreHistory", [])
    item.setdefault("rewardMilestones", [])

    last_completed = item.get("lastCompletedDate")
    today = date.fromisoformat(completed_date)

    if last_completed == completed_date:
        return {
            "message": "Streak already counted for this date.",
            "streak": format_streak_payload(item, uuid, friend_uuid),
        }

    if last_completed:
        previous_date = date.fromisoformat(last_completed)

        if today < previous_date:
            return {
                "message": "Older completion date ignored.",
                "streak": format_streak_payload(item, uuid, friend_uuid),
            }

        if today == previous_date + timedelta(days=1):
            if current_streak > 0:
                old_streak = current_streak
                new_streak = current_streak + 1

                item["currentStreak"] = new_streak
                item["longestStreak"] = max(longest_streak, new_streak)
                item["streakStatus"] = "active"

                award_milestone_rewards(item, old_streak, new_streak)
            else:
                # Continue the initial three-day qualification.
                qualification_streak += 1

                if qualification_streak >= 3:
                    item["currentStreak"] = 1
                    item["longestStreak"] = max(longest_streak, 1)
                    item["streakStatus"] = "active"
                    item["qualificationStreak"] = 3
                else:
                    item["currentStreak"] = 0
                    item["qualificationStreak"] = qualification_streak
                    item["streakStatus"] = "inactive"
        else:
            # A date was missed.
            if current_streak > 0:
                item["brokenStreak"] = current_streak
                item["brokenLastCompletedDate"] = last_completed
                item["brokenDate"] = (
                    previous_date + timedelta(days=1)
                ).isoformat()

            item["currentStreak"] = 0
            item["qualificationStreak"] = 1
            item["streakStatus"] = "inactive"

            existing_broken_date = item.get("brokenDate")
            if existing_broken_date:
                broken_date_value = date.fromisoformat(existing_broken_date)
                if today > broken_date_value + timedelta(days=1):
                    item.pop("brokenStreak", None)
                    item.pop("brokenLastCompletedDate", None)
                    item.pop("brokenDate", None)
    else:
        # First qualifying completion for this friend pair.
        item["currentStreak"] = 0
        item["qualificationStreak"] = 1
        item["streakStatus"] = "inactive"

    completion_history = list(item.get("completionHistory", []))
    if completed_date not in completion_history:
        completion_history.append(completed_date)

    item["completionHistory"] = completion_history
    item["lastCompletedDate"] = completed_date
    item["updatedAt"] = datetime.now(TIMEZONE).isoformat()

    try:
        if last_completed is not None:
            condition = Attr("lastCompletedDate").eq(last_completed)
        else:
            condition = Attr("lastCompletedDate").not_exists()

        table.put_item(Item=item, ConditionExpression=condition)

    except ClientError as error:
        if error.response["Error"]["Code"] == "ConditionalCheckFailedException":
            latest = table.get_item(Key={"uuid": key}).get("Item", {})
            formatted_latest = format_streak_payload(latest, uuid, friend_uuid)

            if latest.get("lastCompletedDate") == completed_date:
                return {
                    "message": "Streak already counted for this date.",
                    "streak": formatted_latest,
                }

            return {
                "message": (
                    "The streak record changed during this request. "
                    "Please retry."
                ),
                "streak": formatted_latest,
            }

        raise

    return {
        "message": "Streak successfully updated.",
        "streak": format_streak_payload(item, uuid, friend_uuid),
    }


def lambda_handler(event, context):
    try:
        http_method = event.get("httpMethod", "")
        if not http_method:
            http_method = (
                event.get("requestContext", {})
                .get("http", {})
                .get("method", "")
            )

        if http_method == "OPTIONS":
            return response(200, {"message": "CORS preflight successful."})

        if http_method == "GET":
            query_params = event.get("queryStringParameters") or {}
            uuid = query_params.get("uuid")
            friend_uuid = (
                query_params.get("friendUuid")
                or query_params.get("buddyUuid")
            )

            if not uuid:
                return response(400, {"error": "Missing uuid query parameter."})

            path = (
                event.get("rawPath")
                or event.get("path")
                or event.get("requestContext", {})
                .get("http", {})
                .get("path", "")
            )

            if path.endswith("/history"):
                return response(
                    200,
                    {
                        "message": "Streak history retrieved.",
                        "history": get_history(uuid, friend_uuid),
                    },
                )

            if path.endswith("/status"):
                return response(
                    200,
                    {
                        "message": "Streak status retrieved.",
                        "status": get_streak_status(uuid, friend_uuid),
                    },
                )

            return response(
                200,
                {
                    "message": "Streak retrieved.",
                    "streak": get_streak(uuid, friend_uuid),
                },
            )

        if http_method == "POST":
            body = parse_body(event)
            uuid = body.get("uuid")
            friend_uuid = body.get("friendUuid") or body.get("buddyUuid")

            if not uuid:
                return response(400, {"error": "Missing uuid in request body."})

            completed_date = body.get("completedDate")
            if not completed_date:
                completed_date = datetime.now(TIMEZONE).date().isoformat()

            try:
                date.fromisoformat(completed_date)
            except (ValueError, TypeError):
                return response(
                    400, {"error": "Invalid completedDate. Use YYYY-MM-DD."}
                )

            return response(
                200,
                record_completion(uuid, completed_date, friend_uuid),
            )

        return response(405, {"error": "Method not allowed. Use GET or POST."})

    except Exception as error:
        print("ERROR:", str(error))
        return response(500, {"error": "Internal server error."})