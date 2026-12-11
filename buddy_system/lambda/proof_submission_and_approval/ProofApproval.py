import json
import time
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

import boto3
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError

TASKS_TABLE_NAME = "BuddySystem_Tasks"
FRIENDS_TABLE_NAME = "buddy_system_friends"
APPROVALS_TABLE_NAME = "BuddySystem_StreakTaskApprovals"
STREAKS_TABLE_NAME = "BuddySystem_Streaks"
MANILA_TZ = ZoneInfo("Asia/Manila")

dynamodb = boto3.resource("dynamodb")
client = boto3.client("dynamodb")

tasks_table = dynamodb.Table(TASKS_TABLE_NAME)
friends_table = dynamodb.Table(FRIENDS_TABLE_NAME)
streaks_table = dynamodb.Table(STREAKS_TABLE_NAME)


def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Headers": "Content-Type",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Methods": "OPTIONS,POST",
        },
        "body": json.dumps(body, default=str),
    }


def build_pair_chat_id(user_a, user_b):
    ordered = sorted([user_a, user_b])
    return f"{ordered[0]}_{ordered[1]}"


def get_friend_ids(user_id):
    friend_ids = set()
    query_args = {"KeyConditionExpression": Key("userUuid").eq(user_id)}
    while True:
        result = friends_table.query(**query_args)
        for row in result["Items"]:
            friend_ids.add(row["friendUuid"])
        if "LastEvaluatedKey" not in result:
            break
        query_args["ExclusiveStartKey"] = result["LastEvaluatedKey"]
    return friend_ids


def advance_pair_streak(owner_uuid, buddy_uuid, completed_date_str):
    key = f"{owner_uuid}#{buddy_uuid}"
    item = streaks_table.get_item(Key={"uuid": key}).get("Item") or {
        "uuid": key,
        "ownerUuid": owner_uuid,
        "friendUuid": buddy_uuid,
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

    last_completed = item.get("lastCompletedDate")
    if last_completed == completed_date_str:
        return int(item.get("currentStreak", 0))

    today = date.fromisoformat(completed_date_str)
    current_streak = int(item.get("currentStreak", 0))
    longest_streak = int(item.get("longestStreak", 0))
    qualification_streak = int(item.get("qualificationStreak", 0))

    if last_completed:
        prev_date = date.fromisoformat(last_completed)
        if today < prev_date:
            return current_streak

        if today == prev_date + timedelta(days=1):
            if current_streak > 0:
                current_streak += 1
                longest_streak = max(longest_streak, current_streak)
                item["streakStatus"] = "active"
            else:
                qualification_streak += 1
                if qualification_streak >= 3:
                    current_streak = 1
                    longest_streak = max(longest_streak, 1)
                    qualification_streak = 3
                    item["streakStatus"] = "active"
                else:
                    current_streak = 0
                    item["streakStatus"] = "inactive"
        else:
            if current_streak > 0:
                item["brokenStreak"] = current_streak
                item["brokenLastCompletedDate"] = last_completed
                item["brokenDate"] = (prev_date + timedelta(days=1)).isoformat()
            current_streak = 0
            qualification_streak = 1
            item["streakStatus"] = "inactive"
    else:
        current_streak = 0
        qualification_streak = 1
        item["streakStatus"] = "inactive"

    history = list(item.get("completionHistory", []))
    if completed_date_str not in history:
        history.append(completed_date_str)

    item["uuid"] = key
    item["ownerUuid"] = owner_uuid
    item["friendUuid"] = buddy_uuid
    item["currentStreak"] = current_streak
    item["longestStreak"] = longest_streak
    item["qualificationStreak"] = qualification_streak
    item["lastCompletedDate"] = completed_date_str
    item["completionHistory"] = history
    item["updatedAt"] = datetime.now(MANILA_TZ).isoformat()

    streaks_table.put_item(Item=item)
    return current_streak


def lambda_handler(event, context):
    try:
        method = (
            event.get("httpMethod")
            or event.get("requestContext", {})
            .get("http", {})
            .get("method", "")
        )

        if method == "OPTIONS":
            return response(200, {"message": "CORS preflight successful."})

        if method != "POST":
            return response(405, {"message": "Use POST."})

        body = event.get("body") or {}
        if isinstance(body, str):
            body = json.loads(body) if body else {}

        if not isinstance(body, dict):
            return response(400, {"message": "Invalid request body."})

        user_id = body.get("uuid")
        task_id = body.get("taskid")
        friend_id = body.get("friendid")

        if not all(
            isinstance(value, str) and value.strip()
            for value in (user_id, task_id, friend_id)
        ):
            return response(400, {
                "message": "uuid, taskid, and friendid are required."
            })

        user_id = user_id.strip()
        task_id = task_id.strip()
        friend_id = friend_id.strip()

        raw_chat_id = body.get("chatId")
        chat_id = (
            raw_chat_id.strip()
            if isinstance(raw_chat_id, str) and raw_chat_id.strip()
            else build_pair_chat_id(user_id, friend_id)
        )

        if user_id == friend_id:
            return response(400, {
                "message": "A user cannot approve their own task."
            })

        friend_ids = get_friend_ids(user_id)

        if friend_id not in friend_ids:
            return response(403, {
                "message": "The approving user is not a friend of the task owner."
            })

        task_item_key = {"uuid": user_id, "taskid": task_id}
        task = tasks_table.get_item(Key=task_item_key, ConsistentRead=True).get("Item")
        proof_key = task.get("proofImageKey") if task else None

        if not proof_key:
            return response(409, {
                "message": (
                    "Approval could not be completed. The task may have "
                    "expired, lack proof, or already be approved in this chat."
                ),
            })

        now = int(time.time())
        approved_at = datetime.now(timezone.utc).isoformat()
        task_key = f"{user_id}#{task_id}"

        client.transact_write_items(
            TransactItems=[
                {
                    "Update": {
                        "TableName": TASKS_TABLE_NAME,
                        "Key": {
                            "uuid": {"S": user_id},
                            "taskid": {"S": task_id},
                        },
                        "UpdateExpression": (
                            "ADD approvedBy :approver "
                            "SET updatedAt = :now"
                        ),
                        "ConditionExpression": (
                            "attribute_exists(taskid) "
                            "AND proofImageKey = :proofKey"
                        ),
                        "ExpressionAttributeValues": {
                            ":approver": {"SS": [friend_id]},
                            ":proofKey": {"S": proof_key},
                            ":now": {"N": str(now)},
                        },
                    }
                },
                {
                    "Put": {
                        "TableName": APPROVALS_TABLE_NAME,
                        "Item": {
                            "chatId": {"S": chat_id},
                            "taskKey": {"S": task_key},
                            "uuid": {"S": user_id},
                            "taskid": {"S": task_id},
                            "approverUuid": {"S": friend_id},
                            "approvalStatus": {"S": "approved"},
                            "approvedAt": {"S": approved_at},
                            "proofImageKey": {"S": proof_key},
                        },
                        "ConditionExpression": (
                            "attribute_not_exists(chatId) "
                            "OR attribute_not_exists(proofImageKey) "
                            "OR proofImageKey <> :proofKey"
                        ),
                        "ExpressionAttributeValues": {
                            ":proofKey": {"S": proof_key},
                        },
                    }
                },
            ]
        )

        # Advance the buddy pair streak for both sides immediately upon approval
        today_manila = datetime.now(MANILA_TZ).date().isoformat()
        owner_streak = advance_pair_streak(user_id, friend_id, today_manila)
        advance_pair_streak(friend_id, user_id, today_manila)

        task = tasks_table.get_item(Key=task_item_key, ConsistentRead=True).get("Item", {})
        approved_by = task.get("approvedBy", set())
        approved_count = len(friend_ids & approved_by)
        needed_approvals = len(friend_ids)
        task_completed = approved_count >= needed_approvals

        if task_completed:
            tasks_table.update_item(
                Key=task_item_key,
                UpdateExpression=(
                    "SET #approval = :approved, "
                    "#st = :completed, "
                    "updatedAt = :now"
                ),
                ConditionExpression="attribute_exists(taskid)",
                ExpressionAttributeNames={
                    "#approval": "approvalStatus",
                    "#st": "status",
                },
                ExpressionAttributeValues={
                    ":approved": "approved",
                    ":completed": "completed",
                    ":now": now,
                },
            )

        return response(200, {
            "message": (
                "Task approved by all friends and marked completed."
                if task_completed
                else "Approval recorded for this Streakmate chat."
            ),
            "chatId": chat_id,
            "taskKey": task_key,
            "approvalStatus": "approved",
            "approvedCount": approved_count,
            "totalFriends": needed_approvals,
            "taskCompleted": task_completed,
            "currentStreak": owner_streak,
        })

    except ClientError as error:
        error_code = error.response["Error"]["Code"]

        if error_code == "TransactionCanceledException":
            reasons = error.response.get("CancellationReasons", [])
            print("TransactionCanceledException reasons:", json.dumps(reasons, default=str))
            return response(409, {
                "message": (
                    "Approval could not be completed. The task may "
                    "lack proof or already be approved in this chat."
                ),
                "reasons": reasons,
            })

        print("DynamoDB ERROR:", error.response["Error"])
        return response(500, {
            "message": "Database operation failed."
        })

    except (ValueError, json.JSONDecodeError):
        return response(400, {"message": "Invalid JSON body."})

    except Exception as error:
        print("ERROR:", str(error))
        return response(500, {"message": "Internal server error."})