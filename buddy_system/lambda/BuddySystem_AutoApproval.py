import json
import time
import boto3
from botocore.exceptions import ClientError

# This function is for the steps and timer functions
# The only thing that this function needs is the uuid and the taskid
# This function automatically approves the given task when called unless something went wrong with the json sent or the task was already approved

def lambda_handler(event, context):
    dynamodb = boto3.resource("dynamodb")
    table = dynamodb.Table("BuddySystem_Tasks")

    # CORS headers
    headers = {
        "Access-Control-Allow-Headers": "Content-Type",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "OPTIONS,POST",
    }

    # Parse JSON body
    try:
        body = json.loads(event.get("body") or "{}")
    except Exception:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "Invalid JSON body"}),
        }

    # Extract fields
    user_id = body.get("uuid")
    task_id = body.get("taskid")

    # Validation
    if not user_id or not task_id:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "uuid and taskid are required"}),
        }

    # Auto approve task in DynamoDB
    # no goal check here, the frontend only calls this once the goal is reached
    try:
        table.update_item(
            Key={"uuid": user_id, "taskid": task_id},
            UpdateExpression="SET approvalStatus = :approved",
            ConditionExpression=(
                "attribute_exists(taskid) AND expiresat > :now AND "
                "(attribute_not_exists(approvalStatus) OR approvalStatus <> :approved)"
            ),
            ExpressionAttributeValues={
                ":approved": "approved",
                ":now": int(time.time()),
            },
        )

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({"message": "Task approved automatically"}),
        }

    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return {
                "statusCode": 409,
                "headers": headers,
                "body": json.dumps(
                    {"message": "Task not found, expired, or already approved"}
                ),
            }
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }