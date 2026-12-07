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

    # Save image to S3 under the format s3_bucket/proofs/uuid/taskid-imagename.jpg
    key = "proofs/" + user_id + "/" + task_id + "-" + str(int(time.time())) + ".jpg"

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

    # Update task in DynamoDB with approvalStatus and proofImageKey
    # will only update if every input is confirmed and if the task has not expired
    # expiry confirmation uses the expiresat attribute in the tasks table
    # if this name changes just update the name here
    
    try:
        table.update_item(
            Key={"uuid": user_id, "taskid": task_id},
            UpdateExpression="SET proofImageKey = :k, approvalStatus = :pending",
            ConditionExpression=(
                "attribute_exists(taskid) AND expiresat > :now AND "
                "(attribute_not_exists(approvalStatus) OR approvalStatus <> :approved)"
            ),
            ExpressionAttributeValues={
                ":k": key,
                ":pending": "pending",
                ":approved": "approved",
                ":now": int(time.time()),
            },
        )

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps(
                {"message": "Proof submitted successfully", "data": {"proofImageKey": key}}
            ),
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