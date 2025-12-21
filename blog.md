# GitHub Actions で AWS Lambda 関数を自動デプロイする

## はじめに

AWS Lambdaの開発で、コードを変更するたびに手動でデプロイするのは面倒ですよね。

今回は、**GitHub Actions**を使って、コードをプッシュするだけで自動的にLambda関数がデプロイされる仕組みを作ります。

## 完成イメージ

```
コードを編集
    ↓
git push
    ↓
GitHub Actionsが自動起動
    ↓
Lambda関数が自動デプロイ 🚀
```

## 前提条件

以下の準備が完了していることを前提とします：

- AWSアカウントの作成
- デプロイ用IAMユーザーの作成（必要な権限: `AWSLambdaFullAccess`, `IAMFullAccess`, `CloudWatchLogsFullAccess`）
- GitHub Secretsの設定（`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`）

> 詳細なセットアップ手順は [README.md](README.md) を参照してください。

## Lambda関数の作成

まずは、シンプルなLambda関数を作成します。

**lambda/index.js**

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

**lambda/package.json**

```json
{
  "name": "lambda-function",
  "version": "1.0.0",
  "description": "Simple Lambda function with GitHub Actions deployment",
  "main": "index.js"
}
```

## GitHub Actionsワークフローの作成

ここが本題です。GitHub Actionsワークフローを作成して、自動デプロイを実現します。

**.github/workflows/deploy.yml**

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
      
      - name: Terraform Plan
        working-directory: ./terraform
        run: terraform plan -out=tfplan
      
      - name: Terraform Apply
        working-directory: ./terraform
        run: terraform apply -auto-approve tfplan
      
      - name: Test Lambda function
        id: lambda
        working-directory: ./terraform
        run: |
          FUNCTION_NAME=$(terraform output -raw lambda_function_name)
          aws lambda invoke \
            --function-name $FUNCTION_NAME \
            --payload '{"test": "data"}' \
            --cli-binary-format raw-in-base64-out \
            response.json
          cat response.json
```

### ワークフローのポイント

#### 1. トリガー設定

```yaml
on:
  push:
    branches:
      - main
  workflow_dispatch:
```

- `main`ブランチへのプッシュで自動実行
- `workflow_dispatch`で手動実行も可能

#### 2. AWS認証

```yaml
- name: Configure AWS credentials
  uses: aws-actions/configure-aws-credentials@v2
  with:
    aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
    aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
    aws-region: ap-northeast-1
```

GitHub Secretsに保存した認証情報を使って、安全にAWSに接続します。

#### 3. Terraformでデプロイ

```yaml
- name: Terraform Apply
  working-directory: ./terraform
  run: terraform apply -auto-approve tfplan
```

Terraformを使ってLambda関数とインフラを一緒にデプロイ。`-auto-approve`で自動承認します。

#### 4. デプロイ後のテスト

```yaml
- name: Test Lambda function
  run: |
    aws lambda invoke \
      --function-name $FUNCTION_NAME \
      --payload '{"test": "data"}' \
      response.json
```

デプロイ後、自動的にLambda関数を実行してテストします。

## 実際に使ってみる

### 初回デプロイ

```bash
git init
git add .
git commit -m "Initial commit: Lambda with GitHub Actions"
git push origin main
```

プッシュすると、GitHub Actionsが自動的に起動します。

### デプロイ状況の確認

GitHubリポジトリの **Actions** タブを開くと、ワークフローの実行状況が確認できます。

![GitHub Actions](https://via.placeholder.com/800x400?text=GitHub+Actions+Workflow)

成功すると、✅が表示され、サマリーにLambda関数の情報が表示されます。

### Lambda関数の更新

コードを修正してプッシュするだけです。

```javascript
// lambda/index.js
message: 'Hello from Updated Lambda!'  // メッセージを変更
version: '2.0.0'  // バージョンを更新
```

```bash
git add lambda/index.js
git commit -m "Update Lambda function message"
git push origin main
```

GitHub Actionsが自動的に起動し、更新がデプロイされます。

## GitHub Actionsを使うメリット

### 1. 自動化で時間短縮

手動デプロイが不要になり、コードをプッシュするだけで自動的にデプロイされます。

### 2. 人的ミスの削減

デプロイプロセスが標準化され、手順の抜け漏れがなくなります。

### 3. デプロイ履歴の可視化

GitHub Actionsのログで、いつ誰がデプロイしたかが一目瞭然です。

### 4. ロールバックが簡単

問題があれば、以前のコミットに戻してプッシュするだけでロールバックできます。

## トラブルシューティング

### GitHub Actionsが起動しない

**確認ポイント:**
- プッシュしたブランチは `main` か？
- `.github/workflows/deploy.yml` のパスは正しいか？
- ワークフローファイルの構文エラーはないか？

### デプロイが失敗する

**確認ポイント:**
- GitHub Secretsの設定は正しいか？
- IAMユーザーの権限は足りているか？
- GitHub Actionsのログでエラーメッセージを確認

## さらなる拡張

### 複数環境への対応

```yaml
on:
  push:
    branches:
      - main        # 開発環境
      - production  # 本番環境
```

ブランチごとに異なる環境にデプロイできます。

### Slack通知の追加

デプロイ結果をSlackに通知することも可能です。

```yaml
- name: Notify Slack
  uses: 8398a7/action-slack@v3
  with:
    status: ${{ job.status }}
    webhook_url: ${{ secrets.SLACK_WEBHOOK }}
```

### API Gatewayの追加

Lambda関数をHTTPエンドポイントとして公開し、REST APIを作成できます。

## まとめ

GitHub Actionsを使うことで、コードをプッシュするだけでLambda関数が自動的にデプロイされる仕組みを実現できました。

**実現できたこと:**

✅ コードをプッシュするだけで自動デプロイ  
✅ デプロイ後の自動テスト  
✅ デプロイ履歴の可視化  
✅ 人的ミスの削減

GitHub Actionsを活用することで、開発者はインフラの詳細を気にすることなく、アプリケーションの開発に集中できます。

ぜひ、この仕組みをベースに、API GatewayやDynamoDBなどを追加して、より本格的なサーバーレスアプリケーションを構築してみてください！

---

## 参考リンク

- [プロジェクトのREADME（詳細な設定手順）](README.md)
- [AWS Lambda Documentation](https://docs.aws.amazon.com/lambda/)
- [GitHub Actions Documentation](https://docs.github.com/en/actions)
- [GitHub Actions for AWS](https://github.com/aws-actions)
