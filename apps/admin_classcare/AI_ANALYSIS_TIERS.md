## AI Analysis Tier System - Enhancement Guide

### Overview
This document describes the multi-tier scoring system for the AI analysis feature that helps classify and prioritize reports with greater nuance and understanding.

### Tier Levels

The AI analysis now recognizes and processes the following tier levels for report classification:

#### Tier 1: CRITICAL 
- **Score Range**: 4.5 - 5.0
- **Indicators**: Immediate threat, safety risk, illegal activity
- **Action**: Auto-close (if severe) or escalate
- **Context**: Serious violation patterns detected

#### Tier 2: HIGH
- **Score Range**: 3.5 - 4.4
- **Indicators**: Significant policy violation, requires intervention
- **Action**: In Review status, admin notification
- **Context**: Clear violation with supporting evidence

### Expanded Thai Coverage

The scoring fallback now recognizes more Thai-language scenarios so severe cases are less likely to be under-scored:

- เพศ/อนาจาร: อนาจาร, ลามก, ล่อแหลม, เปลือย, นู้ด, คลิปโป๊, รูปโป๊, โชว์ของลับ, แต๊ะอั๋ง, ล่วงละเมิดทางเพศ
- ความรุนแรงทางกาย: ทำร้ายร่างกาย, ชกต่อย, ตบตี, ใช้กำลัง, มีด, ปืน, ยิง, แทง, ข่มขืน
- ยาเสพติด/อาวุธ: ยาเสพติด, เสพยา, ค้ายา, ยาบ้า, ไอซ์, เฮโรอีน, โคเคน, พกอาวุธ, พกมีด, พกปืน, ระเบิด
- การกลั่นแกล้ง/คุกคาม: กลั่นแกล้ง, บูลลี่, คุกคาม, ข่มขู่, แอบถ่าย, สะกดรอย

#### Tier 3: MEDIUM
- **Score Range**: 2.0 - 3.4
- **Indicators**: Potential policy issue, needs review
- **Action**: Submitted status, queue for review
- **Context**: Ambiguous or partial violation signals

#### Tier 4: LOW
- **Score Range**: 0.5 - 1.9
- **Indicators**: Minor issue, likely legitimate
- **Action**: Monitor or dismiss
- **Context**: Spam probability or unclear reports

### Reason Categories

When submitting for AI analysis, include reason context from:
- `Other` - General/unspecified reason
- Custom admin-defined reasons based on policy violations

### Enhanced Context Sent to AI

When requesting re-analysis, the following context is now provided:
```json
{
  "description": "Report text",
  "location": "Report location",
  "category": "Report category",
  "urgency_level": "in-review/resolved/closed/submitted",
  "previous_decision": "Current status",
  "additional_context": {
    "reason": "Classification reason",
    "comments_count": "Number of admin notes",
    "flagged": "Whether already flagged",
    "current_score": "Previous urgency score"
  }
}
```

### UI Improvements

1. **Re-analyze Button**: 
   - Now has high-contrast red color with white text
   - Clearly visible and accessible
   - Shows loading spinner during analysis

2. **Urgency Score Display**:
   - Compact display with 3px progress bar (down from 6px)
   - Shows score as X.X/5 format
   - Color-coded background matching tier level
   - Takes up less vertical space

### Multi-Tier Analysis Features

The system now supports:
- Multi-level reasoning for complex cases
- Contextual history consideration
- Pattern recognition across multiple reasons
- Escalation logic based on tier thresholds

### Integration Notes

- UI sends enhanced context with each re-analysis request
- Backend can now use tier information for better decision-making
- Admin can see which tier level each report belongs to
- Scores help with case prioritization and workload distribution
