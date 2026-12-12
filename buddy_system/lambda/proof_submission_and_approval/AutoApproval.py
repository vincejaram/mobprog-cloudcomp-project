import json
import time
import boto3
from botocore.exceptions import ClientError

def lambda_handler(event, context):
    dynamodb = boto3.resource("dynamodb")
    table = dynamodb.Table("BuddySystem_Tasks")

    headers = {
        "Content-Type": "application/json",
        "Access-Control-Allow-Headers": "Content-Type",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "OPTIONS,POST",
    }

    try:
        body = json.loads(event.get("body") or "{}")
    except Exception:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "Invalid JSON body"}),
        }

    user_id = body.get("uuid")
    task_id = body.get("taskid")

    if not user_id or not task_id:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "uuid and taskid are required"}),
        }

    now = int(time.time())

    try:
        table.update_item(
            Key={"uuid": user_id, "taskid": task_id},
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

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({"message": "Task approved and marked completed"}),
        }

    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return {
                "statusCode": 409,
                "headers": headers,
                "body": json.dumps({"message": "Task not found"}),
            }
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }