#!/usr/bin/env bash
# End-to-End Live Webhook Verification Suite
# Exercises 400 schema validation, 202 async audit + Gemini triage + HITL gate,
# 409 idempotency conflict, AI reply classification, and deterministic Cal.com sequence halt.
set -euo pipefail

BASE_URL="${N8N_BASE_URL:-https://n8n.juanignaciomorales.com}"

echo "=== 1. Workflow #1: Bad Input -> Expect HTTP 400 validation_error ==="
curl -sS -i -X POST "${BASE_URL}/webhook/smb-audit-outreach" \
  -H "Content-Type: application/json" \
  -d '{"businessName": "X", "websiteUrl": "not-a-url"}'

echo -e "\n\n=== 2. Workflow #1: Valid SMB Prospect -> Expect HTTP 202 + Gemini Triage + Telegram HITL ==="
curl -sS -i -X POST "${BASE_URL}/webhook/smb-audit-outreach" \
  -H "Content-Type: application/json" \
  -d '{
    "businessName": "BrightSmile Dental Care",
    "websiteUrl": "https://juanignaciomorales.com",
    "email": "dr.miller@brightsmile-dental-demo.com",
    "contactName": "Dr. Sarah Miller",
    "vertical": "Dental Clinic",
    "city": "Miami, FL",
    "requireHitlApproval": true
  }'

echo -e "\n\n=== 3. Workflow #1: Replay Exact Same Prospect -> Expect HTTP 409 conflict (Idempotency Guard) ==="
curl -sS -i -X POST "${BASE_URL}/webhook/smb-audit-outreach" \
  -H "Content-Type: application/json" \
  -d '{
    "businessName": "BrightSmile Dental Care",
    "websiteUrl": "https://juanignaciomorales.com",
    "email": "dr.miller@brightsmile-dental-demo.com"
  }'

echo -e "\n\n=== 4. Workflow #2: Inbound Prospect Email Reply -> Gemini Text Classifier + Sequence Halt ==="
curl -sS -i -X POST "${BASE_URL}/webhook/omnichannel-reply-calcom" \
  -H "Content-Type: application/json" \
  -d '{
    "eventType": "EMAIL_REPLY",
    "leadEmail": "dr.miller@brightsmile-dental-demo.com",
    "businessName": "BrightSmile Dental Care",
    "contactName": "Dr. Sarah Miller",
    "messageText": "Hi Juan, this looks super relevant for our front desk. Can we hop on a quick 15-min call Thursday afternoon?"
  }'

echo -e "\n\n=== 5. Workflow #2: Cal.com Booking Webhook -> Deterministic Sequence Halt + Hot-Lead Alert ==="
curl -sS -i -X POST "${BASE_URL}/webhook/omnichannel-reply-calcom" \
  -H "Content-Type: application/json" \
  -d '{
    "eventType": "CALCOM_BOOKING",
    "leadEmail": "dr.miller@brightsmile-dental-demo.com",
    "businessName": "BrightSmile Dental Care",
    "contactName": "Dr. Sarah Miller",
    "bookingStartTime": "2026-12-03T15:00:00-05:00"
  }'

echo -e "\n\n=== 6. Workflow #3: Omnichannel Voice Transcript -> Stock Check + BIGINT Quote + Supplier PO HITL ==="
curl -sS -i -X POST "${BASE_URL}/webhook/omnichannel-supply-chain-quote" \
  -H "Content-Type: application/json" \
  -d '{
    "orderRef": "ORD-RENO-2042",
    "channel": "VOICE_CALL",
    "customerName": "Mark Reynolds",
    "companyName": "Reynolds Custom Fencing LLC",
    "customerEmail": "mark@reynoldsfencing-demo.com",
    "messageText": "Hey, calling to order 40 of the 6ft Western Red Cedar fence panels delivered to our job site in Reno next week — do you have stock and what is our exact total?",
    "requireHitlApproval": true
  }'
