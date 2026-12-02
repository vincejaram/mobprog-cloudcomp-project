import json
import os
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import boto3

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

def apply_restore(uuid):

    today = datetime.now(TIMEZONE).date()
    missed_date = today - timedelta(days=1)
    expected_last_completed_date = today - timedelta(days=2)

    result = table.get_item(
        Key={"uuid": uuid}
    )

    item = result.get("Item")

    if not item:
        return response(404, {
            "message": "No streak record found."
        })

    current_streak = int(item.get("currentStreak", 0))
    restore_balance = int(item.get("restoreBalance", 0))
    last_completed = item.get("lastCompletedDate")

    if current_streak <= 0 or not last_completed:
        return response(400, {
            "message": "There is no streak available to restore."
        })

    if restore_balance <= 0:
        return response(400, {
            "message": "No streak restores available."
        })

    last_completed_date = date.fromisoformat(last_completed)

    if last_completed_date != expected_last_completed_date:
        return response(400, {
            "message": "Restore is not applicable to the missed date."
        })

    restore_history = item.get("restoreHistory", [])
    freeze_history = item.get("freezeHistory", [])

    missed_date_str = missed_date.isoformat()

    if missed_date_str in restore_history:
        return response(400, {
            "message": "This missed date has already been restored."
        })

    if missed_date_str in freeze_history:
        return response(400, {
            "message": "This missed date was already protected by a freeze."
        })

    restore_history.append(missed_date_str)

    updated_item = {
        **item,
        "uuid": uuid,
        "currentStreak": current_streak,
        "restoreBalance": restore_balance - 1,
        "lastCompletedDate": today.isoformat(),
        "restoreHistory": restore_history,
        "streakStatus": "active",
        "lastRestoreDate": missed_date_str,
        "updatedAt": datetime.now(TIMEZONE).isoformat()
    }

    table.put_item(
        Item=updated_item
    )

    return response(200, {
        "message": "Streak restore successfully applied.",
        "restoredDate": missed_date_str,
        "streak": updated_item
    })

def lambda_handler(event, context):

    try:

        body = event.get("body", {})

        if isinstance(body, str):
            body = json.loads(body) if body else {}

        uuid = body.get("uuid")

        if not uuid:
            return response(400, {
                "error": "Missing uuid in request body."
            })

        return apply_restore(uuid)

    except Exception as e:

        print("ERROR:", str(e))

        return response(500, {
            "error": "Internal server error.",
            "details": str(e)
        })