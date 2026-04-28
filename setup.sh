#!/bin/bash
# ============================================================
# YENMACH N8N - SETUP WIZARD
# Chạy: bash setup.sh
# ============================================================
set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${GREEN}╔════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║  Yenmach n8n Automation - Setup Wizard                     ║${NC}"
echo -e "${GREEN}╚════════════════════════════════════════════════════════════╝${NC}"
echo ""

# ============ Step 1: Check prerequisites ============
echo -e "${YELLOW}[1/4] Check prerequisites...${NC}"

command -v bash >/dev/null 2>&1 || { echo -e "${RED}❌ bash chưa cài${NC}"; exit 1; }
command -v curl >/dev/null 2>&1 || { echo -e "${RED}❌ curl chưa cài${NC}"; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo -e "${RED}❌ python3 chưa cài${NC}"; exit 1; }

echo -e "${GREEN}✅ bash, curl, python3 OK${NC}"
echo ""

# ============ Step 2: Setup .env ============
echo -e "${YELLOW}[2/4] Setup file .env...${NC}"

if [ -f ".env" ]; then
  echo -e "${YELLOW}⚠️  File .env đã tồn tại. Skip step này.${NC}"
else
  cp .env.example .env
  echo -e "${GREEN}✅ Tạo .env từ .env.example${NC}"
  echo ""
  echo -e "${YELLOW}>>> Mở file .env và điền các giá trị sau:${NC}"
  echo "    - N8N_API_KEY (lấy từ n8n Settings → API)"
  echo "    - SHEET_ID (lấy từ URL sheet)"
  echo "    - FB_PAGE_ID (lấy từ Page → About → Page transparency)"
  echo "    - FB_CRED_ID (tạo credential FB Graph API trong n8n trước, copy ID)"
  echo "    - FB_CRED_NAME (tên credential, mặc định 'Yenmach')"
  echo ""
  echo -e "${YELLOW}    Sau khi điền xong, chạy lại: bash setup.sh${NC}"
  exit 0
fi
echo ""

# ============ Step 3: Validate .env ============
echo -e "${YELLOW}[3/4] Validate .env...${NC}"

source .env

REQUIRED_VARS=("N8N_API_KEY" "SHEET_ID" "FB_PAGE_ID" "FB_CRED_ID")
MISSING=0
for var in "${REQUIRED_VARS[@]}"; do
  if [ -z "${!var}" ]; then
    echo -e "${RED}❌ Thiếu: $var${NC}"
    MISSING=1
  fi
done

if [ "$MISSING" -eq 1 ]; then
  echo -e "${RED}>>> Mở .env điền đủ các biến trên rồi chạy lại bash setup.sh${NC}"
  exit 1
fi

echo -e "${GREEN}✅ .env có đủ biến bắt buộc${NC}"

# Test n8n API
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
  -H "X-N8N-API-KEY: $N8N_API_KEY" \
  "$N8N_URL/api/v1/workflows?limit=1" 2>/dev/null || echo "000")

if [ "$HTTP_CODE" != "200" ]; then
  echo -e "${RED}❌ N8N API fail (HTTP $HTTP_CODE). Check N8N_URL và N8N_API_KEY trong .env${NC}"
  exit 1
fi
echo -e "${GREEN}✅ n8n API OK${NC}"
echo ""

# ============ Step 4: Build & deploy menu ============
echo -e "${YELLOW}[4/4] Chọn action:${NC}"
echo "  1) Import TSV vào Google Sheet (manual instruction)"
echo "  2) Deploy workflow Auto Post"
echo "  3) Deploy workflow Reply Comment"
echo "  4) Deploy workflow Reply Message"
echo "  5) Deploy TẤT CẢ 3 workflow"
echo "  q) Thoát"
echo ""
read -p "Chọn (1-5/q): " choice

case "$choice" in
  1)
    echo ""
    echo -e "${GREEN}>>> Hướng dẫn import TSV vào Google Sheet:${NC}"
    echo "1. Mở sheet: https://docs.google.com/spreadsheets/d/$SHEET_ID/edit"
    echo "2. Tạo tab tên: $SHEET_TAB_POST (nếu chưa có)"
    echo "3. Copy file content/yenmach_90posts.tsv"
    echo "4. Vào sheet, click cell A1, paste"
    echo "5. Sheets sẽ tự split theo tab"
    echo ""
    echo -e "${YELLOW}>>> Tạo thêm 2 tab trống trước khi deploy file 2 + file 3:${NC}"
    echo "   - Tab '$SHEET_TAB_REPLIED_COMMENTS': header 7 cột"
    echo "     comment_id  comment_from  comment_message  reply_text  decision  post_id  replied_at"
    echo "   - Tab '$SHEET_TAB_REPLIED_MESSAGES': header 8 cột"
    echo "     message_id  user_id  user_name  message_text  reply_text  decision  conversation_id  replied_at"
    ;;
  2)
    bash scripts/01_deploy_autopost.sh
    ;;
  3)
    bash scripts/02_deploy_replycomment.sh
    ;;
  4)
    bash scripts/03_deploy_replymessage.sh
    ;;
  5)
    bash scripts/01_deploy_autopost.sh
    bash scripts/02_deploy_replycomment.sh
    bash scripts/03_deploy_replymessage.sh
    ;;
  q|Q)
    echo "Bye"
    exit 0
    ;;
  *)
    echo -e "${RED}Invalid choice${NC}"
    exit 1
    ;;
esac

echo ""
echo -e "${GREEN}✅ Done. Vào n8n bấm 'Active' workflow để chạy auto.${NC}"
