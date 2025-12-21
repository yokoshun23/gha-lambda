# GitHub Actions で AWS Lambda 関数を自動デプロイする方法

## 1. はじめに

AWS Lambdaは、サーバーレスアーキテクチャを実現するための強力なサービスですが、Lambda関数のデプロイを手動で行うと、時間がかかり、ミスも発生しやすくなります。

本プロジェクトでは、**GitHub Actions**でCI/CDパイプラインを構築することで、コードの変更をリポジトリにプッシュするだけで、自動的にLambda関数がデプロイされる仕組みを実現します。

### この構成で実現すること

- GitHub Actionsによる自動デプロイパイプライン
- mainブランチへのプッシュで自動デプロイ
- Lambda関数の自動ビルドとパッケージング
- デプロイ後の自動動作確認

## 2. 必要な準備

### 2.1 AWS IAMユーザーとアクセスキーの作成

GitHub ActionsからAWSにアクセスするためのIAMユーザーを作成します。

#### IAMユーザーに必要な権限

以下のAWSマネージドポリシーをアタッチします：

- **`AWSLambdaFullAccess`** - Lambda関数の作成・更新・削除
- **`IAMFullAccess`** - Lambda実行ロールの作成・管理
- **`CloudWatchLogsFullAccess`** - ログの作成・管理

この3つのマネージドポリシーで、Lambda関数のデプロイに必要な権限が揃います。

> **セキュリティのヒント**: 本番環境では、必要最小限の権限のみを付与したカスタムポリシーの使用を検討してください。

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

> **補足**: 本プロジェクトでは、インフラ管理にTerraformを使用しますが、GitHub Actionsがメインのテーマです。Terraformの詳細な説明は省略し、GitHub Actionsワークフローに焦点を当てます。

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

## 4. GitHub Actionsワークフローの設定

### 4.1 デプロイワークフロー（`.github/workflows/deploy.yml`）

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

### 4.2 ワークフローの説明

このワークフローは、`main`ブランチにプッシュされた際に以下の処理を自動実行します：

1. **Checkout code**: リポジトリのコードをチェックアウト
2. **Configure AWS credentials**: GitHub Secretsから認証情報を取得してAWSに接続
3. **Setup Terraform**: Terraformをセットアップ（インフラ管理用）
4. **Terraform Init**: Terraformを初期化し、プロバイダーをダウンロード
5. **Terraform Plan**: 実行計画を作成し、何が変更されるかを確認
6. **Terraform Apply**: Lambda関数とインフラをデプロイ（自動承認）
7. **Get Lambda function info**: デプロイされたLambda関数の情報を取得
8. **Test Lambda function**: Lambda関数を実行して動作確認
9. **Deployment Summary**: デプロイ結果をGitHub Actionsのサマリーに表示

> **ポイント**: このワークフローの核心は、コードをプッシュするだけでLambda関数が自動的にデプロイされることです。Terraformはインフラ管理の補助ツールとして使用しています。

## 5. 実際にデプロイしてみる

### 5.1 初回デプロイ

リポジトリを作成し、コードをプッシュします。

```bash
# Gitリポジトリの初期化
git init
git add .
git commit -m "Initial commit: Lambda with GitHub Actions"

# GitHubリポジトリと連携
git branch -M main
git remote add origin https://github.com/your-username/github-actions-lambda.git
git push -u origin main
```

プッシュすると、GitHub Actionsが自動的に起動し、Lambdaがデプロイされます。

### 5.2 デプロイ状況の確認

1. GitHubリポジトリの **Actions** タブを開く
2. 最新のワークフロー実行を選択
3. 各ステップの実行状況とログを確認
4. デプロイが成功すると、サマリーにLambda関数の情報が表示される

### 5.3 Lambda関数の動作確認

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

### 5.4 Lambda関数の更新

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

## 6. GitHub Actionsを使うメリット

### 6.1 自動化による効率化

- 手動デプロイが不要になり、作業時間を大幅に削減
- コードをプッシュするだけで自動的にデプロイ
- デプロイプロセスを標準化し、人的ミスを削減

### 6.2 継続的インテグレーション・デプロイ（CI/CD）

- コードの変更を即座に本番環境に反映
- デプロイ履歴をGitHub Actionsで確認可能
- ロールバックも簡単に実行可能

### 6.3 チーム開発の効率化

- デプロイプロセスをチーム全体で共有
- コードレビューとデプロイを統合
- デプロイ結果を可視化

### 6.4 コスト削減

- GitHub Actionsの無料枠を活用
- 手動作業の削減による時間コストの削減
- デプロイミスによる障害コストの削減

## 7. トラブルシューティング

### 7.1 エラー: `AccessDenied`

**原因**: IAMユーザーの権限不足、またはGitHub Secretsの設定ミス

**解決方法**:
1. IAMユーザーに適切な権限が付与されているか確認
2. GitHub Secretsの値が正しいか確認
3. アクセスキーIDとシークレットアクセスキーに余分なスペースがないか確認

### 7.2 エラー: Lambda関数が更新されない

**原因**: コードの変更が検出されていない、またはデプロイが失敗している

**解決方法**:
1. GitHub Actionsのログを確認
2. `lambda/` ディレクトリ内のファイルが正しく変更されているか確認
3. コミット・プッシュして再度デプロイ

### 7.3 エラー: GitHub Actionsが起動しない

**原因**: ワークフローファイルの設定ミス、またはブランチ名の不一致

**解決方法**:
1. `.github/workflows/deploy.yml` の `on.push.branches` を確認
2. プッシュしたブランチ名が `main` と一致しているか確認
3. ワークフローファイルの構文エラーがないか確認

## 8. 今後の拡張アイデア

### 8.1 複数環境への対応

GitHub Actionsで開発環境と本番環境を分離：

```yaml
# 開発環境は main ブランチ、本番環境は production ブランチ
on:
  push:
    branches:
      - main        # 開発環境
      - production  # 本番環境
```

環境変数で環境を切り替えることも可能です。

### 8.2 API Gatewayの追加

Lambda関数をHTTPエンドポイントとして公開することで、REST APIとして利用できます。GitHub ActionsワークフローでAPI Gatewayも自動デプロイできます。

### 8.3 Slack通知の追加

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

## 9. セキュリティのベストプラクティス

- AWS認証情報は絶対にコードにハードコードしない
- GitHub Secretsを使用して認証情報を安全に管理
- `.gitignore` で機密ファイルを除外
- 本番環境では最小権限の原則に従ったIAMポリシーを使用

詳細は `SECURITY.md` を参照してください。

---

## 参考資料

- [AWS Lambda Documentation](https://docs.aws.amazon.com/lambda/)
- [GitHub Actions Documentation](https://docs.github.com/en/actions)
- [GitHub Actions for AWS](https://github.com/aws-actions)
- [AWS Lambda Best Practices](https://docs.aws.amazon.com/lambda/latest/dg/best-practices.html)

## ライセンス

MIT
