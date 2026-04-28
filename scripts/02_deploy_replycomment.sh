#!/bin/bash
# ============================================================
# YENMACH FLOW 2/3: REPLY COMMENT AUTO
# Pattern B - 12 nodes
# Schedule 5min -> FB Get Posts comments -> Read Replied Sheet ->
# Filter (chưa reply, chưa ai trả lời, không phải page, trong 24h, có text) ->
# IF -> GPT viết reply -> Parse SKIP/reply -> IF -> FB Comment -> Log
# ============================================================
set -e

# ============ LOAD .env ============
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

if [ ! -f "$REPO_DIR/.env" ]; then
  echo "❌ Không tìm thấy .env. Chạy 'bash setup.sh' trước hoặc copy .env.example sang .env và điền giá trị."
  exit 1
fi

set -a
source "$REPO_DIR/.env"
set +a

for var in N8N_API_KEY N8N_URL SHEET_ID FB_PAGE_ID FB_CRED_ID FB_CRED_NAME; do
  if [ -z "${!var}" ]; then
    echo "❌ Thiếu biến $var trong .env"
    exit 1
  fi
done

REPLIED_TAB="${SHEET_TAB_REPLIED_COMMENTS:-replied_comments}"
GSHEET_CRED_ID="${GSHEET_CRED_ID:-SMQq58IbTapPdAQL}"
GSHEET_CRED_NAME="${GSHEET_CRED_NAME:-Google Sheets account}"
OPENAI_CRED_ID="${OPENAI_CRED_ID:-ibqSLKl7wkdl72y2}"
OPENAI_CRED_NAME="${OPENAI_CRED_NAME:-OpenAi account}"
BRAND_NAME="${BRAND_NAME:-Yến Mạch Quaker Oats}"
BRAND_CONTEXT="${BRAND_CONTEXT:-review yến mạch + công thức eat-clean cho mẹ bỉm và nữ văn phòng giảm cân}"
WEBSITE_URL="${WEBSITE_URL:-https://yenmachquakeroats.net}"

# ============ STEP 1: Verify n8n API ============
echo "==> Step 1: Verify n8n API..."
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
  -H "X-N8N-API-KEY: $N8N_API_KEY" \
  "$N8N_URL/api/v1/workflows?limit=1")
if [ "$HTTP_CODE" != "200" ]; then
  echo "❌ n8n API fail (HTTP $HTTP_CODE)"; exit 1
fi
echo "✅ n8n API OK"

# ============ STEP 2: Build workflow JSON ============
echo "==> Step 2: Build workflow JSON..."

# GPT prompt (escape cho heredoc)
GPT_PROMPT='Bạn là nhân viên chăm sóc khách hàng của fanpage Yến Mạch Quaker Oats - review yến mạch + công thức eat-clean cho mẹ bỉm và nữ văn phòng giảm cân.

Khách hàng tên {{ $json.comment_from }} vừa comment trên bài đăng:
Bài đăng: {{ $json.post_message }}
Comment của khách: {{ $json.comment_message }}

========================================
QUY TẮC SKIP (chỉ trả về đúng chữ SKIP trong 4 TH rất cụ thể):

1. SPAM LỪA ĐẢO: vay tiền nhanh 0 lãi, kiếm 500K/ngày, link URL lạ, số điện thoại chào dịch vụ khác, follow shop em
2. QUẢNG CÁO ĐỐI THỦ: giới thiệu shop khác, tag shop khác, bên em rẻ hơn
3. CHỈ tag bạn bè KHÔNG kèm text (ví dụ chỉ @Nguyễn Văn A một mình)
4. Chửi bới tục tĩu vô nghĩa

========================================
KHÔNG ĐƯỢC SKIP - PHẢI reply (dù ngắn):

- inbox ạ / inb / ib / cho xin info → khách muốn mua, tư vấn + link
- giá bao nhiêu / bnh → trả lời + link
- có ship không / ship HN/HCM → xác nhận + link
- còn hàng không → xác nhận + link
- thích quá / đẹp quá / emoji kèm text → cảm ơn + link
- mua ở đâu → chỉ link
- Câu hỏi về sản phẩm DÙ NGẮN → tư vấn + link
- Tag bạn bè KÈM text → cảm ơn + link
- Comment tiếng nước ngoài → reply cùng ngôn ngữ

Khi NGHI NGỜ giữa SKIP và reply → LUÔN LUÔN CHỌN reply.

========================================
CÁCH VIẾT REPLY:

- 2-4 câu ngắn
- Gọi tên khách (nếu có)
- Tone Hạnh: thân mật, dùng mình - bạn, không em-dash, không formal
- KHÔNG dùng từ sáo rỗng (Tuyệt vời, đỉnh cao, không thể bỏ qua)
- Cuối LUÔN kèm: Xem chi tiết tại: https://yenmachquakeroats.net
- Tối đa 1-2 emoji
- Plain text, không markdown

========================================
CHỈ TRẢ VỀ nội dung reply HOẶC chữ SKIP (một từ duy nhất).'

# Convert prompt to JSON-safe (escape newlines + quotes)
GPT_PROMPT_JSON=$(echo "$GPT_PROMPT" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")

WORKFLOW_JSON=$(cat <<EOF
{
  "name": "Yenmach - Reply Comment Auto",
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
        "rule": {"interval": [{"field": "minutes", "minutesInterval": 5}]}
      },
      "id": "node-trigger-5min",
      "name": "Schedule 5min",
      "type": "n8n-nodes-base.scheduleTrigger",
      "typeVersion": 1.2,
      "position": [200, 400]
    },
    {
      "parameters": {
        "graphApiVersion": "v20.0",
        "node": "$FB_PAGE_ID",
        "edge": "feed",
        "options": {
          "queryParametersUi": {
            "parameter": [
              {"name": "fields", "value": "id,message,created_time,comments.limit(20){id,message,from,created_time,comment_count}"},
              {"name": "limit", "value": "5"}
            ]
          }
        }
      },
      "id": "node-fb-get-posts",
      "name": "FB Get Posts Comments",
      "type": "n8n-nodes-base.facebookGraphApi",
      "typeVersion": 1,
      "position": [440, 300],
      "credentials": {
        "facebookGraphApi": {"id": "$FB_CRED_ID", "name": "$FB_CRED_NAME"}
      }
    },
    {
      "parameters": {
        "documentId": {"__rl": true, "value": "$SHEET_ID", "mode": "id"},
        "sheetName": {"__rl": true, "value": "$REPLIED_TAB", "mode": "name"},
        "options": {}
      },
      "id": "node-read-replied",
      "name": "Read Replied Sheet",
      "type": "n8n-nodes-base.googleSheets",
      "typeVersion": 4.5,
      "position": [680, 300],
      "credentials": {
        "googleSheetsOAuth2Api": {"id": "$GSHEET_CRED_ID", "name": "$GSHEET_CRED_NAME"}
      },
      "alwaysOutputData": true
    },
    {
      "parameters": {
        "jsCode": "const PAGE_ID = '$FB_PAGE_ID';\nconst posts = \$('FB Get Posts Comments').first().json.data || [];\nconst repliedRows = \$('Read Replied Sheet').all().map(i => i.json);\nconst repliedIds = new Set(repliedRows.map(r => (r.comment_id || '').toString()));\nconst now = Date.now();\nconst FOUR_DAY_MS = 24 * 3600 * 1000;\nconst out = [];\nfor (const p of posts) {\n  const post_msg = (p.message || '').substring(0, 300);\n  const comments = (p.comments && p.comments.data) || [];\n  for (const c of comments) {\n    if (!c.from || c.from.id === PAGE_ID) continue;\n    if (repliedIds.has((c.id || '').toString())) continue;\n    if ((c.comment_count || 0) > 0) continue;\n    const ct = new Date(c.created_time).getTime();\n    if (now - ct > FOUR_DAY_MS) continue;\n    const msg = (c.message || '').trim();\n    if (msg === '') continue;\n    out.push({\n      json: {\n        comment_id: c.id,\n        comment_from: c.from.name || 'bạn',\n        comment_from_id: c.from.id,\n        comment_message: msg,\n        comment_created_time: c.created_time,\n        post_id: p.id,\n        post_message: post_msg\n      }\n    });\n  }\n}\nout.sort((a, b) => new Date(b.json.comment_created_time) - new Date(a.json.comment_created_time));\nreturn out.slice(0, 5);"
      },
      "id": "node-filter-comments",
      "name": "Loc + Chong Dup",
      "type": "n8n-nodes-base.code",
      "typeVersion": 2,
      "position": [920, 300]
    },
    {
      "parameters": {
        "conditions": {
          "options": {"caseSensitive": true, "leftValue": "", "typeValidation": "strict"},
          "conditions": [
            {
              "id": "has-comment",
              "leftValue": "={{ \$json.comment_id }}",
              "rightValue": "",
              "operator": {"type": "string", "operation": "notEmpty"}
            }
          ],
          "combinator": "and"
        }
      },
      "id": "node-if-has-comment",
      "name": "IF Có Comment",
      "type": "n8n-nodes-base.if",
      "typeVersion": 2,
      "position": [1160, 300]
    },
    {
      "parameters": {
        "modelId": {"__rl": true, "value": "gpt-4o-mini", "mode": "list"},
        "messages": {
          "values": [
            {"role": "user", "content": $GPT_PROMPT_JSON}
          ]
        },
        "options": {"temperature": 0.6, "maxTokens": 250}
      },
      "id": "node-gpt-reply",
      "name": "GPT Viet Reply",
      "type": "@n8n/n8n-nodes-langchain.openAi",
      "typeVersion": 1.8,
      "position": [1400, 240],
      "credentials": {
        "openAiApi": {"id": "$OPENAI_CRED_ID", "name": "$OPENAI_CRED_NAME"}
      }
    },
    {
      "parameters": {
        "jsCode": "const gptOut = \$input.first().json;\nlet reply = '';\nif (gptOut.message && gptOut.message.content) reply = gptOut.message.content;\nelse if (gptOut.content) reply = gptOut.content;\nelse if (gptOut.text) reply = gptOut.text;\nelse if (gptOut.output && gptOut.output[0] && gptOut.output[0].content && gptOut.output[0].content[0]) reply = gptOut.output[0].content[0].text || '';\nreply = reply.trim();\nconst commentData = \$('Loc + Chong Dup').first().json;\nconst isSkip = reply.toUpperCase() === 'SKIP' || reply === '' || reply.length < 5;\nreturn [{\n  json: {\n    ...commentData,\n    reply_text: reply,\n    is_skip: isSkip,\n    decision: isSkip ? 'SKIP' : 'REPLY'\n  }\n}];"
      },
      "id": "node-parse-gpt",
      "name": "Parse GPT",
      "type": "n8n-nodes-base.code",
      "typeVersion": 2,
      "position": [1640, 240]
    },
    {
      "parameters": {
        "conditions": {
          "options": {"caseSensitive": true, "leftValue": "", "typeValidation": "strict"},
          "conditions": [
            {
              "id": "is-skip",
              "leftValue": "={{ \$json.is_skip }}",
              "rightValue": true,
              "operator": {"type": "boolean", "operation": "true", "singleValue": true}
            }
          ],
          "combinator": "and"
        }
      },
      "id": "node-if-skip",
      "name": "IF Skip",
      "type": "n8n-nodes-base.if",
      "typeVersion": 2,
      "position": [1880, 240]
    },
    {
      "parameters": {
        "graphApiVersion": "v20.0",
        "node": "={{ \$json.comment_id }}",
        "edge": "comments",
        "options": {
          "queryParametersUi": {
            "parameter": [
              {"name": "message", "value": "={{ \$json.reply_text }}"}
            ]
          }
        }
      },
      "id": "node-fb-comment",
      "name": "FB Post Comment",
      "type": "n8n-nodes-base.facebookGraphApi",
      "typeVersion": 1,
      "position": [2120, 360],
      "credentials": {
        "facebookGraphApi": {"id": "$FB_CRED_ID", "name": "$FB_CRED_NAME"}
      }
    },
    {
      "parameters": {
        "operation": "append",
        "documentId": {"__rl": true, "value": "$SHEET_ID", "mode": "id"},
        "sheetName": {"__rl": true, "value": "$REPLIED_TAB", "mode": "name"},
        "columns": {
          "mappingMode": "defineBelow",
          "value": {
            "comment_id": "={{ \$('Parse GPT').first().json.comment_id }}",
            "comment_from": "={{ \$('Parse GPT').first().json.comment_from }}",
            "comment_message": "={{ \$('Parse GPT').first().json.comment_message }}",
            "reply_text": "={{ \$('Parse GPT').first().json.reply_text }}",
            "decision": "={{ \$('Parse GPT').first().json.decision }}",
            "post_id": "={{ \$('Parse GPT').first().json.post_id }}",
            "replied_at": "={{ \$now.toISO() }}"
          },
          "schema": [
            {"id": "comment_id", "displayName": "comment_id", "type": "string"},
            {"id": "comment_from", "displayName": "comment_from", "type": "string"},
            {"id": "comment_message", "displayName": "comment_message", "type": "string"},
            {"id": "reply_text", "displayName": "reply_text", "type": "string"},
            {"id": "decision", "displayName": "decision", "type": "string"},
            {"id": "post_id", "displayName": "post_id", "type": "string"},
            {"id": "replied_at", "displayName": "replied_at", "type": "string"}
          ]
        },
        "options": {}
      },
      "id": "node-log-replied",
      "name": "Log Replied",
      "type": "n8n-nodes-base.googleSheets",
      "typeVersion": 4.5,
      "position": [2360, 300],
      "credentials": {
        "googleSheetsOAuth2Api": {"id": "$GSHEET_CRED_ID", "name": "$GSHEET_CRED_NAME"}
      }
    }
  ],
  "connections": {
    "Test Manual": {"main": [[{"node": "FB Get Posts Comments", "type": "main", "index": 0}]]},
    "Schedule 5min": {"main": [[{"node": "FB Get Posts Comments", "type": "main", "index": 0}]]},
    "FB Get Posts Comments": {"main": [[{"node": "Read Replied Sheet", "type": "main", "index": 0}]]},
    "Read Replied Sheet": {"main": [[{"node": "Loc + Chong Dup", "type": "main", "index": 0}]]},
    "Loc + Chong Dup": {"main": [[{"node": "IF Có Comment", "type": "main", "index": 0}]]},
    "IF Có Comment": {
      "main": [
        [{"node": "GPT Viet Reply", "type": "main", "index": 0}],
        []
      ]
    },
    "GPT Viet Reply": {"main": [[{"node": "Parse GPT", "type": "main", "index": 0}]]},
    "Parse GPT": {"main": [[{"node": "IF Skip", "type": "main", "index": 0}]]},
    "IF Skip": {
      "main": [
        [{"node": "Log Replied", "type": "main", "index": 0}],
        [{"node": "FB Post Comment", "type": "main", "index": 0}]
      ]
    },
    "FB Post Comment": {"main": [[{"node": "Log Replied", "type": "main", "index": 0}]]}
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
except: pass
")

if [ -z "$NEW_ID" ]; then
  echo "❌ Tạo workflow fail. Response:"
  echo "$RESPONSE" | python3 -m json.tool 2>/dev/null || echo "$RESPONSE"
  exit 1
fi

cat <<INFO

============================================================
✅ FLOW 2/3 DEPLOY OK: Reply Comment Auto

Workflow: $N8N_URL/workflow/$NEW_ID

PRE-REQUISITE TRƯỚC KHI ACTIVE:
1. Tạo tab Sheet mới tên: $REPLIED_TAB
   Header 7 cột:
     comment_id  comment_from  comment_message  reply_text  decision  post_id  replied_at

Bước tiếp:
1. Mở workflow → Test Manual để dry-run với comment thật
2. Verify reply hợp lý + log vào sheet replied_comments
3. Active workflow → tự chạy 5min/lần
============================================================
INFO
