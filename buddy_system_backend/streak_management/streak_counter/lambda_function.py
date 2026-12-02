
import json
import os
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import boto3
from boto3.dynamodb.conditions import Key

TABLE_NAME = os.environ["TABLE_NAME"]
TIMEZONE = ZoneInfo("Asia/Manila")

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(TABLE_NAME)

def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*"
        },
        "body": json.dumps(body, default=str)
    }

def get_streak(uuid):
    result = table.get_item(
        Key={"uuid": uuid}
    )

    item = result.get("Item")

    if not item:
        return {
            "uuid": uuid,
            "currentStreak": 0,
            "longestStreak": 0,
            "lastCompletedDate": None,
            "streakStatus": "inactive"
        }

    return item

def record_completion(uuid, completed_date):
    result = table.get_item(
        Key={"uuid": uuid}
    )

    item = result.get("Item")

    if not item:
        item = {
            "uuid": uuid,
            "currentStreak": 0,
            "longestStreak": 0,
            "lastCompletedDate": None
        }

    current_streak = int(item.get("currentStreak", 0))
    longest_streak = int(item.get("longestStreak", 0))
    last_completed = item.get("lastCompletedDate")

    if last_completed == completed_date:
        return {
            "message": "Streak already counted for today.",
            "streak": item
        }

    today = date.fromisoformat(completed_date)

    if last_completed:
        previous_date = date.fromisoformat(last_completed)

        if today == previous_date + timedelta(days=1):
            current_streak += 1

        elif today > previous_date + timedelta(days=1):
            current_streak = 1

        else:
            return {
                "message": "Older completion date ignored.",
                "streak": item
            }
    else:

        current_streak = 1

    longest_streak = max(longest_streak, current_streak)

    updated_item = {
        "uuid": uuid,
        "currentStreak": current_streak,
        "longestStreak": longest_streak,
        "lastCompletedDate": completed_date,
        "streakStatus": "active",
        "updatedAt": datetime.now(TIMEZONE).isoformat()
    }

    table.put_item(Item=updated_item)

    return {
        "message": "Streak successfully updated.",
        "streak": updated_item
    }

def lambda_handler(event, context):

    try:

        http_method = event.get("httpMethod", "")

        if not http_method:
            http_method = event.get(
                "requestContext", {}
            ).get(
                "http", {}
            ).get("method", "")

        if http_method == "GET":

            query_params = event.get("queryStringParameters") or {}
            uuid = query_params.get("uuid")

            if not uuid:
                return response(400, {
                    "error": "Missing uuid query parameter."
                })

            streak = get_streak(uuid)

            return response(200, {
                "message": "Streak retrieved.",
                "streak": streak
            })

        elif http_method == "POST":

            body = event.get("body", {})

            if isinstance(body, str):
                body = json.loads(body) if body else {}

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
            except ValueError:
                return response(400, {
                    "error": "Invalid completedDate. Use YYYY-MM-DD."
                })

            result = record_completion(uuid, completed_date)

            return response(200, result)

        else:
            return response(405, {
                "error": "Method not allowed. Use GET or POST."
            })

    except Exception as e:
        print("ERROR:", str(e))

        return response(500, {
            "error": "Internal server error.",
            "details": str(e)
        })
