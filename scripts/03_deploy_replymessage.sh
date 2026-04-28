#!/bin/bash
# ============================================================
# YENMACH FLOW 3/3: REPLY MESSAGE AUTO (FB Messenger)
# Pattern C - 13 nodes
# Schedule 3min -> FB Get Conversations -> Read Replied Sheet ->
# Filter (chưa reply, không phải page gửi, có text, sort newest, max 5) ->
# IF -> GPT classify intent + viết reply -> Parse SKIP/reply ->
# IF -> FB Send Message -> Log Replied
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

REPLIED_MSG_TAB="${SHEET_TAB_REPLIED_MESSAGES:-replied_messages}"
GSHEET_CRED_ID="${GSHEET_CRED_ID:-SMQq58IbTapPdAQL}"
GSHEET_CRED_NAME="${GSHEET_CRED_NAME:-Google Sheets account}"
OPENAI_CRED_ID="${OPENAI_CRED_ID:-ibqSLKl7wkdl72y2}"
OPENAI_CRED_NAME="${OPENAI_CRED_NAME:-OpenAi account}"

# ============ STEP 1: Verify n8n API ============
echo "==> Step 1: Verify n8n API..."
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
  -H "X-N8N-API-KEY: $N8N_API_KEY" \
  "$N8N_URL/api/v1/workflows?limit=1")
if [ "$HTTP_CODE" != "200" ]; then
  echo "❌ n8n API fail (HTTP $HTTP_CODE)"; exit 1
fi
echo "✅ n8n API OK"

# ============ STEP 2: GPT Prompt cho Inbox ============
echo "==> Step 2: Build workflow JSON..."

GPT_PROMPT='Bạn là nhân viên CSKH inbox của fanpage Yến Mạch Quaker Oats - chuyên review yến mạch + công thức eat-clean cho mẹ bỉm và nữ văn phòng.

Khách inbox tên {{ $json.user_name }} vừa nhắn:
{{ $json.message_text }}

Lịch sử 3 tin gần nhất (nếu có):
{{ $json.history }}

========================================
PRODUCT CATALOG NHANH (chỉ dùng khi khách hỏi):

1. Yến mạch uni nhập Úc 500g - 59.000đ - top seller, 200k+ đã bán
2. DK Harvest Úc 500g - 59.000đ - có CO/CQ, ngon dai
3. DK Harvest combo 3kg - 159.000đ - tiết kiệm cho ăn lâu dài
4. Hafer Flocken Đức 500g - 21.500đ - rẻ nhất phân khúc Mall, hạt mỏng dễ ăn
5. Calbee granola Nhật 600g - 127.500đ - mix yến mạch trái cây hạt
6. Quaker hộp 1kg chính hãng - khoảng 200-250k tuỳ sale

Tất cả đều bán trên Shopee Mall, đảm bảo chính hãng.
Website chi tiết: https://yenmachquakeroats.net

========================================
QUY TẮC SKIP (chỉ trả về SKIP cho 3 TH):

1. SPAM rõ rệt: link lạ, vay tiền, làm việc tại nhà 500k/ngày, follow shop khác
2. Chửi bới tục tĩu vô nghĩa, không phải khách thật
3. Tin nhắn rỗng (sticker đơn không text, like emoji đơn)

========================================
KHÔNG SKIP - PHẢI reply:

- Hỏi giá, ship, có hàng, mua ở đâu → trả lời + link Shopee phù hợp
- Hỏi loại nào tốt cho mẹ bỉm / giảm cân / cho bé → tư vấn 1-2 SP cụ thể từ catalog
- Xin công thức ăn yến mạch → hướng dẫn ngắn + link bài chi tiết
- Hỏi yến mạch có giảm cân không → khẳng định + dẫn link bài calculator
- Comment cảm ơn / khen → cảm ơn lại + invite ghé web
- Hỏi câu khó cần con người → "mình ghi nhận, sẽ có tư vấn viên trả lời sớm" (ESCALATE)
- Tiếng nước ngoài → reply cùng ngôn ngữ

Khi NGHI NGỜ giữa SKIP và reply → CHỌN reply.

========================================
CÁCH VIẾT:

- 2-5 câu, ngắn gọn, thân mật
- Tone Hạnh: dùng mình - bạn, không em-dash, không formal
- KHÔNG dùng từ sáo rỗng (Tuyệt vời, đỉnh cao, không thể bỏ qua)
- Khi tư vấn SP cụ thể → kèm tên SP + giá + 1 dòng lý do hợp khách
- Cuối tin LUÔN kèm: Xem thêm tại: https://yenmachquakeroats.net
- Tối đa 1-2 emoji
- Plain text, không markdown

========================================
CHỈ TRẢ VỀ nội dung tin nhắn HOẶC chữ SKIP (một từ duy nhất).'

GPT_PROMPT_JSON=$(echo "$GPT_PROMPT" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")

WORKFLOW_JSON=$(cat <<EOF
{
  "name": "Yenmach - Reply Message Auto",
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
        "rule": {"interval": [{"field": "minutes", "minutesInterval": 3}]}
      },
      "id": "node-trigger-3min",
      "name": "Schedule 3min",
      "type": "n8n-nodes-base.scheduleTrigger",
      "typeVersion": 1.2,
      "position": [200, 400]
    },
    {
      "parameters": {
        "graphApiVersion": "v20.0",
        "node": "$FB_PAGE_ID",
        "edge": "conversations",
        "options": {
          "queryParametersUi": {
            "parameter": [
              {"name": "fields", "value": "id,updated_time,participants,messages.limit(5){id,from,to,message,created_time}"},
              {"name": "limit", "value": "10"}
            ]
          }
        }
      },
      "id": "node-fb-get-conv",
      "name": "FB Get Conversations",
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
        "sheetName": {"__rl": true, "value": "$REPLIED_MSG_TAB", "mode": "name"},
        "options": {}
      },
      "id": "node-read-replied",
      "name": "Read Replied Msg Sheet",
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
        "jsCode": "const PAGE_ID = '$FB_PAGE_ID';\nconst conversations = \$('FB Get Conversations').first().json.data || [];\nconst repliedRows = \$('Read Replied Msg Sheet').all().map(i => i.json);\nconst repliedIds = new Set(repliedRows.map(r => (r.message_id || '').toString()));\nconst repliedUserRecent = {};\nconst now = Date.now();\nconst FIVE_MIN = 5 * 60 * 1000;\nfor (const r of repliedRows) {\n  if (!r.user_id || !r.replied_at) continue;\n  const t = new Date(r.replied_at).getTime();\n  if (now - t < FIVE_MIN) {\n    repliedUserRecent[r.user_id] = true;\n  }\n}\nconst out = [];\nfor (const conv of conversations) {\n  const messages = (conv.messages && conv.messages.data) || [];\n  if (messages.length === 0) continue;\n  // messages sorted desc by FB API, lấy tin newest\n  const latest = messages[0];\n  if (!latest.from || latest.from.id === PAGE_ID) continue;\n  if (repliedIds.has((latest.id || '').toString())) continue;\n  if (repliedUserRecent[latest.from.id]) continue;\n  const msg = (latest.message || '').trim();\n  if (msg === '') continue;\n  // Build history từ 3 tin trước (skip tin newest)\n  const historyMsgs = messages.slice(1, 4).reverse();\n  const history = historyMsgs.map(m => {\n    const who = (m.from && m.from.id === PAGE_ID) ? 'Page' : 'Khach';\n    return who + ': ' + (m.message || '').substring(0, 100);\n  }).join(' | ') || '(không có)';\n  out.push({\n    json: {\n      message_id: latest.id,\n      conversation_id: conv.id,\n      user_id: latest.from.id,\n      user_name: latest.from.name || 'bạn',\n      message_text: msg,\n      message_created_time: latest.created_time,\n      history: history\n    }\n  });\n}\nout.sort((a, b) => new Date(b.json.message_created_time) - new Date(a.json.message_created_time));\nreturn out.slice(0, 5);"
      },
      "id": "node-filter-msg",
      "name": "Loc Tin + Chong Dup",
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
              "id": "has-msg",
              "leftValue": "={{ \$json.message_id }}",
              "rightValue": "",
              "operator": {"type": "string", "operation": "notEmpty"}
            }
          ],
          "combinator": "and"
        }
      },
      "id": "node-if-has-msg",
      "name": "IF Có Tin",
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
        "options": {"temperature": 0.6, "maxTokens": 350}
      },
      "id": "node-gpt-reply",
      "name": "GPT Viet Reply Inbox",
      "type": "@n8n/n8n-nodes-langchain.openAi",
      "typeVersion": 1.8,
      "position": [1400, 240],
      "credentials": {
        "openAiApi": {"id": "$OPENAI_CRED_ID", "name": "$OPENAI_CRED_NAME"}
      }
    },
    {
      "parameters": {
        "jsCode": "const gptOut = \$input.first().json;\nlet reply = '';\nif (gptOut.message && gptOut.message.content) reply = gptOut.message.content;\nelse if (gptOut.content) reply = gptOut.content;\nelse if (gptOut.text) reply = gptOut.text;\nelse if (gptOut.output && gptOut.output[0] && gptOut.output[0].content && gptOut.output[0].content[0]) reply = gptOut.output[0].content[0].text || '';\nreply = reply.trim();\nconst msgData = \$('Loc Tin + Chong Dup').first().json;\nconst isSkip = reply.toUpperCase() === 'SKIP' || reply === '' || reply.length < 5;\nreturn [{\n  json: {\n    ...msgData,\n    reply_text: reply,\n    is_skip: isSkip,\n    decision: isSkip ? 'SKIP' : 'REPLY'\n  }\n}];"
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
        "node": "$FB_PAGE_ID",
        "edge": "messages",
        "options": {
          "queryParametersUi": {
            "parameter": [
              {"name": "recipient", "value": "={\"id\":\"{{ \$json.user_id }}\"}"},
              {"name": "message", "value": "={\"text\":{{ JSON.stringify(\$json.reply_text) }}}"},
              {"name": "messaging_type", "value": "RESPONSE"}
            ]
          }
        },
        "httpMethod": "POST"
      },
      "id": "node-fb-send-msg",
      "name": "FB Send Message",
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
        "sheetName": {"__rl": true, "value": "$REPLIED_MSG_TAB", "mode": "name"},
        "columns": {
          "mappingMode": "defineBelow",
          "value": {
            "message_id": "={{ \$('Parse GPT').first().json.message_id }}",
            "user_id": "={{ \$('Parse GPT').first().json.user_id }}",
            "user_name": "={{ \$('Parse GPT').first().json.user_name }}",
            "message_text": "={{ \$('Parse GPT').first().json.message_text }}",
            "reply_text": "={{ \$('Parse GPT').first().json.reply_text }}",
            "decision": "={{ \$('Parse GPT').first().json.decision }}",
            "conversation_id": "={{ \$('Parse GPT').first().json.conversation_id }}",
            "replied_at": "={{ \$now.toISO() }}"
          },
          "schema": [
            {"id": "message_id", "displayName": "message_id", "type": "string"},
            {"id": "user_id", "displayName": "user_id", "type": "string"},
            {"id": "user_name", "displayName": "user_name", "type": "string"},
            {"id": "message_text", "displayName": "message_text", "type": "string"},
            {"id": "reply_text", "displayName": "reply_text", "type": "string"},
            {"id": "decision", "displayName": "decision", "type": "string"},
            {"id": "conversation_id", "displayName": "conversation_id", "type": "string"},
            {"id": "replied_at", "displayName": "replied_at", "type": "string"}
          ]
        },
        "options": {}
      },
      "id": "node-log-replied",
      "name": "Log Replied Msg",
      "type": "n8n-nodes-base.googleSheets",
      "typeVersion": 4.5,
      "position": [2360, 300],
      "credentials": {
        "googleSheetsOAuth2Api": {"id": "$GSHEET_CRED_ID", "name": "$GSHEET_CRED_NAME"}
      }
    }
  ],
  "connections": {
    "Test Manual": {"main": [[{"node": "FB Get Conversations", "type": "main", "index": 0}]]},
    "Schedule 3min": {"main": [[{"node": "FB Get Conversations", "type": "main", "index": 0}]]},
    "FB Get Conversations": {"main": [[{"node": "Read Replied Msg Sheet", "type": "main", "index": 0}]]},
    "Read Replied Msg Sheet": {"main": [[{"node": "Loc Tin + Chong Dup", "type": "main", "index": 0}]]},
    "Loc Tin + Chong Dup": {"main": [[{"node": "IF Có Tin", "type": "main", "index": 0}]]},
    "IF Có Tin": {
      "main": [
        [{"node": "GPT Viet Reply Inbox", "type": "main", "index": 0}],
        []
      ]
    },
    "GPT Viet Reply Inbox": {"main": [[{"node": "Parse GPT", "type": "main", "index": 0}]]},
    "Parse GPT": {"main": [[{"node": "IF Skip", "type": "main", "index": 0}]]},
    "IF Skip": {
      "main": [
        [{"node": "Log Replied Msg", "type": "main", "index": 0}],
        [{"node": "FB Send Message", "type": "main", "index": 0}]
      ]
    },
    "FB Send Message": {"main": [[{"node": "Log Replied Msg", "type": "main", "index": 0}]]}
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
✅ FLOW 3/3 DEPLOY OK: Reply Message Auto

Workflow: $N8N_URL/workflow/$NEW_ID

PRE-REQUISITE TRƯỚC KHI ACTIVE:
1. Tạo tab Sheet mới tên: $REPLIED_MSG_TAB
   Header 8 cột:
     message_id  user_id  user_name  message_text  reply_text  decision  conversation_id  replied_at

2. FB Page Permission cần có scope: pages_messaging + pages_messaging_subscriptions
   (Nếu credential FB chưa có scope này, paste lại token với scope đầy đủ)

Bước tiếp:
1. Mở workflow → Test Manual để dry-run với inbox thật
2. Verify reply hợp lý + log vào sheet replied_messages
3. Active workflow → tự chạy 3min/lần

ANTI-SPAM ĐÃ BUILT:
- 1 reply/user/5min (chống reply liên tục cho cùng 1 user)
- Skip tin của Page tự gửi (không tự reply chính mình)
- Skip tin trùng message_id đã reply
============================================================
INFO
