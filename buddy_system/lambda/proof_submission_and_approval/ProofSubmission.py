import json
import time
import base64
import boto3
from botocore.exceptions import ClientError

#update the name of tables, buckets, and attributes if needed/changed

# This whole function receives an input from the frontend which should send the uuid, taskid, and a picture
# The picture must first be converted to base64 text with the first part (something like this: data:image/jpeg;base64,) removed, the part after the comma is what this function wants
# The picture is then stored in a S3 bucket and kept there, a link to the image is then put into the tasks table
# The picture in the s3 bucket stays there indefinitely unless deleted by some other function, and storage is essentially infinite as AWS only charges once 1 gb of storage is used
# The picture should also be downsized as there is a limit on the mb that can be sent through API Gateway
# The limit is 4.5 mb, so make sure the image is less than this
# API Gateway is under the BuddySystemAPI /proof_submission route

def lambda_handler(event, context):
    dynamodb = boto3.resource("dynamodb")
    s3 = boto3.client("s3")
    table = dynamodb.Table("BuddySystem_Tasks")
    bucket_name = "buddysystem-proofs"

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
    image_b64 = body.get("image")

    # Validation
    if not user_id or not task_id or not image_b64:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "userId, taskId and image are required"}),
        }

    # Decode image (must first be in base64 to properly decode)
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

    # Update task in DynamoDB with the new proof, set the status to pending and clear earlier approvals
    # allowed even if the task was already approved, but not if the task is missing
    # if the attribute names change just update them here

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

        # Delete the previous proof image now that the new one is attached
        # a failure here is ignored so it can't fail a submission that already worked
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