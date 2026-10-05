#!/bin/bash
# Runs on EC2 via SSM Run Command. Pulls latest app code and rebuilds containers.
set -euo pipefail

# Base configuration defaults
export AWS_DEFAULT_REGION="${AWS_REGION:-us-east-2}"
SSM_DEPLOY_CONFIG="${SSM_DEPLOY_CONFIG:-/dev/vulnbank/deploy_config}"
COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-vulnbank}"

# Allow overriding from file if it exists
if [ -f /aws/default/SSM_DEPLOY_CONFIG ]; then
  SSM_DEPLOY_CONFIG=$(cat /aws/default/SSM_DEPLOY_CONFIG)
fi

# Fetch configuration from SSM
CONFIG_JSON=$(aws ssm get-parameter --name "$SSM_DEPLOY_CONFIG" --query Parameter.Value --output text)

# Safe jq parsing with fallbacks to prevent destructive variable overwrites
APP_DIR=$(echo "$CONFIG_JSON" | jq -r '.app_install_dir // "/opt/vuln-bank"')
APP_REPO_URL=$(echo "$CONFIG_JSON" | jq -r '.app_repo_url')
APP_REPO_BRANCH=$(echo "$CONFIG_JSON" | jq -r '.app_repo_branch // "main"')
SECRET_ARN=$(echo "$CONFIG_JSON" | jq -r '.secret_arn')

# Create the application directory before attempting to cd into it
mkdir -p "$APP_DIR"
cd "$APP_DIR"

# After cd "$APP_DIR"
if [ -d .git ]; then
  git fetch origin
  LOCAL=$(git rev-parse HEAD)
  REMOTE=$(git rev-parse origin/"$APP_REPO_BRANCH")
if [ "$LOCAL" = "$REMOTE" ]; then
  echo "Application source is already up to date; continuing to refresh runtime configuration."
else
  git checkout "$APP_REPO_BRANCH"
  git pull origin "$APP_REPO_BRANCH"
fi
  git checkout "$APP_REPO_BRANCH"
  git pull origin "$APP_REPO_BRANCH"
else
  git clone --branch "$APP_REPO_BRANCH" "$APP_REPO_URL" "$APP_DIR"
fi

# Resilient Git Logic to avoid "clone into populated directory" errors
if [ ! -d .git ]; then
  git init
  git remote add origin "$APP_REPO_URL"
fi

# Force a clean sync to ensure the EC2 directory exactly matches the remote branch
git remote set-url origin "$APP_REPO_URL"
git fetch origin
git reset --hard origin/"$APP_REPO_BRANCH"
git clean -fd

# Fetch database and API secrets
SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" --query SecretString --output text)
DB_PASSWORD=$(echo "$SECRET_JSON" | jq -r '.DB_PASSWORD')
DEEPSEEK_API_KEY=$(echo "$SECRET_JSON" | jq -r '.DEEPSEEK_API_KEY // empty')

# Generate environment file (docker compose interpolates ${DB_PASSWORD} from this)
cat > "$APP_DIR/.env" <<EOF
DB_NAME=vulnerable_bank
DB_USER=postgres
DB_PASSWORD=$DB_PASSWORD
DB_HOST=db
DB_PORT=5432
DEEPSEEK_API_KEY=$DEEPSEEK_API_KEY
EOF

# Production compose override: no public Postgres port, persist volumes on EBS,
# and inject the real DB password (from .env) into both containers.
cat > "$APP_DIR/docker-compose.prod.yml" <<'COMPOSE'
services:
  web:
    ports:
      - "80:5000"
    environment:
      DB_PASSWORD: $${DB_PASSWORD}
    volumes:
      - /data/vuln-bank/uploads:/app/static/uploads
  db:
    ports: []
    environment:
      POSTGRES_PASSWORD: $${DB_PASSWORD}
    volumes:
      - /data/vuln-bank/volumes/postgres_data:/var/lib/postgresql/data
COMPOSE

export COMPOSE_FILE="docker-compose.yml:docker-compose.prod.yml"

# Pull images for layer caching (old containers keep running)
docker compose -p "$COMPOSE_PROJECT_NAME" pull

# Build new images (old containers still serve traffic)
docker compose -p "$COMPOSE_PROJECT_NAME" build --pull

# Stop old containers and start new ones
docker compose -p "$COMPOSE_PROJECT_NAME" up -d --remove-orphans
docker image prune -f

echo "Deploy finished successfully."