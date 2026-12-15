#!/bin/bash
# Runs on EC2 via SSM Run Command. Pulls latest app code and rebuilds containers.
# The app is vendored in this repo under vuln-bank-main/; EC2 clones this repo
# and deploys from that subdirectory (see app_subdir in the SSM deploy config).
set -euo pipefail

# Base configuration defaults
export AWS_DEFAULT_REGION="${AWS_REGION:-us-east-2}"
SSM_DEPLOY_CONFIG="${SSM_DEPLOY_CONFIG:-/dev/vulnbank/deploy_config}"
COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-vulnbank}"

# Fetch configuration from SSM
CONFIG_JSON=$(aws ssm get-parameter --name "$SSM_DEPLOY_CONFIG" --query Parameter.Value --output text)

# Safe jq parsing with fallbacks to prevent destructive variable overwrites
APP_DIR=$(echo "$CONFIG_JSON" | jq -r '.app_install_dir // "/opt/vuln-bank"')
APP_SUBDIR=$(echo "$CONFIG_JSON" | jq -r '.app_subdir // "vuln-bank-main"')
APP_REPO_URL=$(echo "$CONFIG_JSON" | jq -r '.app_repo_url')
APP_REPO_BRANCH=$(echo "$CONFIG_JSON" | jq -r '.app_repo_branch // "main"')
SECRET_ARN=$(echo "$CONFIG_JSON" | jq -r '.secret_arn')

# Create the application directory before attempting to cd into it
mkdir -p "$APP_DIR"
cd "$APP_DIR"

# Sync the clone to the remote branch (clone on first deploy, reset after)
if [ ! -d .git ]; then
  git clone --branch "$APP_REPO_BRANCH" "$APP_REPO_URL" "$APP_DIR"
else
  git remote set-url origin "$APP_REPO_URL"
  git fetch origin
  git checkout "$APP_REPO_BRANCH"
  git reset --hard origin/"$APP_REPO_BRANCH"
  git clean -fd
fi

# Deploy from the vendored app subdirectory
cd "$APP_DIR/$APP_SUBDIR"

# Fetch database and API secrets
SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" --query SecretString --output text)
DB_PASSWORD=$(echo "$SECRET_JSON" | jq -r '.DB_PASSWORD')
DEEPSEEK_API_KEY=$(echo "$SECRET_JSON" | jq -r '.DEEPSEEK_API_KEY // empty')

# Generate environment file (docker compose interpolates ${DB_PASSWORD} from this)
cat > "$APP_DIR/$APP_SUBDIR/.env" <<EOF
DB_NAME=vulnerable_bank
DB_USER=postgres
DB_PASSWORD=$DB_PASSWORD
DB_HOST=db
DB_PORT=5432
DEEPSEEK_API_KEY=$DEEPSEEK_API_KEY
EOF

# Production compose override: no public Postgres port, persist volumes on EBS,
# and inject the real DB password (from .env) into every service that uses it.
# The upstream compose hardcodes DB_PASSWORD=postgres / POSTGRES_PASSWORD=postgres
# in web, xss-cleaner and db, so all three must be overridden here.
cat > "$APP_DIR/$APP_SUBDIR/docker-compose.prod.yml" <<'COMPOSE'
services:
  web:
    ports:
      - "80:5000"
    environment:
      DB_PASSWORD: $${DB_PASSWORD}
      DEEPSEEK_API_KEY: $${DEEPSEEK_API_KEY}
    volumes:
      - /data/vuln-bank/uploads:/app/static/uploads
  xss-cleaner:
    environment:
      DB_PASSWORD: $${DB_PASSWORD}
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
