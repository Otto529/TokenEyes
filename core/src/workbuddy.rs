use super::{count, files, lines, Snapshot, Tokens};
use chrono::{DateTime, Local};
use rusqlite::{Connection, OpenFlags};
use serde::Serialize;
use serde_json::Value;
use std::{
    collections::{HashMap, HashSet},
    path::Path,
};

#[derive(Clone, Copy, Serialize)]
struct Context {
    used: i64,
    size: i64,
}

#[derive(Serialize)]
pub(super) struct Call {
    #[serde(rename = "dateMs")]
    date_ms: i64,
    project: String,
    model: String,
    credit: Option<f64>,
    reset: Option<f64>,
    context: Option<Context>,
}

struct Session {
    context: Option<Context>,
    credits: HashMap<String, f64>,
}

fn sessions(path: &Path) -> rusqlite::Result<HashMap<String, Session>> {
    let db = Connection::open_with_flags(path, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    let mut query = db.prepare("SELECT session_id, used, size, credit_json FROM session_usage")?;
    let rows = query.query_map([], |row| {
        let context = match (row.get(1), row.get(2)) {
            (Ok(used), Ok(size)) if used >= 0 && size > 0 => Some(Context { used, size }),
            _ => None,
        };
        let credits = row
            .get::<_, String>(3)
            .ok()
            .and_then(|s| serde_json::from_str(&s).ok())
            .unwrap_or_default();
        Ok((row.get(0)?, Session { context, credits }))
    })?;
    rows.collect()
}

pub(super) fn read(root: &Path, out: &mut Snapshot) {
    let sessions = sessions(&root.join("workbuddy.db")).unwrap_or_default();
    let mut messages: HashMap<String, (Call, Tokens, Option<String>)> = HashMap::new();
    for file in files(&root.join("projects"), out) {
        let fallback = file
            .parent()
            .and_then(Path::file_name)
            .unwrap_or_default()
            .to_string_lossy();
        lines(&file, out, |line, out| {
            let Ok(row) = serde_json::from_str::<Value>(line) else {
                out.incomplete = true;
                return true;
            };
            let provider = &row["providerData"];
            let usage = &provider["usage"];
            if row["type"] != "message" || row["role"] != "assistant" || !usage.is_object() {
                return true;
            }
            let id = provider["messageId"]
                .as_str()
                .or_else(|| row["id"].as_str())
                .filter(|s| !s.is_empty());
            let ms = row["timestamp"]
                .as_i64()
                .filter(|t| (1_000_000_000_000..=10_000_000_000_000).contains(t));
            let (Some(id), Some(ms), Some(input), Some(output), Some(total)) = (
                id,
                ms,
                count(&usage["inputTokens"]),
                count(&usage["outputTokens"]),
                count(&usage["totalTokens"]),
            ) else {
                out.incomplete = true;
                return true;
            };
            let project = row["cwd"].as_str().unwrap_or(&fallback);
            let model = provider["requestModelName"]
                .as_str()
                .or_else(|| provider["model"].as_str())
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("未知模型");
            let raw = &provider["rawUsage"];
            let reset = &raw["quota"]["reset_at"];
            let reset = reset
                .as_f64()
                .or_else(|| reset.as_str()?.parse().ok())
                .filter(|s| (1e9..=1e10).contains(s));
            let session = row["sessionId"].as_str().and_then(|id| sessions.get(id));
            let charge = ["conversationRequestId", "traceId"].iter().find_map(|key| {
                let request = provider[*key].as_str()?;
                Some((request, *session?.credits.get(request)?))
            });
            // A copied turn may appear before the original with only a raw estimate.
            if let Some((existing, _, request)) = messages.get(id) {
                if request.is_some()
                    || (charge.is_none() && (existing.context.is_some() || session.is_none()))
                {
                    return true;
                }
            }
            let call = Call {
                date_ms: ms,
                project: project.into(),
                model: model.into(),
                credit: charge
                    .map(|(_, value)| value)
                    .or_else(|| raw["credit"].as_f64()),
                reset,
                context: session.and_then(|s| s.context),
            };
            messages.insert(
                id.into(),
                (
                    call,
                    Tokens {
                        input,
                        output,
                        total,
                    },
                    charge.map(|(key, _)| key.to_owned()),
                ),
            );
            true
        });
    }
    // Several model calls may share one billed request. Attribute it to the first.
    let mut billed = HashSet::new();
    let mut messages: Vec<_> = messages.into_iter().collect();
    messages
        .sort_by(|(id, (a, _, _)), (other, (b, _, _))| (a.date_ms, id).cmp(&(b.date_ms, other)));
    for (_, (mut call, tokens, request)) in messages {
        if request.is_some_and(|key| !billed.insert(key)) {
            call.credit = Some(0.0);
        }
        if let Some(date) = DateTime::from_timestamp_millis(call.date_ms) {
            out.record(
                date.with_timezone(&Local),
                &call.project,
                &call.model,
                tokens,
            );
        }
        out.buddy_calls.push(call);
    }
}
