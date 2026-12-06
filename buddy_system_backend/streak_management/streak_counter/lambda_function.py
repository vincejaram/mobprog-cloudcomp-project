
import json
import os
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import boto3
from boto3.dynamodb.conditions import Attr
from botocore.exceptions import ClientError

TABLE_NAME = os.environ["TABLE_NAME"]
TIMEZONE = ZoneInfo("Asia/Manila")

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(TABLE_NAME)


def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Headers": "Content-Type",
            "Access-Control-Allow-Methods": "GET,POST,OPTIONS"
        },
        "body": json.dumps(body, default=str)
    }


def parse_body(event):
    body = event.get("body") or {}

    if isinstance(body, str):
        body = json.loads(body) if body else {}

    return body


def get_streak(uuid):
    result = table.get_item(Key={"uuid": uuid})
    item = result.get("Item")

    if not item:
        return {
            "uuid": uuid,
            "currentStreak": 0,
            "longestStreak": 0,
            "lastCompletedDate": None,
            "freezeBalance": 1,
            "restoreBalance": 1,
            "streakStatus": "inactive",
            "completionHistory": []
        }

    # Supply the approved starting balances for older records
    item.setdefault("freezeBalance", 1)
    item.setdefault("restoreBalance", 1)
    item.setdefault("currentStreak", 0)
    item.setdefault("longestStreak", 0)
    item.setdefault("completionHistory", [])

    return item


def award_milestone_rewards(item, old_streak, new_streak):
    old_milestones = old_streak // 7
    new_milestones = new_streak // 7

    if new_milestones > old_milestones:
        item["freezeBalance"] = min(
            1, int(item.get("freezeBalance", 1)) + 1
        )
        item["restoreBalance"] = min(
            1, int(item.get("restoreBalance", 1)) + 1
        )


def get_history(uuid):
    result = table.get_item(Key={"uuid": uuid})
    item = result.get("Item")

    if not item:
        return {
            "uuid": uuid,
            "completionHistory": [],
            "freezeHistory": [],
            "restoreHistory": []
        }

    return {
        "uuid": uuid,
        "completionHistory": item.get("completionHistory", []),
        "freezeHistory": item.get("freezeHistory", []),
        "restoreHistory": item.get("restoreHistory", [])
    }


def get_streak_status(uuid):
    item = get_streak(uuid)

    return {
        "uuid": uuid,
        "currentStreak": int(item.get("currentStreak", 0)),
        "longestStreak": int(item.get("longestStreak", 0)),
        "lastCompletedDate": item.get("lastCompletedDate"),
        "freezeBalance": int(item.get("freezeBalance", 1)),
        "restoreBalance": int(item.get("restoreBalance", 1)),
        "streakStatus": item.get("streakStatus", "inactive"),
        "brokenStreak": int(item.get("brokenStreak", 0)),
        "brokenLastCompletedDate": item.get("brokenLastCompletedDate"),
        "brokenDate": item.get("brokenDate"),
        "updatedAt": item.get("updatedAt")
    }


def record_completion(uuid, completed_date):
    result = table.get_item(Key={"uuid": uuid})
    item = result.get("Item") or {"uuid": uuid}

    current_streak = int(item.get("currentStreak", 0))
    longest_streak = int(item.get("longestStreak", 0))

    # Existing records receive the approved starting balances
    item.setdefault("freezeBalance", 1)
    item.setdefault("restoreBalance", 1)
    item.setdefault("completionHistory", [])

    last_completed = item.get("lastCompletedDate")

    if last_completed == completed_date:
        return {
            "message": "Streak already counted for this date.",
            "streak": item
        }

    today = date.fromisoformat(completed_date)

    if last_completed:
        previous_date = date.fromisoformat(last_completed)

        if today < previous_date:
            return {
                "message": "Older completion date ignored.",
                "streak": item
            }

        if today == previous_date + timedelta(days=1):
            new_streak = current_streak + 1

        else:
            # Preserve the old streak so Restore can recover it
            if current_streak > 0:
                item["brokenStreak"] = current_streak
                item["brokenLastCompletedDate"] = last_completed
                item["brokenDate"] = (
                    previous_date + timedelta(days=1)
                ).isoformat()

            new_streak = 1

    else:
        new_streak = 1

    # Add the completion date to the history
    completion_history = list(item.get("completionHistory", []))

    if completed_date not in completion_history:
        completion_history.append(completed_date)

    item["completionHistory"] = completion_history

    item["currentStreak"] = new_streak
    item["longestStreak"] = max(longest_streak, new_streak)
    item["lastCompletedDate"] = completed_date
    item["streakStatus"] = "active"
    item["updatedAt"] = datetime.now(TIMEZONE).isoformat()

    award_milestone_rewards(item, current_streak, new_streak)

    # Preserve all existing attributes, including histories and balances
    try:
        if last_completed is not None:
            condition = Attr("lastCompletedDate").eq(last_completed)
        else:
            condition = Attr("lastCompletedDate").not_exists()

        table.put_item(
            Item=item,
            ConditionExpression=condition
        )

    except ClientError as error:
        if error.response["Error"]["Code"] == "ConditionalCheckFailedException":
            latest = table.get_item(Key={"uuid": uuid}).get("Item", {})

            if latest.get("lastCompletedDate") == completed_date:
                return {
                    "message": "Streak already counted for this date.",
                    "streak": latest
                }

            return {
                "message": "The streak record changed during this request. Please retry.",
                "streak": latest
            }

        raise

    return {
        "message": "Streak successfully updated.",
        "streak": item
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
            return response(200, {
                "message": "CORS preflight successful."
            })

        if http_method == "GET":
            query_params = event.get("queryStringParameters") or {}
            uuid = query_params.get("uuid")

            if not uuid:
                return response(400, {
                    "error": "Missing uuid query parameter."
                })

            path = (
                event.get("rawPath")
                or event.get("path")
                or event.get("requestContext", {})
                .get("http", {})
                .get("path", "")
            )

            if path.endswith("/history"):
                return response(200, {
                    "message": "Streak history retrieved.",
                    "history": get_history(uuid)
                })

            if path.endswith("/status"):
                return response(200, {
                    "message": "Streak status retrieved.",
                    "status": get_streak_status(uuid)
                })

            return response(200, {
                "message": "Streak retrieved.",
                "streak": get_streak(uuid)
            })

        if http_method == "POST":
            body = parse_body(event)
            uuid = body.get("uuid")

            if not uuid:
                return response(400, {
                    "error": "Missing uuid in request body."
                })

            completed_date = body.get("completedDate")

            if not completed_date:
                completed_date = datetime.now(TIMEZONE).date().isoformat()

            try:
                date.fromisoformat(completed_date)
            except (ValueError, TypeError):
                return response(400, {
                    "error": "Invalid completedDate. Use YYYY-MM-DD."
                })

            return response(200, record_completion(uuid, completed_date))

        return response(405, {
            "error": "Method not allowed. Use GET or POST."
        })

    except Exception as error:
        print("ERROR:", str(error))
        return response(500, {
            "error": "Internal server error."
        })
