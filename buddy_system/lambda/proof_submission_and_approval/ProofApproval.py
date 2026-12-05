import json
import time
import boto3
from botocore.exceptions import ClientError

#things to be updated are the table names and attributes if changed/needed

# This whole function receives an input from the frontend which should be uuid, taskid, and friendid
# The function will only work when the frontend runs this and will always approve given that the variables given match
# This function also requires that the tasks is listed as pending for approval and has an image proof
# Will not work otherwise
# API Gateway is under the BuddySystemAPI /proof_approval route

def lambda_handler(event, context):
    dynamodb = boto3.resource("dynamodb")
    table = dynamodb.Table("BuddySystem_Tasks")
    friends_table = dynamodb.Table("buddy_system_friends")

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
    friend_id = body.get("friendid")

    # Validation
    if not user_id or not task_id or not friend_id:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "userId, taskId and friendId are required"}),
        }

    # Checks if the approver is a friend of the task owner
    # Assuming that approval is only available to friends anyway this is essentially redundant
    # But this will just act as a backup to confirm in case there is some error somewhere
    try:
        friend = friends_table.get_item(
            Key={"userUuid": user_id, "friendUuid": friend_id}
        )
    except ClientError as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }

    if "Item" not in friend:
        return {
            "statusCode": 403,
            "headers": headers,
            "body": json.dumps({"message": "You are not a friend of this user"}),
        }

    # Approves task in DynamoDB
    # if ever a task is approved and an image is no longer needed just remove this part:
    # attribute_exists(proofImageKey) AND
    
    now = int(time.time())

    try:
        table.update_item(
            Key={"uuid": user_id, "taskid": task_id},
            UpdateExpression="SET approvalStatus = :approved",
            ConditionExpression=(
                "attribute_exists(taskid) AND approvalStatus = :pending AND "
                "attribute_exists(proofImageKey) AND expiresat > :now"
            ),
            ExpressionAttributeValues={
                ":approved": "approved",
                ":pending": "pending",
                ":now": now,
            },
        )

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({"message": "Task approved successfully"}),
        }

    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return {
                "statusCode": 409,
                "headers": headers,
                "body": json.dumps(
                    {"message": "Task is not awaiting approval, or has expired"}
                ),
            }
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }