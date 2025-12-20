# セキュリティガイドライン

## 🔒 シークレット管理のベストプラクティス

このプロジェクトでは、セキュリティを最優先事項として扱います。以下のガイドラインに従ってください。

## ❌ 絶対にやってはいけないこと

### 1. コードにシークレットを直接書かない

```javascript
// ❌ 悪い例
const API_KEY = "sk-1234567890abcdef"; // 絶対にこうしない！
const PASSWORD = "mypassword123";      // 絶対にこうしない！
```

```hcl
# ❌ 悪い例（Terraform）
environment {
  variables = {
    API_KEY = "sk-1234567890abcdef"  # 絶対にこうしない！
  }
}
```

### 2. 認証情報をGitにコミットしない

以下のファイルは絶対にコミットしないでください：

- `.env` ファイル
- `credentials` ファイル
- `*.tfvars` ファイル（機密情報を含む場合）
- `secrets.json` などのシークレットファイル
- AWSアクセスキーやパスワードを含む任意のファイル

### 3. ハードコードされた認証情報を使わない

```bash
# ❌ 悪い例
export AWS_ACCESS_KEY_ID="AKIAIOSFODNN7EXAMPLE"
export AWS_SECRET_ACCESS_KEY="wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
```

## ✅ 推奨される方法

### 1. AWS Secrets Managerを使用する

#### シークレットの作成

```bash
aws secretsmanager create-secret \
  --name my-lambda-secrets \
  --description "Lambda function secrets" \
  --secret-string '{
    "API_KEY": "your-actual-api-key",
    "DB_PASSWORD": "your-actual-password",
    "THIRD_PARTY_TOKEN": "your-token"
  }'
```

#### Lambda関数でシークレットを取得

```javascript
const { SecretsManagerClient, GetSecretValueCommand } = require("@aws-sdk/client-secrets-manager");

async function getSecrets() {
  const client = new SecretsManagerClient({ 
    region: process.env.AWS_REGION || "ap-northeast-1" 
  });
  
  try {
    const response = await client.send(
      new GetSecretValueCommand({ 
        SecretId: "my-lambda-secrets" 
      })
    );
    return JSON.parse(response.SecretString);
  } catch (error) {
    console.error("Error retrieving secrets:", error);
    throw error;
  }
}

exports.handler = async (event) => {
  const secrets = await getSecrets();
  const apiKey = secrets.API_KEY; // 安全に使用
  // ...
};
```

### 2. GitHub Secretsを使用する

#### GitHub Secretsの設定

1. リポジトリの **Settings** → **Secrets and variables** → **Actions**
2. **New repository secret** をクリック
3. 以下のシークレットを追加：
   - `AWS_ACCESS_KEY_ID`
   - `AWS_SECRET_ACCESS_KEY`

#### GitHub Actionsでの使用

```yaml
- name: Configure AWS credentials
  uses: aws-actions/configure-aws-credentials@v4
  with:
    aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
    aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
    aws-region: ap-northeast-1
```

### 3. 環境変数を使用する（ローカル開発）

#### .envファイルを使用（Gitには含めない）

```bash
# .env（.gitignoreに含める）
AWS_PROFILE=my-profile
ENVIRONMENT=development
LOG_LEVEL=debug
```

#### .env.exampleファイルを提供

```bash
# .env.example（Gitにコミットする）
# AWS_PROFILE=your-profile
# ENVIRONMENT=development
# LOG_LEVEL=info
```

### 4. IAMロールを使用する（推奨）

可能な限り、アクセスキーの代わりにIAMロールを使用します：

- EC2/ECS/Lambda: インスタンスプロファイル/実行ロール
- ローカル開発: AWS CLI profiles (`aws configure --profile`)
- GitHub Actions: OIDC（OpenID Connect）による一時認証情報

#### OIDC認証の例（推奨）

```yaml
- name: Configure AWS credentials (OIDC)
  uses: aws-actions/configure-aws-credentials@v4
  with:
    role-to-assume: arn:aws:iam::123456789012:role/GitHubActionsRole
    aws-region: ap-northeast-1
```

## 🔍 シークレットの漏洩チェック

### Git履歴のスキャン

```bash
# git-secretsのインストール
brew install git-secrets

# リポジトリの設定
git secrets --install
git secrets --register-aws

# 既存ファイルのスキャン
git secrets --scan

# 履歴全体のスキャン
git secrets --scan-history
```

### GitGuardianやTruffleHogの使用

```bash
# TruffleHogのインストール
pip install truffleHog

# スキャン実行
trufflehog --regex --entropy=True .
```

## 🚨 シークレットが漏洩した場合の対応

### 1. 即座にシークレットを無効化

```bash
# AWSアクセスキーの無効化
aws iam update-access-key \
  --access-key-id AKIAIOSFODNN7EXAMPLE \
  --status Inactive \
  --user-name your-username

# または削除
aws iam delete-access-key \
  --access-key-id AKIAIOSFODNN7EXAMPLE \
  --user-name your-username
```

### 2. 新しいシークレットを生成

```bash
# 新しいアクセスキーを作成
aws iam create-access-key --user-name your-username
```

### 3. Git履歴から削除

```bash
# BFG Repo-Cleanerを使用（推奨）
bfg --replace-text passwords.txt

# または git filter-branch（非推奨）
git filter-branch --tree-filter 'rm -f path/to/secret' HEAD
```

### 4. GitHubに通知

漏洩したシークレットをGitHubに報告：
https://github.com/security/advisories

## 📋 チェックリスト

デプロイ前に以下を確認してください：

- [ ] `.gitignore` に機密ファイルが含まれている
- [ ] コード内にハードコードされたシークレットがない
- [ ] AWS Secrets Managerまたは環境変数を使用している
- [ ] GitHub Secretsが正しく設定されている
- [ ] `.env.example` ファイルが提供されている
- [ ] IAMポリシーが最小権限の原則に従っている
- [ ] アクセスキーの代わりにIAMロールを使用している（可能な場合）

## 📚 参考資料

- [AWS Secrets Manager Best Practices](https://docs.aws.amazon.com/secretsmanager/latest/userguide/best-practices.html)
- [GitHub Encrypted Secrets](https://docs.github.com/en/actions/security-guides/encrypted-secrets)
- [OWASP Secrets Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html)

## 🙋 質問やセキュリティ上の懸念がある場合

セキュリティに関する問題を発見した場合は、公開のIssueではなく、
プライベートな方法で報告してください。

---

**セキュリティは全員の責任です。疑わしい場合は、常に慎重に対処してください。**

