import json
import time
from datetime import datetime, timezone

import boto3
from botocore.exceptions import ClientError

TASKS_TABLE_NAME = "BuddySystem_Tasks"
FRIENDS_TABLE_NAME = "buddy_system_friends"
APPROVALS_TABLE_NAME = "BuddySystem_StreakTaskApprovals"

dynamodb = boto3.resource("dynamodb")
client = boto3.client("dynamodb")

friends_table = dynamodb.Table(FRIENDS_TABLE_NAME)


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

        friend = friends_table.get_item(
            Key={
                "userUuid": user_id,
                "friendUuid": friend_id,
            }
        )

        if "Item" not in friend:
            return response(403, {
                "message": "The approving user is not a friend of the task owner."
            })

        now = int(time.time())
        grace_cutoff = now - 86400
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
                            "SET #approval = :approved, "
                            "#st = :completed, "
                            "updatedAt = :now"
                        ),
                        "ConditionExpression": (
                            "attribute_exists(taskid) "
                            "AND (attribute_not_exists(dueAt) OR dueAt > :cutoff)"
                        ),
                        "ExpressionAttributeNames": {
                            "#approval": "approvalStatus",
                            "#st": "status",
                        },
                        "ExpressionAttributeValues": {
                            ":approved": {"S": "approved"},
                            ":completed": {"S": "completed"},
                            ":cutoff": {"N": str(grace_cutoff)},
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
                        },
                        "ConditionExpression": (
                            "attribute_not_exists(chatId) "
                            "AND attribute_not_exists(taskKey)"
                        ),
                    }
                },
            ]
        )

        return response(200, {
            "message": "Task approved successfully for this Streakmate chat.",
            "chatId": chat_id,
            "taskKey": task_key,
            "approvalStatus": "approved",
        })

    except ClientError as error:
        error_code = error.response["Error"]["Code"]

        if error_code == "TransactionCanceledException":
            reasons = error.response.get("CancellationReasons", [])
            print("TransactionCanceledException reasons:", json.dumps(reasons, default=str))
            return response(409, {
                "message": (
                    "Approval could not be completed. The task may have "
                    "expired, lack proof, or already be approved in this chat."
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