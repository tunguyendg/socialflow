#!/bin/bash
# ============================================================
# YENMACH FLOW 1/3: AUTO POST FANPAGE
# Pattern A - 14 nodes
# Schedule 8h/12h/20h -> Read Sheet -> Filter empty STATUS ->
# Build Caption -> Gen Image (Nano Banana) -> Merge Binary ->
# Post FB photos -> Wait 5s -> Comment Link -> Update STATUS=Done
# ============================================================
set -e

# ============ LOAD .env ============
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

if [ ! -f "$REPO_DIR/.env" ]; then
  echo "❌ Không tìm thấy .env. Chạy 'bash setup.sh' trước hoặc copy .env.example sang .env và điền giá trị."
  exit 1
fi

set -a  # auto-export
source "$REPO_DIR/.env"
set +a

# Validate required vars
for var in N8N_API_KEY N8N_URL SHEET_ID FB_PAGE_ID FB_CRED_ID FB_CRED_NAME; do
  if [ -z "${!var}" ]; then
    echo "❌ Thiếu biến $var trong .env"
    exit 1
  fi
done

# Default values
SHEET_TAB="${SHEET_TAB_POST:-yenmach_post}"
GSHEET_CRED_ID="${GSHEET_CRED_ID:-SMQq58IbTapPdAQL}"
GSHEET_CRED_NAME="${GSHEET_CRED_NAME:-Google Sheets account}"
GEMINI_CRED_ID="${GEMINI_CRED_ID:-3SrH9R7H7UWcqbRA}"
GEMINI_CRED_NAME="${GEMINI_CRED_NAME:-Google Gemini(PaLM) Api account}"
CRON_SLOT_1="${CRON_SLOT_1:-0 8 * * *}"
CRON_SLOT_2="${CRON_SLOT_2:-0 12 * * *}"
CRON_SLOT_3="${CRON_SLOT_3:-0 20 * * *}"

# ============ STEP 1: Verify n8n API ============
echo "==> Step 1: Verify n8n API..."
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
  -H "X-N8N-API-KEY: $N8N_API_KEY" \
  "$N8N_URL/api/v1/workflows?limit=1")

if [ "$HTTP_CODE" != "200" ]; then
  echo "❌ n8n API fail (HTTP $HTTP_CODE). Check N8N_API_KEY."
  exit 1
fi
echo "✅ n8n API OK"

# ============ STEP 2: Build workflow JSON ============
echo "==> Step 2: Build workflow JSON..."

WORKFLOW_JSON=$(cat <<EOF
{
  "name": "Yenmach - Auto Post Fanpage",
  "nodes": [
    {
      "parameters": {},
      "id": "node-trigger-manual",
      "name": "Test Manual",
      "type": "n8n-nodes-base.manualTrigger",
      "typeVersion": 1,
      "position": [200, 200]
    },
    {
      "parameters": {
        "rule": {"interval": [{"field": "cronExpression", "expression": "0 8 * * *"}]}
      },
      "id": "node-trigger-8h",
      "name": "Schedule 8h",
      "type": "n8n-nodes-base.scheduleTrigger",
      "typeVersion": 1.2,
      "position": [200, 360]
    },
    {
      "parameters": {
        "rule": {"interval": [{"field": "cronExpression", "expression": "0 12 * * *"}]}
      },
      "id": "node-trigger-12h",
      "name": "Schedule 12h",
      "type": "n8n-nodes-base.scheduleTrigger",
      "typeVersion": 1.2,
      "position": [200, 480]
    },
    {
      "parameters": {
        "rule": {"interval": [{"field": "cronExpression", "expression": "0 20 * * *"}]}
      },
      "id": "node-trigger-20h",
      "name": "Schedule 20h",
      "type": "n8n-nodes-base.scheduleTrigger",
      "typeVersion": 1.2,
      "position": [200, 600]
    },
    {
      "parameters": {
        "documentId": {"__rl": true, "value": "$SHEET_ID", "mode": "id"},
        "sheetName": {"__rl": true, "value": "$SHEET_TAB", "mode": "name"},
        "options": {}
      },
      "id": "node-read-sheet",
      "name": "Read Sheet",
      "type": "n8n-nodes-base.googleSheets",
      "typeVersion": 4.5,
      "position": [440, 400],
      "credentials": {
        "googleSheetsOAuth2Api": {"id": "$GSHEET_CRED_ID", "name": "$GSHEET_CRED_NAME"}
      },
      "alwaysOutputData": true
    },
    {
      "parameters": {
        "jsCode": "const rows = \$input.all().map(i => i.json);\nconst pending = rows.filter(r => {\n  const status = (r.STATUS || '').toString().trim();\n  return status === '';\n});\nif (pending.length === 0) {\n  throw new Error('Không còn bài STATUS=empty trong sheet.');\n}\npending.sort((a, b) => parseInt(a.STT || 0) - parseInt(b.STT || 0));\nreturn [{ json: pending[0] }];"
      },
      "id": "node-filter-row",
      "name": "Filter Row",
      "type": "n8n-nodes-base.code",
      "typeVersion": 2,
      "position": [680, 400]
    },
    {
      "parameters": {
        "jsCode": "const row = \$input.first().json;\nconst caption = [\n  row.HOOK || '',\n  '',\n  row.BODY || '',\n  '',\n  row.CTA || '',\n  '',\n  row.HASHTAG || ''\n].join('\\\\n');\nconst imagePrompt = (row.IMAGE_PROMPT || '') + ', vertical 4:5 aspect ratio, high quality photography, soft warm tones';\nreturn [{\n  json: {\n    stt: row.STT,\n    caption: caption,\n    image_prompt: imagePrompt,\n    comment_link: row.COMMENT_LINK || ''\n  }\n}];"
      },
      "id": "node-build-caption",
      "name": "Build Caption",
      "type": "n8n-nodes-base.code",
      "typeVersion": 2,
      "position": [920, 400]
    },
    {
      "parameters": {
        "resource": "image",
        "operation": "generate",
        "modelId": {"__rl": true, "value": "models/gemini-2.5-flash-image", "mode": "list"},
        "prompt": "={{ \$json.image_prompt }}",
        "options": {}
      },
      "id": "node-gen-image",
      "name": "Gen Anh Gemini",
      "type": "@n8n/n8n-nodes-langchain.googleGemini",
      "typeVersion": 1,
      "position": [1160, 400],
      "credentials": {
        "googlePalmApi": {"id": "$GEMINI_CRED_ID", "name": "$GEMINI_CRED_NAME"}
      }
    },
    {
      "parameters": {
        "jsCode": "const captionData = \$('Build Caption').first().json;\nconst geminiItem = \$input.first();\nlet binaryData = {};\nif (geminiItem.binary) {\n  const keys = Object.keys(geminiItem.binary);\n  if (keys.length > 0) {\n    binaryData['data'] = geminiItem.binary[keys[0]];\n  }\n}\nreturn [{ json: captionData, binary: binaryData }];"
      },
      "id": "node-merge-binary",
      "name": "Merge Binary",
      "type": "n8n-nodes-base.code",
      "typeVersion": 2,
      "position": [1400, 400]
    },
    {
      "parameters": {
        "graphApiVersion": "v20.0",
        "node": "$FB_PAGE_ID",
        "edge": "photos",
        "options": {
          "queryParametersUi": {
            "parameter": [
              {"name": "caption", "value": "={{ \$json.caption }}"}
            ]
          }
        },
        "sendBinaryData": true,
        "binaryPropertyName": "data"
      },
      "id": "node-post-fb",
      "name": "Post FB",
      "type": "n8n-nodes-base.facebookGraphApi",
      "typeVersion": 1,
      "position": [1640, 400],
      "credentials": {
        "facebookGraphApi": {"id": "$FB_CRED_ID", "name": "$FB_CRED_NAME"}
      }
    },
    {
      "parameters": {"amount": 5},
      "id": "node-wait-5s",
      "name": "Wait 5s",
      "type": "n8n-nodes-base.wait",
      "typeVersion": 1.1,
      "position": [1880, 400],
      "webhookId": "yenmach-post-wait-5s"
    },
    {
      "parameters": {
        "graphApiVersion": "v20.0",
        "node": "={{ \$('Post FB').first().json.post_id || \$('Post FB').first().json.id }}",
        "edge": "comments",
        "options": {
          "queryParametersUi": {
            "parameter": [
              {"name": "message", "value": "={{ \$('Build Caption').first().json.comment_link }}"}
            ]
          }
        }
      },
      "id": "node-comment-link",
      "name": "Comment Link",
      "type": "n8n-nodes-base.facebookGraphApi",
      "typeVersion": 1,
      "position": [2120, 400],
      "credentials": {
        "facebookGraphApi": {"id": "$FB_CRED_ID", "name": "$FB_CRED_NAME"}
      }
    },
    {
      "parameters": {
        "operation": "update",
        "documentId": {"__rl": true, "value": "$SHEET_ID", "mode": "id"},
        "sheetName": {"__rl": true, "value": "$SHEET_TAB", "mode": "name"},
        "columns": {
          "mappingMode": "defineBelow",
          "value": {
            "STT": "={{ \$('Build Caption').first().json.stt }}",
            "STATUS": "Done",
            "FB_POST_URL": "=https://www.facebook.com/{{ \$('Post FB').first().json.post_id || \$('Post FB').first().json.id }}"
          },
          "matchingColumns": ["STT"],
          "schema": [
            {"id": "STT", "displayName": "STT", "type": "string", "canBeUsedToMatch": true},
            {"id": "STATUS", "displayName": "STATUS", "type": "string"},
            {"id": "FB_POST_URL", "displayName": "FB_POST_URL", "type": "string"}
          ]
        },
        "options": {}
      },
      "id": "node-update-status",
      "name": "Update STATUS Done",
      "type": "n8n-nodes-base.googleSheets",
      "typeVersion": 4.5,
      "position": [2360, 400],
      "credentials": {
        "googleSheetsOAuth2Api": {"id": "$GSHEET_CRED_ID", "name": "$GSHEET_CRED_NAME"}
      }
    }
  ],
  "connections": {
    "Test Manual": {"main": [[{"node": "Read Sheet", "type": "main", "index": 0}]]},
    "Schedule 8h": {"main": [[{"node": "Read Sheet", "type": "main", "index": 0}]]},
    "Schedule 12h": {"main": [[{"node": "Read Sheet", "type": "main", "index": 0}]]},
    "Schedule 20h": {"main": [[{"node": "Read Sheet", "type": "main", "index": 0}]]},
    "Read Sheet": {"main": [[{"node": "Filter Row", "type": "main", "index": 0}]]},
    "Filter Row": {"main": [[{"node": "Build Caption", "type": "main", "index": 0}]]},
    "Build Caption": {"main": [[{"node": "Gen Anh Gemini", "type": "main", "index": 0}]]},
    "Gen Anh Gemini": {"main": [[{"node": "Merge Binary", "type": "main", "index": 0}]]},
    "Merge Binary": {"main": [[{"node": "Post FB", "type": "main", "index": 0}]]},
    "Post FB": {"main": [[{"node": "Wait 5s", "type": "main", "index": 0}]]},
    "Wait 5s": {"main": [[{"node": "Comment Link", "type": "main", "index": 0}]]},
    "Comment Link": {"main": [[{"node": "Update STATUS Done", "type": "main", "index": 0}]]}
  },
  "settings": {"executionOrder": "v1"}
}
EOF
)

# ============ STEP 3: POST workflow ============
echo "==> Step 3: POST workflow..."

RESPONSE=$(curl -s -X POST "$N8N_URL/api/v1/workflows" \
  -H "X-N8N-API-KEY: $N8N_API_KEY" \
  -H "Content-Type: application/json" \
  -d "$WORKFLOW_JSON")

NEW_ID=$(echo "$RESPONSE" | python3 -c "import sys,json
try:
  d = json.load(sys.stdin)
  print(d.get('id', ''))
except:
  pass
")

if [ -z "$NEW_ID" ]; then
  echo "❌ Tạo workflow fail. Response:"
  echo "$RESPONSE" | python3 -m json.tool 2>/dev/null || echo "$RESPONSE"
  exit 1
fi

cat <<INFO

============================================================
✅ FLOW 1/3 DEPLOY OK: Auto Post Fanpage

Workflow: $N8N_URL/workflow/$NEW_ID

Bước tiếp:
1. Mở workflow → click "Test Manual" để test bài STT=1
2. Verify: bài lên FB, comment link OK, sheet STATUS=Done
3. Active workflow → tự chạy 8h/12h/20h hàng ngày
============================================================
INFO
