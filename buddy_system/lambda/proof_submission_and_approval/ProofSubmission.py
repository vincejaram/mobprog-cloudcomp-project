import json
import time
import base64
import boto3
from botocore.exceptions import ClientError

def lambda_handler(event, context):
    dynamodb = boto3.resource("dynamodb")
    s3 = boto3.client("s3")
    table = dynamodb.Table("BuddySystem_Tasks")
    bucket_name = "buddysystem-proofs"

    headers = {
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
    image_b64 = body.get("image")

    if not user_id or not task_id or not image_b64:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "userId, taskId and image are required"}),
        }

    try:
        image_bytes = base64.b64decode(image_b64)
    except Exception:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "image must be valid base64"}),
        }
    
    now = int(time.time())
    key = f"proofs/{user_id}/{task_id}-{now}.jpg"

    try:
        s3.put_object(
            Bucket=bucket_name,
            Key=key,
            Body=image_bytes,
            ContentType="image/jpeg",
        )
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }

    try:
        response = table.update_item(
            Key={"uuid": user_id, "taskid": task_id},
            UpdateExpression=(
                "SET proofImageKey = :k, approvalStatus = :pending, updatedAt = :now "
                "REMOVE approvedBy"
            ),
            ConditionExpression=(
                "attribute_exists(taskid)"
            ),
            ExpressionAttributeValues={
                ":k": key,
                ":pending": "pending",
                ":now": int(time.time()),
            },
            ReturnValues="UPDATED_OLD",
        )

        old_key = response.get("Attributes", {}).get("proofImageKey")
        if old_key and old_key != key:
            try:
                s3.delete_object(Bucket=bucket_name, Key=old_key)
            except Exception:
                pass

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps(
                {"message": "Proof submitted successfully",
                "data": {"proofImageKey": key}}
            ),
        }

    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return {
                "statusCode": 409,
                "headers": headers,
                "body": json.dumps(
                    {"message": "Task not found"}
                ),
            }
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }