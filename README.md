# GitHub ActionsでAWS Lambdaを自動デプロイ

GitHub ActionsとTerraformを使って、Lambdaコードの更新を自動的にAWSへデプロイする仕組みです。

## 📁 プロジェクト構成

```
github-actions-lambda/
├── .github/
│   └── workflows/
│       └── deploy.yml          # GitHub Actionsワークフロー
│
├── lambda/
│   ├── index.js                # Lambdaハンドラー
│   └── package.json
│
├── terraform/
│   ├── main.tf                 # Terraformメイン設定
│   ├── lambda.tf               # Lambda関連リソース
│   ├── iam.tf                  # IAMロール
│   ├── variables.tf            # 変数定義
│   └── outputs.tf              # 出力値
│
└── README.md
```

## 🚀 セットアップ手順

### 1. AWS認証情報の準備

#### IAMユーザーの作成

AWSマネジメントコンソールで以下の権限を持つIAMユーザーを作成します：

- `AWSLambdaFullAccess`
- `IAMFullAccess`
- `CloudWatchLogsFullAccess`

または、最小権限ポリシー：

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "lambda:*",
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

IAMユーザーのアクセスキーIDとシークレットアクセスキーを取得します。

### 2. GitHub Secretsの設定

リポジトリの **Settings** → **Secrets and variables** → **Actions** で以下を追加：

- `AWS_ACCESS_KEY_ID`: AWSアクセスキーID
- `AWS_SECRET_ACCESS_KEY`: AWSシークレットアクセスキー

### 3. ローカルで動作確認（オプション）

```bash
# AWS CLIの設定確認
aws sts get-caller-identity

# Terraformの初期化
cd terraform
terraform init

# 実行計画の確認
terraform plan

# 手動デプロイ（初回のみ）
terraform apply
```

### 4. GitHubにプッシュしてデプロイ

```bash
# 変更をコミット
git add .
git commit -m "Initial Lambda function"

# mainブランチにプッシュ
git push origin main
```

これで自動的にGitHub Actionsが起動し、Lambdaがデプロイされます！

## 🔄 ワークフローの流れ

```
コードをmainブランチにpush
    ↓
GitHub Actionsが自動起動
    ↓
1. AWS認証情報の設定
2. Terraformのセットアップ
3. terraform init
4. terraform plan
5. terraform apply（自動承認）
6. Lambda関数の動作確認
7. デプロイ結果をサマリー表示
    ↓
デプロイ完了！
```

## 📝 Lambda関数の更新方法

1. `lambda/index.js` を編集
2. 変更をコミット・プッシュ

```bash
git add lambda/index.js
git commit -m "Update Lambda function"
git push origin main
```

3. GitHub Actionsで自動的にデプロイされる
4. **Actions** タブでデプロイ状況を確認

## 🔧 カスタマイズ

### Lambda設定の変更

`terraform/variables.tf` で以下の設定を変更できます：

- `function_name`: Lambda関数名（デフォルト: `my-lambda-function`）
- `runtime`: ランタイム（デフォルト: `nodejs20.x`）
- `timeout`: タイムアウト秒数（デフォルト: `30`）
- `memory_size`: メモリサイズMB（デフォルト: `128`）
- `aws_region`: AWSリージョン（デフォルト: `ap-northeast-1`）

### 環境変数の追加

**⚠️ セキュリティ上の注意**: API KeyやシークレットはTerraformに直接ハードコードせず、AWS Secrets Managerを使用してください。

#### AWS Secrets Managerを使用する場合（推奨）

1. AWS Secrets Managerでシークレットを作成
2. Lambda関数にSecrets Managerへのアクセス権限を付与
3. Lambda関数内でシークレットを取得

詳細は後述の「セキュアなシークレット管理」セクションを参照してください。

#### 環境変数の追加（非機密情報のみ）

`terraform/lambda.tf` の `environment` ブロックに追加：

```hcl
environment {
  variables = {
    ENVIRONMENT = var.environment
    LOG_LEVEL   = "info"
    REGION      = var.aws_region
  }
}
```

## 📊 デプロイ結果の確認

### GitHub Actions

1. リポジトリの **Actions** タブを開く
2. 最新のワークフロー実行を選択
3. **Deploy to AWS Lambda** ジョブを確認
4. 各ステップのログとサマリーを確認

### AWS Console

1. [AWS Lambda Console](https://console.aws.amazon.com/lambda)を開く
2. `my-lambda-function` を選択
3. **Test** タブでテストイベントを実行

### AWS CLI

```bash
# Lambda関数の情報を取得
aws lambda get-function --function-name my-lambda-function

# Lambda関数を実行
aws lambda invoke \
  --function-name my-lambda-function \
  --payload '{"test": "data"}' \
  --cli-binary-format raw-in-base64-out \
  response.json

# 実行結果を表示
cat response.json
```

## 🛠️ トラブルシューティング

### エラー: `Error: creating CloudWatch Logs Log Group`

ログループが既に存在している可能性があります。AWSコンソールで削除するか、Terraformで `terraform import` してください。

```bash
terraform import aws_cloudwatch_log_group.lambda_logs /aws/lambda/my-lambda-function
```

### エラー: `AccessDenied`

GitHub Secretsの認証情報を確認してください。IAMユーザーに適切な権限が付与されているか確認します。

### デプロイが失敗する

1. GitHub Actionsのログを確認
2. `terraform plan` のエラーメッセージを確認
3. AWS認証情報が正しく設定されているか確認

## 📚 参考資料

- [AWS Lambda Documentation](https://docs.aws.amazon.com/lambda/)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [GitHub Actions Documentation](https://docs.github.com/en/actions)

## 🔒 セキュアなシークレット管理

### AWS Secrets Managerの使用（推奨）

シークレット情報（API Key、パスワード、トークンなど）は絶対に平文でコードに書かないでください。AWS Secrets Managerを使用します。

#### 1. Secrets Managerでシークレットを作成

```bash
aws secretsmanager create-secret \
  --name my-lambda-secrets \
  --secret-string '{"API_KEY":"your-actual-api-key","DB_PASSWORD":"your-password"}'
```

#### 2. Lambda関数にアクセス権限を付与

`terraform/iam.tf` に以下を追加：

```hcl
# Secrets Managerへのアクセス権限
resource "aws_iam_role_policy" "lambda_secrets" {
  name = "${var.function_name}-secrets-policy"
  role = aws_iam_role.lambda_exec.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue"
        ]
        Resource = "arn:aws:secretsmanager:${var.aws_region}:*:secret:my-lambda-secrets-*"
      }
    ]
  })
}
```

#### 3. Lambda関数でシークレットを取得

`lambda/index.js` にシークレット取得処理を追加：

```javascript
const { SecretsManagerClient, GetSecretValueCommand } = require("@aws-sdk/client-secrets-manager");

async function getSecrets() {
  const client = new SecretsManagerClient({ region: "ap-northeast-1" });
  const response = await client.send(
    new GetSecretValueCommand({ SecretId: "my-lambda-secrets" })
  );
  return JSON.parse(response.SecretString);
}

exports.handler = async (event) => {
  const secrets = await getSecrets();
  // secrets.API_KEY を安全に使用
};
```

### 環境変数（GitHub Secrets）の使用

GitHub Actionsでは、以下のシークレットを設定します：

- `AWS_ACCESS_KEY_ID` - AWS認証情報（絶対に平文でコミットしない）
- `AWS_SECRET_ACCESS_KEY` - AWSシークレットキー（絶対に平文でコミットしない）

これらは `.github/workflows/deploy.yml` で以下のように参照します：

```yaml
env:
  AWS_ACCESS_KEY_ID: ${{ secrets.AWS_ACCESS_KEY_ID }}
  AWS_SECRET_ACCESS_KEY: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
```

### ⚠️ やってはいけないこと

❌ Terraformファイルに直接シークレットを書く
❌ JavaScriptファイルに直接API Keyを書く
❌ `.env` ファイルをGitにコミットする
❌ AWS認証情報をコードに埋め込む

✅ AWS Secrets Managerを使う
✅ GitHub Secretsを使う
✅ 環境変数から読み込む
✅ `.gitignore` で機密ファイルを除外する

## 🎯 今後の拡張アイデア

- [ ] 開発環境と本番環境の分離
- [ ] API Gatewayの追加
- [ ] CloudWatch Alarmでのモニタリング
- [ ] Slack通知の追加
- [ ] ロールバック機能

---

## ライセンス

MIT

