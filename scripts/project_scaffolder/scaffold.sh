#!/usr/bin/env bash

set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_NAME="$(basename "$0")"
PROJECT_NAME=""
PROJECT_DIR=""
MODE=""
STACK=""
DRY_RUN=false
INIT_GIT=false
COMMIT_GIT=false
LOG_FILE="$HOME/Journey/shell-scripting/scripts/project_scaffolder/scaffold.log"

mkdir -p "$(dirname "$LOG_FILE")"

if [[ -t 1 ]]; then
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
    BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; BOLD=''; RESET=''
fi

die()       { echo -e "${RED}[ERROR]${RESET} $*" >&2; exit 1; }
info()      { echo -e "${BLUE}[INFO]${RESET} $*"; }
warn()      { echo -e "${YELLOW}[WARN]${RESET} $*"; }
success()   { echo -e "${GREEN}[OK]${RESET} $*"; }

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >> "$LOG_FILE"
}

trap 'die "Script failed at line $LINENO."' ERR
# trap cleanup EXIT

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME [options]

Options:
  -m <mode>     manual | auto (required)
  -n <name>     Project name (required)
  -s <stack>    python | fastapi | node | static-web | mern | fullstack | aiml | agent (required for auto mode)
  -g            Initialize git repo
  -c            Also commit (requires -g)
  -d            Dry run - show structure, don't create
  -h            Show help

Examples:
  ./$SCRIPT_NAME -m auto -n my_api -s fastapi -g -c
  ./$SCRIPT_NAME -m manual -n my_project
EOF
}

while getopts ":m:n:s:gcdh" opt; do
    case "$opt" in 
        m) MODE="$OPTARG" ;;
        n) PROJECT_NAME="$OPTARG" ;;
        s) STACK="$OPTARG" ;;
        g) INIT_GIT=true ;;
        c) COMMIT_GIT=true ;;
        d) DRY_RUN=true ;;
        h) usage; exit 0 ;;
        :) die "Option -$OPTARG requires an argument." ;;
        \?) die "Invalid option: -$OPTARG" ;;
    esac
done

[[ -z "$MODE" ]] && die "Mode required. Use -m manual or -m auto"
[[ -z "$PROJECT_NAME" ]] && die "Project name required. Use -n <name>"
[[ "$MODE" != "manual" && "$MODE" != "auto" ]] && die "Mode must be 'manual' or 'auto'"
$COMMIT_GIT && ! $INIT_GIT && die "-c requires -g (can't commit without initializing git first)"

if [[ "$MODE" == "auto" ]]; then
    case "$STACK" in
        python|fastapi|node|static-web|mern|fullstack|aiml|agent) ;;
        *) die "Invalid stack for auto mode. See -h for valid options."
    esac
fi

PROJECT_DIR="$HOME/Journey/Projects/$PROJECT_NAME"

# --- Shared file generators ---------------
write_gitignore_python() {
    cat > "$PROJECT_DIR/.gitignore" <<'EOF'
__pycache__/
*.pyc
venv/
.env
*.egg-info/
.pytest_cache/
.ipynb_checkpoints
EOF
}

write_gitignore_node() {
    cat > "$PROJECT_DIR/.gitignore" <<'EOF'
node_modules/
.env
dist/
build/
.next/
*.log
EOF
}

write_readme() {
    local title="$1"
    cat > "$PROJECT_DIR/README.md" <<EOF
# $title

## Setup

(Add setup instructions here)

## Run

(Add run instructions here)
EOF
}

# --- Preset: python ---------------
create_python() {
    mkdir -p "$PROJECT_DIR"/{src,tests}
    touch "$PROJECT_DIR/src/__init__.py"
    cat > "$PROJECT_DIR/src/main.py" <<'EOF'
def main():
    print("Hello from your new Python project!")

if __name__ == "__main__":
    main()
EOF
    cat > "$PROJECT_DIR/tests/test_main.py" <<'EOF'
from src.main import main

def test_main(capsys):
    main()
    captured = capsys.readouterr()
    assert "Hello" in captured.out
EOF
    echo "pytest" > "$PROJECT_DIR/requirements.txt"
    write_gitignore_python
    write_readme "$PROJECT_NAME"
}

# --- Preset: fastapi ---------------
create_fastapi() {
    mkdir -p "$PROJECT_DIR"/{app/routers,app/models,app/schemas,tests}
    touch "$PROJECT_DIR/app/__init__.py"

    cat > "$PROJECT_DIR/app/main.py" <<'EOF'
from fastapi import FastAPI

app = FastAPI(title="API")

@app.get("/health")
def health():
    return {"status": "ok"}
EOF

    cat > "$PROJECT_DIR/app/db.py" <<'EOF'
import os
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

DATABASE_URL = os.getenv("DATABASE_URL", "postgresql://user:pass@localhost/dbname")
engine = create_engine(DATABASE_URL)
SessionLocal = sessionmaker(bind=engine)
EOF

    cat > "$PROJECT_DIR/requirements.txt" <<'EOF'
fastapi
uvicorn[standard]
sqlalchemy
psycopg2-binary
python-dotenv
pytest
EOF

    cat > "$PROJECT_DIR/.env.example" <<'EOF'
DATABASE_URL=postgresql://user:pass@localhost:5432/dbname
EOF

    cat > "$PROJECT_DIR/Dockerfile" <<'EOF'
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
EOF

    write_gitignore_python
    write_readme "$PROJECT_NAME"
}

# --- Preset: node ---------------
create_node() {
    mkdir -p "$PROJECT_DIR"/src/{routes,controllers,models}

    cat > "$PROJECT_DIR/src/index.js" <<'EOF'
const express = require('express');
const app = express();
const PORT = process.env.PORT || 3000;

app.use(express.json());

app.get('/health', (req, res) => res.json({ status: 'ok' }));

app.listen(PORT, () => console.log(`Server running on port ${PORT}`));
EOF

    cat > "$PROJECT_DIR/package.json" <<EOF
{
  "name": "$PROJECT_NAME",
  "version": "1.0.0",
  "main": "src/index.js",
  "scripts": {
    "start": "node src/index.js",
    "dev": "nodemon src/index.js"
  },
  "dependencies": {
    "express": "^4.19.2"
  },
  "devDependencies": {
    "nodemon": "^3.1.0"
  }
}
EOF

    echo "PORT=3000" > "$PROJECT_DIR/.env.example"
    write_gitignore_node
    write_readme "$PROJECT_NAME"
}

# --- Preset: static-web ---------------
create_static_web() {
    mkdir -p "$PROJECT_DIR/assets"

    cat > "$PROJECT_DIR/index.html" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>$PROJECT_NAME</title>
    <link rel="stylesheet" href="style.css">
</head>
<body>
    <h1>$PROJECT_NAME</h1>
    <script src="script.js"></script>
</body>
</html>
EOF

    cat > "$PROJECT_DIR/style.css" <<'EOF'
* { margin: 0; padding: 0; box-sizing: border-box; }
body { font-family: sans-serif; background: #0a0a0a; color: #eee; }
EOF

    cat > "$PROJECT_DIR/script.js" <<'EOF'
console.log("Project initialized.");
EOF

    cat > "$PROJECT_DIR/.gitignore" <<'EOF'
.DS_Store
node_modules/
EOF

    write_readme "$PROJECT_NAME"
}

# --- Preset: mern ---------------
create_mern() {
    mkdir -p "$PROJECT_DIR"/server/src/{routes,controllers,models}
    mkdir -p "$PROJECT_DIR"/client   # placeholder — run `npx create-vite client` here manually

    cat > "$PROJECT_DIR/server/src/index.js" <<'EOF'
const express = require('express');
const mongoose = require('mongoose');
require('dotenv').config();

const app = express();
app.use(express.json());

mongoose.connect(process.env.MONGO_URI)
    .then(() => console.log("MongoDB connected"))
    .catch(err => console.error(err));

app.get('/health', (req, res) => res.json({ status: 'ok' }));

const PORT = process.env.PORT || 5000;
app.listen(PORT, () => console.log(`Server on port ${PORT}`));
EOF

    cat > "$PROJECT_DIR/server/package.json" <<EOF
{
  "name": "$PROJECT_NAME-server",
  "version": "1.0.0",
  "main": "src/index.js",
  "scripts": { "start": "node src/index.js", "dev": "nodemon src/index.js" },
  "dependencies": { 
    "express": "^4.19.2", 
    "mongoose": "^8.0.0", 
    "dotenv": "^16.4.0", 
    "cors": "^2.8.5" 
  },
  "devDependencies": { "nodemon": "^3.1.0" }
}
EOF

    cat > "$PROJECT_DIR/server/.env.example" <<'EOF'
MONGO_URI=mongodb://localhost:27017/dbname
PORT=5000
EOF

    cat > "$PROJECT_DIR/client/README_SETUP.md" <<'EOF'
Run inside this folder:
  npx create-vite@latest . --template react
  npm install
  npm run dev
EOF

    write_gitignore_node
    write_readme "$PROJECT_NAME (MERN)"
}

# --- Preset: fullstack (Next.js + FastAPI + PostgreSQL) ---------
create_fullstack() {
    mkdir -p "$PROJECT_DIR"/backend/app/{routers,models,schemas}
    mkdir -p "$PROJECT_DIR"/frontend   # placeholder — run create-next-app here manually

    touch "$PROJECT_DIR/backend/app/__init__.py"
    cat > "$PROJECT_DIR/backend/app/main.py" <<'EOF'
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

app = FastAPI()

app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:3000"],
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.get("/health")
def health():
    return {"status": "ok"}
EOF

    cat > "$PROJECT_DIR/backend/requirements.txt" <<'EOF'
fastapi
uvicorn[standard]
sqlalchemy
psycopg2-binary
python-dotenv
EOF

    cat > "$PROJECT_DIR/backend/Dockerfile" <<'EOF'
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
EOF

    cat > "$PROJECT_DIR/docker-compose.yml" <<EOF
services:
  db:
    image: postgres:16
    environment:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: postgres
      POSTGRES_DB: ${PROJECT_NAME}
    ports: ["5432:5432"]
    volumes: ["pgdata:/var/lib/postgresql/data"]

  backend:
    build: ./backend
    ports: ["8000:8000"]
    depends_on: [db]
    environment:
      DATABASE_URL: postgresql://postgres:postgres@db:5432/${PROJECT_NAME}

volumes:
  pgdata:
EOF

    cat > "$PROJECT_DIR/frontend/README_SETUP.md" <<'EOF'
Run inside this folder:
  npx create-next-app@latest .
EOF

    write_gitignore_python
    write_readme "$PROJECT_NAME (Full Stack)"
}

# --- Preset: aiml ---------------
create_aiml() {
    mkdir -p "$PROJECT_DIR"/{notebooks,src,data/raw,data/processed,models}

    cat > "$PROJECT_DIR/src/data_loader.py" <<'EOF'
def load_data(path):
    """Load and return dataset from path."""
    raise NotImplementedError
EOF

    cat > "$PROJECT_DIR/src/model.py" <<'EOF'
import torch.nn as nn

class Model(nn.Module):
    def __init__(self):
        super().__init__()

    def forward(self, x):
        return x
EOF

    cat > "$PROJECT_DIR/src/train.py" <<'EOF'
def train():
    """Training loop."""
    pass

if __name__ == "__main__":
    train()
EOF

    cat > "$PROJECT_DIR/src/evaluate.py" <<'EOF'
def evaluate():
    """Evaluation loop."""
    pass
EOF

    cat > "$PROJECT_DIR/requirements.txt" <<'EOF'
torch
numpy
pandas
matplotlib
scikit-learn
jupyter
EOF

    cat >> "$PROJECT_DIR/.gitignore" <<'EOF' 2>/dev/null || true
data/raw/*
data/processed/*
models/*.pt
models/*.pth
EOF

    write_gitignore_python
    cat >> "$PROJECT_DIR/.gitignore" <<'EOF'
data/raw/*
data/processed/*
models/*.pt
models/*.pth
EOF
    write_readme "$PROJECT_NAME (AI/ML)"
}

# --- Preset: agent (LangGraph / RAG / Jarvis-style) ---------
create_agent() {
    mkdir -p "$PROJECT_DIR"/src/{tools,memory,graphs}
    mkdir -p "$PROJECT_DIR"/data

    cat > "$PROJECT_DIR/src/agent.py" <<'EOF'
from langgraph.graph import StateGraph

def build_graph():
    """Build and return the agent's LangGraph state machine."""
    raise NotImplementedError

if __name__ == "__main__":
    graph = build_graph()
EOF

    cat > "$PROJECT_DIR/src/tools/__init__.py" <<'EOF'
# Register agent tools here
EOF

    cat > "$PROJECT_DIR/src/memory/__init__.py" <<'EOF'
# Mem0 / pgvector memory integration here
EOF

    cat > "$PROJECT_DIR/requirements.txt" <<'EOF'
langgraph
langchain
mem0ai
pgvector
fastapi
uvicorn[standard]
python-dotenv
EOF

    cat > "$PROJECT_DIR/.env.example" <<'EOF'
OPENAI_API_KEY=
DATABASE_URL=postgresql://user:pass@localhost:5432/dbname
EOF

    write_gitignore_python
    write_readme "$PROJECT_NAME (Agent)"
}

run_manual_mode() {
    echo -e "${BOLD}${CYAN}=== Manual Project Setup ===${RESET}"

    local stack_options=("python" "fastapi" "node" "static-web" "mern" "fullstack" "aiml" "agent")
    echo "Select project stack:"
    select choice in "${stack_options[@]}"; do
        if [[ -n "$choice" ]]; then
            STACK="$choice"
            break
        else
            warn "Invalid selection. Try again."
        fi
    done

    if ! $INIT_GIT; then
        local git_answer
        read -r -p "Initialize git repo? (y/n): " git_answer
        case "$git_answer" in
            [Yy]*) INIT_GIT=true ;;
        esac
    fi

    if $INIT_GIT && ! $COMMIT_GIT; then
        local commit_answer
        read -r -p "Create first commit too? (y/n): " commit_answer
        case "$commit_answer" in
            [Yy]*) COMMIT_GIT=true ;;
        esac
    fi

    if ! $DRY_RUN; then
        local dry_answer
        read -r -p "Dry run only - preview, don't create? (y/n): " dry_answer
        case "$dry_answer" in
            [Yy]*) DRY_RUN=true ;;
        esac
    fi
}

preview_structure() {
    case "$STACK" in
        python)
            cat <<EOF
$PROJECT_NAME/
├── src/
│   ├── __init__.py
│   └── main.py
├── tests/
│   └── test_main.py
├── requirements.txt
├── .gitignore
└── README.md
EOF
            ;;
        fastapi)
            cat <<EOF
$PROJECT_NAME/
├── app/
│   ├── main.py
│   ├── db.py
│   ├── routers/
│   ├── models/
│   └── schemas/
├── tests/
├── requirements.txt
├── Dockerfile
├── .env.example
├── .gitignore
└── README.md
EOF
            ;;
        node)
            cat <<EOF
$PROJECT_NAME/
├── src/
│   ├── index.js
│   ├── routes/
│   ├── controllers/
│   └── models/
├── package.json
├── .env.example
├── .gitignore
└── README.md
EOF
            ;;
        static-web)
            cat <<EOF
$PROJECT_NAME/
├── assets/
├── index.html
├── style.css
├── script.js
├── .gitignore
└── README.md
EOF
            ;;
        mern)
            cat <<EOF
$PROJECT_NAME/
├── server/
│   ├── src/{routes,controllers,models}/
│   ├── package.json
│   └── .env.example
├── client/        (run create-vite manually)
├── .gitignore
└── README.md
EOF
            ;;
        fullstack)
            cat <<EOF
$PROJECT_NAME/
├── backend/
│   ├── app/{routers,models,schemas}/
│   ├── requirements.txt
│   └── Dockerfile
├── frontend/      (run create-next-app manually)
├── docker-compose.yml
├── .gitignore
└── README.md
EOF
            ;;
        aiml)
            cat <<EOF
$PROJECT_NAME/
├── notebooks/
├── src/
│   ├── data_loader.py
│   ├── model.py
│   ├── train.py
│   └── evaluate.py
├── data/{raw,processed}/
├── models/
├── requirements.txt
├── .gitignore
└── README.md
EOF
            ;;
        agent)
            cat <<EOF
$PROJECT_NAME/
├── src/
│   ├── agent.py
│   ├── tools/
│   ├── memory/
│   └── graphs/
├── data/
├── requirements.txt
├── .env.example
├── .gitignore
└── README.md
EOF
            ;;
    esac
}

create_project() {
    if [[ -d "$PROJECT_DIR" ]]; then
        die "Project directory already exists: $PROJECT_DIR"
    fi

    if $DRY_RUN; then
        info "[DRY RUN] Would create project at: $PROJECT_DIR"
        echo
        preview_structure
        return 0
    fi

    mkdir -p "$PROJECT_DIR"

    case "$STACK" in
        python)      create_python ;;
        fastapi)     create_fastapi ;;
        node)        create_node ;;
        static-web)  create_static_web ;;
        mern)        create_mern ;;
        fullstack)   create_fullstack ;;
        aiml)        create_aiml ;;
        agent)       create_agent ;;
        *) die "Unknown stack: $STACK" ;;
    esac

    success "Project created at: $PROJECT_DIR"
    log "Created project: $PROJECT_NAME (stack: $STACK) at $PROJECT_DIR"
}

do_git_init() {
    if $DRY_RUN; then
        warn "[DRY RUN] Would run: git init"
        $COMMIT_GIT && warn "[DRY RUN] Would run: git add . && git commit -m 'Initial commit'"
        return 0
    fi

    (
        cd "$PROJECT_DIR" || die "Could not enter project dir"
        git init -q
        success "Git repo initialized."

        if $COMMIT_GIT; then
            git add .
            git commit -q -m "Initial commit"
            success "Initial commit created."
        fi
    )
}

main() {
    if [[ "$MODE" == "manual" ]]; then
        run_manual_mode
    fi

    create_project

    if $INIT_GIT; then
        do_git_init
    fi

    if ! $DRY_RUN; then
        success "Done. Project: $PROJECT_NAME | Stack: $STACK | Location: $PROJECT_DIR"
    fi
}

main