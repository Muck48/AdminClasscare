import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

function isMissingAdminActionColumnError(error: unknown) {
  const message = String(error).toLowerCase();
  return message.includes("admin_action") &&
    (message.includes("pgrst204") || message.includes("42703") || message.includes("column") || message.includes("could not find"));
}

async function callGeminiWithRetry(url: string, payload: unknown, maxAttempts = 3) {
  let lastResponse: Response | null = null;

  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    console.log(`[Gemini] Attempt ${attempt}/${maxAttempts} - sending request`);
    const response = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    });

    lastResponse = response;
    console.log(`[Gemini] Attempt ${attempt}/${maxAttempts} - status ${response.status}`);

    // Retry only for transient cases (rate-limit / server errors)
    if (response.status === 429 || response.status >= 500) {
      if (attempt < maxAttempts) {
        const backoffMs = 700 * Math.pow(2, attempt - 1);
        console.warn(
          `[Gemini] transient status ${response.status}, retrying in ${backoffMs}ms`
        );
        await sleep(backoffMs);
        continue;
      }
      console.error(
        `[Gemini] exhausted retries with transient status ${response.status}`
      );
    }

    return response;
  }

  console.error("[Gemini] no response returned, using last response fallback");
  return lastResponse!;
}

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const arrayBuffer = await req.arrayBuffer();
    const decode = new TextDecoder("utf-8").decode(arrayBuffer);
    const { description, location, category, mode, report_id } = JSON.parse(decode);

    const supabase = createClient(Deno.env.get("MY_SUPABASE_URL")!, Deno.env.get("MY_SUPABASE_KEY")!);
    const geminiKey = Deno.env.get("MY_GEMINI_KEY")!;

    const MODEL_NAME = "gemini-2.0-flash-lite";
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${MODEL_NAME}:generateContent?key=${geminiKey}`;

    // ── Default fallback (ถ้า AI ล้มเหลว) ──────────────────────────────────
    let aiResult = {
      summary: "รอเจ้าหน้าที่ตรวจสอบ",
      admin_action: "โปรดตรวจสอบรายละเอียดและหลักฐานประกอบ จากนั้นกำหนดสถานะและแนวทางดำเนินการตามนโยบายของเคสนี้",
      urgency: 1.0,   // ← ค่า default ชัดเจน เป็น number เสมอ
      is_spam: false,
    };

    // ── เรียก Gemini ────────────────────────────────────────────────────────
    const aiPayload = {
      contents: [{
        parts: [{
          text: [
            `วิเคราะห์เหตุการณ์นี้: "${description}"`,
            `หมวด: ${category}, สถานที่: ${location}`,
            `ตอบเป็น JSON เท่านั้น ห้ามมี markdown:`,
            `{"summary":"สรุปภาษาไทย 1-2 ประโยค","admin_action":"แนวทางปฏิบัติสำหรับผู้ดูแลระบบแบบสุภาพและเป็นทางการ 1 ประโยค","urgency":3.5,"is_spam":false}`,
            `urgency ต้องเป็น number ระหว่าง 1.0 ถึง 5.0 เสมอ`,
            `admin_action ต้องบอกสิ่งที่ผู้ดูแลระบบควรทำต่ออย่างชัดเจน สุภาพ และเป็นทางการ`,
          ].join("\n"),
        }],
      }],
      generationConfig: {
        response_mime_type: "application/json",
        temperature: 0.1,
      },
    };

    const aiRes = await callGeminiWithRetry(url, aiPayload, 3);

    if (aiRes.ok) {
      const data = await aiRes.json();
      const rawText: string = data.candidates?.[0]?.content?.parts?.[0]?.text ?? "";

      // ── Parse อย่าง robust: ลบ markdown fences ก่อน ──────────────────────
      const cleaned = rawText.replace(/```json|```/gi, "").trim();

      try {
        const parsed = JSON.parse(cleaned);

        // urgency: รับทั้ง number และ string, clamp ไว้ใน 1.0-5.0
        const rawUrgency = parsed.urgency;
        const parsedUrgency = typeof rawUrgency === "number"
          ? rawUrgency
          : parseFloat(String(rawUrgency));

        aiResult = {
          summary: typeof parsed.summary === "string" && parsed.summary.trim()
            ? parsed.summary.trim()
            : aiResult.summary,
          admin_action: typeof parsed.admin_action === "string" && parsed.admin_action.trim()
            ? parsed.admin_action.trim()
            : aiResult.admin_action,
          // ถ้า parse ได้ NaN หรืออยู่นอกช่วง → ใช้ 1.0 เป็น default
          urgency: isNaN(parsedUrgency)
            ? 1.0
            : Math.min(5.0, Math.max(1.0, parsedUrgency)),
          is_spam: parsed.is_spam === true,
        };
      } catch (_parseErr) {
        // JSON parse ล้มเหลว → ใช้ default เดิม
        console.error("JSON parse error:", _parseErr, "raw:", rawText);
      }
    } else {
      const errStatus = aiRes.status;
      aiResult.summary = errStatus === 429
        ? "AI คิวเต็ม (ประมวลผลภายหลัง)"
        : `AI error ${errStatus}`;
      const errBody = await aiRes.text();
      console.error("Gemini HTTP error:", errStatus, "body:", errBody);
    }

    if (mode === "reanalyze") {
      if (!report_id) {
        return new Response(JSON.stringify({
          decision: "ERROR",
          message: "Missing report_id for reanalyze mode",
          is_flagged: false,
          urgency_score: 0.0,
        }), { status: 400, headers: corsHeaders });
      }

      const { error: updateError } = await supabase
        .from("reports")
        .update({
          ai_summary: aiResult.summary,
          admin_action: aiResult.admin_action,
          urgency_score: aiResult.urgency,
          is_flagged: aiResult.is_spam,
        })
        .eq("id", report_id);

      if (updateError) {
        if (isMissingAdminActionColumnError(updateError)) {
          const { error: fallbackUpdateError } = await supabase
            .from("reports")
            .update({
              ai_summary: aiResult.summary,
              urgency_score: aiResult.urgency,
              is_flagged: aiResult.is_spam,
            })
            .eq("id", report_id);

          if (fallbackUpdateError) throw fallbackUpdateError;
        } else {
          throw updateError;
        }
      }

      return new Response(JSON.stringify({
        decision: aiResult.is_spam
          ? "REJECT"
          : aiResult.urgency >= 4.0 ? "FLAG" : "ACCEPT",
        ai_summary: aiResult.summary,
        admin_action: aiResult.admin_action,
        is_flagged: aiResult.is_spam,
        urgency_score: aiResult.urgency,
        message: "AI analysis updated",
      }), {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
      });
    }

    // Prevent accidental duplicate inserts from rapid retries by reusing
    // a very recent report with the same core payload.
    const dedupeWindowMs = 2 * 60 * 1000;
    const sinceIso = new Date(Date.now() - dedupeWindowMs).toISOString();
    const { data: recentDup, error: dedupeError } = await supabase
      .from("reports")
      .select("tracking_id, ai_summary, urgency_score, is_flagged, created_at")
      .eq("description", description)
      .eq("location", location || "")
      .eq("category", category || "General")
      .gte("created_at", sinceIso)
      .order("created_at", { ascending: false })
      .limit(1)
      .maybeSingle();

    if (dedupeError) {
      console.error("Dedupe lookup error:", dedupeError);
    }

    if (recentDup?.tracking_id) {
      return new Response(JSON.stringify({
        decision: (recentDup.is_flagged === true)
          ? "REJECT"
          : (Number(recentDup.urgency_score ?? 0) >= 4.0 ? "FLAG" : "ACCEPT"),
        tracking_id: recentDup.tracking_id,
        ai_summary: recentDup.ai_summary ?? aiResult.summary,
        admin_action: aiResult.admin_action,
        is_flagged: recentDup.is_flagged === true,
        urgency_score: Number(recentDup.urgency_score ?? aiResult.urgency),
        message: "Duplicate report detected; reused existing tracking ID",
      }), {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
      });
    }

    const trackingId = `CC-${Math.floor(100000 + Math.random() * 900000)}`;

    // ── Insert ลง Supabase ────────────────────────────────────────────────
    const { error: dbError } = await supabase.from("reports").insert({
      description,
      location: location || "",
      category: category || "General",
      status: aiResult.is_spam ? "REJECTED" : "PENDING",
      tracking_id: trackingId,
      ai_summary: aiResult.summary,
      admin_action: aiResult.admin_action,
      urgency_score: aiResult.urgency,   // ← number เสมอ, ไม่มีทาง null/NaN
      is_flagged: aiResult.is_spam,
      created_at: new Date().toISOString(),
    });

    if (dbError) {
      if (isMissingAdminActionColumnError(dbError)) {
        const { error: fallbackInsertError } = await supabase.from("reports").insert({
          description,
          location: location || "",
          category: category || "General",
          status: aiResult.is_spam ? "REJECTED" : "PENDING",
          tracking_id: trackingId,
          ai_summary: aiResult.summary,
          urgency_score: aiResult.urgency,
          is_flagged: aiResult.is_spam,
          created_at: new Date().toISOString(),
        });

        if (fallbackInsertError) throw fallbackInsertError;
      } else {
        throw dbError;
      }
    }

    // ── Response กลับ Flutter ──────────────────────────────────────────────
    return new Response(JSON.stringify({
      decision: aiResult.is_spam
        ? "REJECT"
        : aiResult.urgency >= 4.0 ? "FLAG" : "ACCEPT",
      tracking_id: trackingId,
      ai_summary: aiResult.summary,
      admin_action: aiResult.admin_action,
      is_flagged: aiResult.is_spam,
      urgency_score: aiResult.urgency,   // ← ส่งกลับเป็น number เสมอ
      message: aiResult.is_spam
        ? "รายงานของคุณเข้าข่ายสแปม"
        : "รับเรื่องเรียบร้อยแล้ว",
    }), {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
    });

  } catch (err) {
    return new Response(JSON.stringify({
      decision: "ERROR",
      message: (err as Error).message,
      is_flagged: false,
      urgency_score: 0.0,
    }), { status: 500, headers: corsHeaders });
  }
});