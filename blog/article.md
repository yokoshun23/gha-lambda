# GitHub Actions で AWS Lambda 関数を自動デプロイする

## はじめに

こんにちは。shumpei です。

AWS Lambda は、サーバーレスアーキテクチャを実現するための強力なサービスです。GitHub Actions を使用すると、コードをプッシュするだけで自動的に Lambda 関数をデプロイすることが可能です。

本記事では、GitHub Actions でCI/CDパイプラインを構築し、コードの変更をリポジトリにプッシュするだけで、自動的にLambda関数がデプロイされる仕組みを構築する方法を紹介していきます。

## 構成概要

今回は以下の構成で実装していきます。

### システム構成

```
GitHub リポジトリ
  ├─ lambda/index.js (Lambda 関数コード)
  └─ .github/workflows/deploy.yml (ワークフロー定義)
         │
         │ git push でトリガー
         ↓
  GitHub Actions (自動実行)
         │
         │ AWS にデプロイ
         ↓
  AWS Lambda (本番環境)
```

### デプロイの流れ

1. **コードを編集** → Lambda 関数のコードを修正
2. **git push** → GitHub にプッシュ
3. **GitHub Actions が起動** → ワークフローが自動実行
4. **Lambda 関数をデプロイ** → AWS に自動デプロイ
5. **自動テスト** → デプロイ後、動作確認を実行
6. **完了** → サマリーで結果を確認


## 必要なリソース

今回の GitHub Actions で Lambda 関数を自動デプロイする方法で必要となるリソースを簡単に説明していきます。

- **Lambda 関数コード**  
  実際に実行される JavaScript コードです。`lambda/` ディレクトリに配置します。

- **GitHub Actions ワークフロー**  
  `.github/workflows/deploy.yml` に定義する自動デプロイのパイプラインです。コードをプッシュすると自動的に実行されます。

- **Terraform 定義ファイル**  
  Lambda 関数とインフラリソースを定義します（本記事では詳細は省略します）。

- **GitHub Secrets**  
  AWS 認証情報を安全に保管するための GitHub の機能です。`AWS_ACCESS_KEY_ID` と `AWS_SECRET_ACCESS_KEY` を設定します。

## 前提となる基本構成

本記事では、以下の準備が完了している前提で進めていきます。

- AWS アカウントの作成
- デプロイ用 IAM ユーザーの作成（必要な権限: `AWSLambdaFullAccess`, `IAMFullAccess`, `CloudWatchLogsFullAccess`）
- GitHub リポジトリの作成
- GitHub Secrets の設定（`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`）

これらのリソース実装の記載は省略させていただくのであらかじめご了承ください。

## Lambda 関数の作成

まずは、シンプルな Lambda 関数を作成していきます。

### lambda/index.js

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

### lambda/package.json

```json
{
  "name": "lambda-function",
  "version": "1.0.0",
  "description": "Simple Lambda function with GitHub Actions deployment",
  "main": "index.js"
}
```

## GitHub Actions ワークフローの実装

### 1. ワークフローファイルの作成

`.github/workflows/deploy.yml` を作成します。各ステップについてはコメントを追加しました。

```yaml
# ワークフロー名
name: Deploy Lambda to AWS

# トリガー設定: main ブランチへのプッシュで自動実行
on:
  push:
    branches:
      - main

jobs:
  deploy:
    name: Deploy to AWS Lambda
    runs-on: ubuntu-latest
    
    steps:
      # ステップ1: リポジトリのコードをチェックアウト
      - name: Checkout code
        uses: actions/checkout@v3
      
      # ステップ2: AWS 認証情報を設定
      # GitHub Secrets に保存した認証情報を使用
      - name: Configure AWS credentials
        uses: aws-actions/configure-aws-credentials@v2
        with:
          aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region: ap-northeast-1
      
      # ステップ3: Terraform のセットアップ
      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v2
        with:
          terraform_version: 1.6.0
      
      # ステップ4: Terraform の初期化
      # プロバイダーやモジュールをダウンロード
      - name: Terraform Init
        working-directory: ./terraform
        run: terraform init
      
      # ステップ5: Terraform の実行計画を作成
      # どのようなリソースが作成・変更されるか確認
      - name: Terraform Plan
        working-directory: ./terraform
        run: terraform plan -out=tfplan
      
      # ステップ6: Terraform を実行してインフラをデプロイ
      # Lambda 関数、IAM ロール、CloudWatch Logs などを作成
      - name: Terraform Apply
        working-directory: ./terraform
        run: terraform apply -auto-approve tfplan
      
      # ステップ7: デプロイされた Lambda 関数の情報を取得
      # 後続のステップで使用するために GITHUB_OUTPUT に保存
      - name: Get Lambda function info
        id: lambda
        working-directory: ./terraform
        run: |
          FUNCTION_NAME=$(terraform output -raw lambda_function_name)
          FUNCTION_ARN=$(terraform output -raw lambda_function_arn)
          echo "function_name=$FUNCTION_NAME" >> $GITHUB_OUTPUT
          echo "function_arn=$FUNCTION_ARN" >> $GITHUB_OUTPUT
      
      # ステップ8: Lambda 関数のテスト実行
      # デプロイした Lambda 関数が正常に動作するか確認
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
      
      # ステップ9: デプロイサマリーを GitHub Actions に表示
      # Actions タブで見やすいサマリーを表示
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


### 2. ワークフローの重要ポイント

**トリガー設定**  
`main` ブランチへのプッシュで自動実行されます。

**AWS 認証**  
GitHub Secrets に保存した認証情報を使って、安全に AWS に接続します。

**Terraform でデプロイ**  
Init、Plan、Apply といったステップが実行され、Lambda 関数、IAM ロール、CloudWatch Logs などが自動的に作成されます。
（フォーマットチェックや構文検証を追加してもいいかもしれません）

**Lambda 関数情報の取得**  
`$GITHUB_OUTPUT` に書き込むことで、後続のステップから `${{ steps.lambda.outputs.function_name }}` のように参照できます。

**自動テスト**  
デプロイ後、自動的に Lambda 関数を実行してテストします。`aws lambda invoke` コマンドで実際に関数を呼び出し、正常に動作することを確認します。

**デプロイサマリー**  
`$GITHUB_STEP_SUMMARY` に書き込むことで、GitHub の Actions タブで見やすいサマリーが表示されます。

以上で、GitHub Actions ワークフローの実装に必要な主要設定が完了です。

## デプロイと確認

GitHub Actions ワークフローの記述が完了したら、変更をコミットしてプッシュします。
プッシュすると、GitHub Actions が自動的に起動します。

### デプロイ状況の確認

GitHub リポジトリの **Actions** タブを開くと、ワークフローの実行状況が確認できます。

1. **Actions タブ**  
   最新のワークフロー実行を選択

2. **各ステップの確認**  
   実行状況とログを確認

3. **デプロイ成功の確認**  
   ✅ が表示され、サマリーに Lambda 関数の情報（関数名、ARN、テスト結果）が表示される

デプロイが完了したら AWS コンソール上で実際にリソースが作成されていることを確認しましょう。

1. **AWS Lambda Console**  
   `my-lambda-function` という名前の Lambda 関数が作成されていること

2. **CloudWatch Logs**  
   `/aws/lambda/my-lambda-function` という名前のロググループが作成されていること

### 動作確認

各リソースのデプロイが完了したら、Lambda 関数を実行して動作確認していきます。

#### AWS コンソールでの確認

1. [AWS Lambda Console](https://console.aws.amazon.com/lambda) を開く
2. `my-lambda-function` を選択
3. **Test** タブでテストイベントを作成・実行
4. 実行結果とログを確認

#### AWS CLI での確認

```bash
# Lambda 関数を実行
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

以上で Lambda 関数が正常に動作していることが確認できました。

このように、GitHub Actions を使用することで、コードをプッシュするだけで自動的に Lambda 関数がデプロイされる仕組みを実現できます。

### Lambda 関数の更新

Lambda 関数を更新したい場合、コードを修正してプッシュするだけで自動的にデプロイされます。
プッシュすると GitHub Actions が自動的に起動し、新しいバージョンの Lambda 関数がデプロイされます。手動でのデプロイ作業は一切不要です。

## 注意事項

- GitHub Actions の無料枠には制限があります（月 2,000 分）
- AWS 認証情報は絶対にコードにハードコードしないでください
- 本番環境では、最小権限の原則に従った IAM ポリシーを使用することをお勧めします
- 検証後のリソース削除忘れにご注意ください

## まとめ

GitHub Actions を使用して、AWS Lambda 関数の自動デプロイパイプラインを構築してみました。

**ポイントをおさらいすると：**

- **Lambda 関数のコード**を `lambda/` ディレクトリに配置
- **GitHub Actions ワークフロー**で自動デプロイを実現
- **GitHub Secrets** で安全に AWS 認証
- **自動テスト**でデプロイ後の動作を確認
- **サマリー機能**でデプロイ結果を可視化

今回は基本的な自動デプロイの仕組みを紹介しました。
実運用では環境分離や承認プロセス、モニタリングなど、さらに考慮すべき点がありますが、ご自身の要件に合わせて拡張していただければと思います。

本記事がご参考になれば幸いです。

## 参考リンク

### AWS 公式ドキュメント

[blogcard url = "https://docs.aws.amazon.com/ja_jp/lambda/latest/dg/welcome.html"]

### GitHub Actions 公式ドキュメント

[blogcard url = "https://docs.github.com/jp/actions"]
