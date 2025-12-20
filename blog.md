# TerraformとGitHub ActionsでAWS Lambda関数を自動デプロイする方法

## 1. はじめに

AWS Lambdaは、サーバーレスアーキテクチャを実現するための強力なサービスですが、Lambda関数のデプロイやインフラ管理を手動で行うと、時間がかかり、ミスも発生しやすくなります。

本記事では、**Terraform**でインフラをコード化し、**GitHub Actions**でCI/CDパイプラインを構築することで、コードの変更をリポジトリにプッシュするだけで、自動的にLambda関数がデプロイされる仕組みを実現します。

### この記事で実現すること

- Terraformを使ったLambdaインフラのコード化（IaC）
- GitHub Actionsによる自動デプロイパイプライン
- mainブランチへのプッシュで自動デプロイ
- デプロイ後の自動動作確認

## 2. 必要な準備

### 2.1 AWS IAMユーザーとアクセスキーの作成

GitHub ActionsからAWSにアクセスするためのIAMユーザーを作成します。

#### IAMユーザーに必要な権限

以下のポリシーをアタッチします：

- `AWSLambdaFullAccess` - Lambda関数の作成・更新・削除
- `IAMFullAccess` - Lambda実行ロールの作成・管理
- `CloudWatchLogsFullAccess` - ログの作成・管理

または、最小権限の原則に従って、以下のカスタムポリシーを作成することをお勧めします：

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "lambda:CreateFunction",
        "lambda:UpdateFunctionCode",
        "lambda:UpdateFunctionConfiguration",
        "lambda:GetFunction",
        "lambda:DeleteFunction",
        "lambda:InvokeFunction",
        "iam:CreateRole",
        "iam:DeleteRole",
        "iam:GetRole",
        "iam:PassRole",
        "iam:AttachRolePolicy",
        "iam:DetachRolePolicy",
        "logs:CreateLogGroup",
        "logs:DeleteLogGroup",
        "logs:PutRetentionPolicy"
      ],
      "Resource": "*"
    }
  ]
}
```

#### アクセスキーの取得

IAMユーザーを作成後、セキュリティ認証情報タブから「アクセスキーを作成」を選択し、以下を取得します：

- アクセスキーID
- シークレットアクセスキー

⚠️ **重要**: シークレットアクセスキーは一度しか表示されないので、必ず安全な場所に保存してください。

### 2.2 GitHubリポジトリとSecretsの設定

#### リポジトリ構成

GitHubリポジトリに、以下のディレクトリとファイルを作成します：

```
github-actions-lambda/
├── .github/
│   └── workflows/
│       └── deploy.yml          # GitHub Actionsワークフロー
├── lambda/
│   ├── index.js                # Lambdaハンドラー
│   └── package.json
├── terraform/
│   ├── main.tf                 # Terraformメイン設定
│   ├── lambda.tf               # Lambda関連リソース
│   ├── iam.tf                  # IAMロール
│   ├── variables.tf            # 変数定義
│   └── outputs.tf              # 出力値
└── .gitignore
```

#### GitHub Secretsの設定

リポジトリの **Settings** → **Secrets and variables** → **Actions** → **New repository secret** から以下を追加：

| Name | Value |
|------|-------|
| `AWS_ACCESS_KEY_ID` | 取得したアクセスキーID |
| `AWS_SECRET_ACCESS_KEY` | 取得したシークレットアクセスキー |

## 3. Lambda関数の作成

### 3.1 Lambda関数コード（`lambda/index.js`）

シンプルなLambda関数を作成します。このサンプルでは、イベントをログに出力し、JSONレスポンスを返します。

```javascript
exports.handler = async (event) => {
    console.log('Event:', JSON.stringify(event));
    
    const response = {
        statusCode: 200,
        body: JSON.stringify({
            message: 'Hello from Lambda!',
            timestamp: new Date().toISOString(),
            version: '1.0.0'
        })
    };
    
    return response;
};
```

### 3.2 package.json（`lambda/package.json`）

Lambda関数のメタデータを定義します。

```json
{
  "name": "lambda-function",
  "version": "1.0.0",
  "description": "Simple Lambda function with GitHub Actions deployment",
  "main": "index.js"
}
```

## 4. Terraformでインフラをコード化

Terraformを使用することで、Lambdaインフラを再現可能な形で管理できます。

### 4.1 プロバイダー設定（`terraform/main.tf`）

```hcl
terraform {
  required_version = ">= 1.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}
```

### 4.2 Lambda関数定義（`terraform/lambda.tf`）

```hcl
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
```

### 4.3 IAMロール定義（`terraform/iam.tf`）

Lambda関数が実行されるために必要なIAMロールを定義します。

```hcl
# Lambda実行ロール
resource "aws_iam_role" "lambda_exec" {
  name = "${var.function_name}-exec-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
  
  tags = {
    Name        = "${var.function_name}-exec-role"
    Environment = var.environment
  }
}

# CloudWatch Logsへの書き込み権限をアタッチ
resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}
```

### 4.4 変数定義（`terraform/variables.tf`）

カスタマイズ可能な変数を定義します。

```hcl
variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "ap-northeast-1"
}

variable "function_name" {
  description = "Lambda function name"
  type        = string
  default     = "my-lambda-function"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "dev"
}

variable "runtime" {
  description = "Lambda runtime"
  type        = string
  default     = "nodejs20.x"
}

variable "timeout" {
  description = "Lambda timeout in seconds"
  type        = number
  default     = 30
}

variable "memory_size" {
  description = "Lambda memory size in MB"
  type        = number
  default     = 128
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention in days"
  type        = number
  default     = 7
}
```

### 4.5 出力値定義（`terraform/outputs.tf`）

デプロイ後に必要な情報を出力します。

```hcl
output "lambda_function_name" {
  description = "Name of the Lambda function"
  value       = aws_lambda_function.main.function_name
}

output "lambda_function_arn" {
  description = "ARN of the Lambda function"
  value       = aws_lambda_function.main.arn
}

output "lambda_function_invoke_arn" {
  description = "Invoke ARN of the Lambda function"
  value       = aws_lambda_function.main.invoke_arn
}

output "lambda_role_arn" {
  description = "ARN of the Lambda execution role"
  value       = aws_iam_role.lambda_exec.arn
}

output "cloudwatch_log_group_name" {
  description = "Name of the CloudWatch Log Group"
  value       = aws_cloudwatch_log_group.lambda_logs.name
}
```

## 5. GitHub Actionsワークフローの設定

### 5.1 デプロイワークフロー（`.github/workflows/deploy.yml`）

```yaml
name: Deploy Lambda to AWS

on:
  push:
    branches:
      - main
  workflow_dispatch:  # 手動実行も可能

jobs:
  deploy:
    name: Deploy to AWS Lambda
    runs-on: ubuntu-latest
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Configure AWS credentials
        uses: aws-actions/configure-aws-credentials@v2
        with:
          aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region: ap-northeast-1
      
      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v2
        with:
          terraform_version: 1.6.0
      
      - name: Terraform Init
        working-directory: ./terraform
        run: terraform init
      
      - name: Terraform Format Check
        working-directory: ./terraform
        run: terraform fmt -check
        continue-on-error: true
      
      - name: Terraform Validate
        working-directory: ./terraform
        run: terraform validate
      
      - name: Terraform Plan
        working-directory: ./terraform
        run: terraform plan -out=tfplan
      
      - name: Terraform Apply
        working-directory: ./terraform
        run: terraform apply -auto-approve tfplan
      
      - name: Get Lambda function info
        id: lambda
        working-directory: ./terraform
        run: |
          FUNCTION_NAME=$(terraform output -raw lambda_function_name)
          FUNCTION_ARN=$(terraform output -raw lambda_function_arn)
          echo "function_name=$FUNCTION_NAME" >> $GITHUB_OUTPUT
          echo "function_arn=$FUNCTION_ARN" >> $GITHUB_OUTPUT
      
      - name: Test Lambda function
        run: |
          echo "Testing Lambda function: ${{ steps.lambda.outputs.function_name }}"
          aws lambda invoke \
            --function-name ${{ steps.lambda.outputs.function_name }} \
            --payload '{"test": "data"}' \
            --cli-binary-format raw-in-base64-out \
            response.json
          echo "Lambda response:"
          cat response.json
      
      - name: Deployment Summary
        run: |
          echo "## Deployment Successful! 🚀" >> $GITHUB_STEP_SUMMARY
          echo "" >> $GITHUB_STEP_SUMMARY
          echo "### Lambda Function Details" >> $GITHUB_STEP_SUMMARY
          echo "- **Function Name**: ${{ steps.lambda.outputs.function_name }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Function ARN**: ${{ steps.lambda.outputs.function_arn }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Region**: ap-northeast-1" >> $GITHUB_STEP_SUMMARY
          echo "" >> $GITHUB_STEP_SUMMARY
          echo "### Test Result" >> $GITHUB_STEP_SUMMARY
          echo '```json' >> $GITHUB_STEP_SUMMARY
          cat response.json >> $GITHUB_STEP_SUMMARY
          echo '```' >> $GITHUB_STEP_SUMMARY
```

### 5.2 ワークフローの説明

このワークフローは、`main`ブランチにプッシュされた際に以下の処理を自動実行します：

1. **Checkout code**: リポジトリのコードをチェックアウト
2. **Configure AWS credentials**: GitHub Secretsから認証情報を取得してAWSに接続
3. **Setup Terraform**: Terraform 1.6.0をセットアップ
4. **Terraform Init**: Terraformを初期化し、プロバイダーをダウンロード
5. **Terraform Format Check**: コードフォーマットをチェック（失敗しても続行）
6. **Terraform Validate**: 設定の構文をチェック
7. **Terraform Plan**: 実行計画を作成し、何が変更されるかを確認
8. **Terraform Apply**: インフラの変更を適用（自動承認）
9. **Get Lambda function info**: デプロイされたLambda関数の情報を取得
10. **Test Lambda function**: Lambda関数を実行して動作確認
11. **Deployment Summary**: デプロイ結果をGitHub Actionsのサマリーに表示

## 6. 実際にデプロイしてみる

### 6.1 初回デプロイ

リポジトリを作成し、コードをプッシュします。

```bash
# Gitリポジトリの初期化
git init
git add .
git commit -m "Initial commit: Lambda with Terraform and GitHub Actions"

# GitHubリポジトリと連携
git branch -M main
git remote add origin https://github.com/your-username/github-actions-lambda.git
git push -u origin main
```

プッシュすると、GitHub Actionsが自動的に起動し、Lambdaがデプロイされます。

### 6.2 デプロイ状況の確認

1. GitHubリポジトリの **Actions** タブを開く
2. 最新のワークフロー実行を選択
3. 各ステップの実行状況とログを確認
4. デプロイが成功すると、サマリーにLambda関数の情報が表示される

### 6.3 Lambda関数の動作確認

#### AWSコンソールでの確認

1. [AWS Lambda Console](https://console.aws.amazon.com/lambda) を開く
2. `my-lambda-function` を選択
3. **Test** タブでテストイベントを作成・実行
4. 実行結果とログを確認

#### AWS CLIでの確認

```bash
# Lambda関数を実行
aws lambda invoke \
  --function-name my-lambda-function \
  --payload '{"test": "data"}' \
  --cli-binary-format raw-in-base64-out \
  response.json

# 実行結果を表示
cat response.json
```

出力例：

```json
{
  "statusCode": 200,
  "body": "{\"message\":\"Hello from Lambda!\",\"timestamp\":\"2025-12-20T10:30:00.123Z\",\"version\":\"1.0.0\"}"
}
```

### 6.4 Lambda関数の更新

Lambda関数を変更する場合は、`lambda/index.js` を編集してプッシュするだけです。

```javascript
exports.handler = async (event) => {
    console.log('Event:', JSON.stringify(event));
    
    const response = {
        statusCode: 200,
        body: JSON.stringify({
            message: 'Hello from Updated Lambda!',  // メッセージを変更
            timestamp: new Date().toISOString(),
            version: '2.0.0'  // バージョンを更新
        })
    };
    
    return response;
};
```

```bash
git add lambda/index.js
git commit -m "Update Lambda function message"
git push origin main
```

GitHub Actionsが自動的に起動し、更新がデプロイされます。

## 7. Terraformを使うメリット

### 7.1 インフラのコード化（IaC）

- インフラ構成がコードとして管理される
- Git履歴でインフラの変更を追跡できる
- コードレビューでインフラ変更を確認できる

### 7.2 再現性と一貫性

- 同じコードで同じインフラを何度でも構築可能
- 開発・ステージング・本番環境を同じコードで管理
- 環境間の差異を最小化できる

### 7.3 変更の可視化

- `terraform plan` で変更内容を事前確認
- 意図しない変更を防止できる
- チームメンバーと変更内容を共有しやすい

### 7.4 複数リソースの一括管理

- Lambda、IAM、CloudWatch Logsを一括管理
- リソース間の依存関係を自動解決
- 将来的にAPI Gateway、DynamoDBなども追加しやすい

## 8. トラブルシューティング

### 8.1 エラー: `Error: creating CloudWatch Logs Log Group`

**原因**: ログループが既に存在している

**解決方法**: 既存のログループを削除するか、Terraformでインポート

```bash
terraform import aws_cloudwatch_log_group.lambda_logs /aws/lambda/my-lambda-function
```

### 8.2 エラー: `AccessDenied`

**原因**: IAMユーザーの権限不足、またはGitHub Secretsの設定ミス

**解決方法**:
1. IAMユーザーに適切な権限が付与されているか確認
2. GitHub Secretsの値が正しいか確認
3. アクセスキーIDとシークレットアクセスキーに余分なスペースがないか確認

### 8.3 エラー: `terraform: command not found`

**原因**: GitHub ActionsでTerraformのセットアップに失敗

**解決方法**: `hashicorp/setup-terraform@v2` のバージョンを確認し、最新版を使用

### 8.4 Lambda関数が更新されない

**原因**: `source_code_hash` が正しく計算されていない

**解決方法**: `lambda/` ディレクトリ内のファイルを変更し、コミット・プッシュして再度デプロイ

## 9. 今後の拡張アイデア

### 9.1 複数環境への対応

開発環境と本番環境を分離：

```hcl
# terraform/terraform.tfvars (開発環境)
function_name = "my-lambda-function-dev"
environment   = "dev"

# terraform/terraform.prod.tfvars (本番環境)
function_name = "my-lambda-function-prod"
environment   = "prod"
```

### 9.2 API Gatewayの追加

Lambda関数をHTTPエンドポイントとして公開：

```hcl
# terraform/api_gateway.tf
resource "aws_apigatewayv2_api" "lambda" {
  name          = "lambda-api"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id             = aws_apigatewayv2_api.lambda.id
  integration_type   = "AWS_PROXY"
  integration_uri    = aws_lambda_function.main.invoke_arn
}
```

### 9.3 CloudWatch Alarmの設定

エラー発生時にアラート：

```hcl
resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name          = "${var.function_name}-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = "300"
  statistic           = "Sum"
  threshold           = "5"
  alarm_description   = "Lambda function error count exceeded"
  
  dimensions = {
    FunctionName = aws_lambda_function.main.function_name
  }
}
```

### 9.4 Slack通知の追加

デプロイ結果をSlackに通知：

```yaml
- name: Notify Slack
  if: always()
  uses: 8398a7/action-slack@v3
  with:
    status: ${{ job.status }}
    text: 'Lambda deployment completed'
    webhook_url: ${{ secrets.SLACK_WEBHOOK }}
```

## 10. まとめ

本記事では、TerraformとGitHub Actionsを使用して、AWS Lambda関数の自動デプロイパイプラインを構築する方法を解説しました。

### 実現したこと

✅ **インフラのコード化**: Terraformでインフラを再現可能な形で管理  
✅ **自動デプロイ**: mainブランチへのプッシュで自動デプロイ  
✅ **動作確認**: デプロイ後に自動的にLambda関数をテスト  
✅ **可視化**: GitHub Actionsのサマリーでデプロイ結果を確認  

### この仕組みの利点

- 手動デプロイが不要になり、作業時間を削減
- インフラの変更履歴をGitで管理
- チーム全体で一貫したデプロイプロセスを実現
- 人的ミスを削減し、デプロイの安全性を向上

TerraformとGitHub Actionsを組み合わせることで、効率的で安全なサーバーレス開発環境を構築できます。ぜひ、この仕組みをベースに、API GatewayやDynamoDBなどを追加して、より本格的なサーバーレスアプリケーションを構築してみてください。

---

### 参考資料

- [AWS Lambda Documentation](https://docs.aws.amazon.com/lambda/)
- [Terraform AWS Provider Documentation](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [GitHub Actions Documentation](https://docs.github.com/en/actions)
- [Terraform Best Practices](https://www.terraform-best-practices.com/)

