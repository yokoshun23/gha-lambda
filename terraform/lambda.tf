# Lambda関数用のZIPファイルを作成
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_dir  = "${path.module}/../lambda"
  output_path = "${path.module}/lambda_function.zip"
  excludes    = ["node_modules"]
}

# Lambda関数
resource "aws_lambda_function" "main" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = var.function_name
  role            = aws_iam_role.lambda_exec.arn
  handler         = "index.handler"
  runtime         = var.runtime
  
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  
  timeout     = var.timeout
  memory_size = var.memory_size
  
  environment {
    variables = {
      ENVIRONMENT = var.environment
    }
  }
  
  tags = {
    Name        = var.function_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# CloudWatch Logs
resource "aws_cloudwatch_log_group" "lambda_logs" {
  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = var.log_retention_days
  
  tags = {
    Name        = "${var.function_name}-logs"
    Environment = var.environment
  }
}

