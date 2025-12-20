# AWS Secrets Managerの例（オプション）
# シークレット情報が必要な場合は、このファイルを使用してSecrets Managerを設定できます

# Secrets Managerのシークレット（データソース）
# 既存のシークレットを参照する場合
# data "aws_secretsmanager_secret" "lambda_secrets" {
#   name = "my-lambda-secrets"
# }

# data "aws_secretsmanager_secret_version" "lambda_secrets_version" {
#   secret_id = data.aws_secretsmanager_secret.lambda_secrets.id
# }

# Secrets Managerへのアクセス権限をLambda実行ロールに付与
# resource "aws_iam_role_policy" "lambda_secrets_access" {
#   name = "${var.function_name}-secrets-access"
#   role = aws_iam_role.lambda_exec.id
#
#   policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [
#       {
#         Effect = "Allow"
#         Action = [
#           "secretsmanager:GetSecretValue",
#           "secretsmanager:DescribeSecret"
#         ]
#         Resource = data.aws_secretsmanager_secret.lambda_secrets.arn
#       }
#     ]
#   })
# }

# 注意: シークレットの値は絶対にTerraformコードに直接書かないでください！
# シークレットはAWSコンソールまたはAWS CLIを使って作成してください：
#
# aws secretsmanager create-secret \
#   --name my-lambda-secrets \
#   --secret-string '{"API_KEY":"your-key","DB_PASSWORD":"your-password"}'

