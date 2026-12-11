import hashlib
import json
import boto3
from boto3.dynamodb.conditions import Attr


def hash_password(password: str) -> str:
    return hashlib.sha256(password.encode("utf-8")).hexdigest()


def lambda_handler(event, context):
    dynamodb = boto3.resource("dynamodb")
    table = dynamodb.Table("buddy_system_users")

    headers = {
        "Access-Control-Allow-Headers": "Content-Type",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "OPTIONS,POST,PUT",
    }

    if event.get("httpMethod") == "OPTIONS":
        return {"statusCode": 200, "headers": headers, "body": json.dumps({"message": "OK"})}

    try:
        body = json.loads(event.get("body", "{}"))
        user_uuid = (body.get("uuid") or "").strip()

        if not user_uuid:
            return {
                "statusCode": 400,
                "headers": headers,
                "body": json.dumps({"message": "Missing required field: uuid"}),
            }

        user_res = table.get_item(Key={"uuid": user_uuid})
        existing_user = user_res.get("Item")
        if not existing_user:
            return {
                "statusCode": 404,
                "headers": headers,
                "body": json.dumps({"message": "User not found"}),
            }

        new_password = body.get("newPassword") or ""
        current_password = body.get("currentPassword") or ""
        is_changing_password = bool(new_password.strip())

        provided_username = (body.get("username") or "").strip()
        provided_email = (body.get("email") or "").strip()

        if provided_username:
            if is_changing_password and existing_user.get("username", "").strip().lower() != provided_username.lower():
                return {
                    "statusCode": 403,
                    "headers": headers,
                    "body": json.dumps({"message": "Username does not match the specified uuid"}),
                }
            if existing_user.get("username", "").strip().lower() != provided_username.lower():
                existing_username = table.scan(
                    FilterExpression=Attr("username").eq(provided_username) & Attr("uuid").ne(user_uuid),
                    ProjectionExpression="#u",
                    ExpressionAttributeNames={"#u": "uuid"},
                )
                if existing_username.get("Count", 0) > 0:
                    return {
                        "statusCode": 400,
                        "headers": headers,
                        "body": json.dumps({"message": "Username already exists"}),
                    }

        if provided_email:
            if is_changing_password and existing_user.get("email", "").strip().lower() != provided_email.lower():
                return {
                    "statusCode": 403,
                    "headers": headers,
                    "body": json.dumps({"message": "Email does not match the specified uuid"}),
                }
            if existing_user.get("email", "").strip().lower() != provided_email.lower():
                existing_email = table.scan(
                    FilterExpression=Attr("email").eq(provided_email) & Attr("uuid").ne(user_uuid),
                    ProjectionExpression="#u",
                    ExpressionAttributeNames={"#u": "uuid"},
                )
                if existing_email.get("Count", 0) > 0:
                    return {
                        "statusCode": 400,
                        "headers": headers,
                        "body": json.dumps({"message": "Email already exists"}),
                    }

        allowed_fields = ["username", "email", "firstName", "lastName", "bio", "profilePicUrl"]
        update_expr = []
        expr_names = {}
        expr_values = {}

        for field in allowed_fields:
            if field in body and body[field] != "":
                val = body[field].strip() if isinstance(body[field], str) else body[field]
                update_expr.append(f"#{field} = :{field}")
                expr_names[f"#{field}"] = field
                expr_values[f":{field}"] = val

        if is_changing_password:
            if not current_password:
                return {
                    "statusCode": 400,
                    "headers": headers,
                    "body": json.dumps({"message": "Missing required field: currentPassword"}),
                }

            if len(new_password) < 6:
                return {
                    "statusCode": 400,
                    "headers": headers,
                    "body": json.dumps({"message": "New password must be at least 6 characters long"}),
                }

            stored_pw = existing_user.get("password", "")
            if stored_pw not in (hash_password(current_password), current_password):
                return {
                    "statusCode": 401,
                    "headers": headers,
                    "body": json.dumps({"message": "Current password is incorrect"}),
                }

            if new_password == current_password or hash_password(new_password) == stored_pw:
                return {
                    "statusCode": 400,
                    "headers": headers,
                    "body": json.dumps({"message": "New password must be different from the current password"}),
                }

            update_expr.append("#password = :password")
            expr_names["#password"] = "password"
            expr_values[":password"] = hash_password(new_password)

        if not update_expr:
            return {
                "statusCode": 400,
                "headers": headers,
                "body": json.dumps({"message": "No valid profile fields provided to update"}),
            }

        response = table.update_item(
            Key={"uuid": user_uuid},
            UpdateExpression="SET " + ", ".join(update_expr),
            ExpressionAttributeNames=expr_names,
            ExpressionAttributeValues=expr_values,
            ReturnValues="ALL_NEW",
        )

        updated_user = response.get("Attributes", {})
        updated_user.pop("password", None)

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({"message": "Profile updated successfully", "data": updated_user}),
        }

    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }
