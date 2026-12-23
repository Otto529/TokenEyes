use super::{count, files, lines, timestamp, Snapshot, Tokens};
use serde_json::Value;
use std::{
    collections::HashMap,
    fs,
    path::{Path, PathBuf},
};

struct Log {
    path: PathBuf,
    session: Option<String>,
    project: String,
}

fn gemini_logs(home: &Path, out: &mut Snapshot) -> Vec<Log> {
    let mut logs = vec![];
    let mut workspaces = HashMap::new();
    for app in ["antigravity", "antigravity-ide", "antigravity-cli"] {
        let root = home.join(".gemini").join(app);
        let history = root.join("history.jsonl");
        if history.is_file() {
            lines(&history, out, |line, _| {
                if let Ok(row) = serde_json::from_str::<Value>(line) {
                    if let (Some(id), Some(path)) = (
                        row["conversationId"].as_str(),
                        row["workspace"].as_str().filter(|s| !s.is_empty()),
                    ) {
                        workspaces.insert(id.to_owned(), path.to_owned());
                    }
                }
                true
            });
        }
        let brain = root.join("brain");
        if !brain.exists() {
            continue;
        }
        let Ok(entries) = fs::read_dir(brain) else {
            out.incomplete = true;
            continue;
        };
        for entry in entries {
            let Ok(entry) = entry else {
                out.incomplete = true;
                continue;
            };
            let path = entry.path().join(".system_generated/logs/transcript.jsonl");
            if path.is_file() {
                logs.push((path, entry.file_name().to_string_lossy().into_owned()));
            }
        }
    }
    logs.into_iter()
        .map(|(path, id)| Log {
            path,
            project: workspaces
                .get(&id)
                .cloned()
                .unwrap_or_else(|| format!("会话 {id}")),
            session: Some(id),
        })
        .collect()
}

pub(super) fn read(home: &Path, gemini: bool, out: &mut Snapshot) {
    let logs = if gemini {
        gemini_logs(home, out)
    } else {
        files(&home.join(".claude/projects"), out)
            .into_iter()
            .map(|path| Log {
                project: path
                    .parent()
                    .and_then(Path::file_name)
                    .unwrap_or_default()
                    .to_string_lossy()
                    .into_owned(),
                session: None,
                path,
            })
            .collect()
    };
    let mut records = HashMap::new();
    for Log {
        path,
        session,
        mut project,
    } in logs
    {
        let mut index = 0;
        lines(&path, out, |line, out| {
            let i = index;
            index += 1;
            let Ok(row) = serde_json::from_str::<Value>(line) else {
                out.incomplete = true;
                return true;
            };
            if let Some(dir) = row["cwd"]
                .as_str()
                .or_else(|| row["workspacePaths"][0].as_str())
                .or_else(|| row["workspace_paths"][0].as_str())
                .filter(|s| !s.is_empty())
            {
                project = dir.into();
            }
            let (key, usage, model, stamp, cache) = if let Some(id) = &session {
                let model = row["model"].as_str().unwrap_or_default();
                if row["type"] != "PLANNER_RESPONSE"
                    || !model.to_ascii_lowercase().contains("gemini")
                {
                    return true;
                }
                (
                    format!("{}:{}", id, row["step_index"].as_i64().unwrap_or(i)),
                    &row,
                    model,
                    &row["created_at"],
                    "cache_read_tokens",
                )
            } else {
                let msg = &row["message"];
                if row["type"] != "assistant" || !msg["usage"].is_object() {
                    return true;
                }
                let id = msg["id"]
                    .as_str()
                    .or_else(|| row["uuid"].as_str())
                    .map(str::to_owned)
                    .unwrap_or_else(|| format!("{}:{i}", path.display()));
                (
                    id,
                    &msg["usage"],
                    msg["model"].as_str().unwrap_or_default(),
                    &row["timestamp"],
                    "cache_read_input_tokens",
                )
            };
            let cached = |key: &str| {
                if usage[key].is_null() {
                    Some(0)
                } else {
                    count(&usage[key])
                }
            };
            let (Some(date), Some(input), Some(output), Some(read), Some(written)) = (
                timestamp(stamp),
                count(&usage["input_tokens"]),
                count(&usage["output_tokens"]),
                cached(cache),
                cached("cache_creation_input_tokens"),
            ) else {
                out.incomplete = true;
                return true;
            };
            let input = input + read + written;
            let tokens = Tokens {
                input,
                output,
                total: input + output,
            };
            // Streaming fragments can repeat a response with increasing counters.
            let entry = records
                .entry(key)
                .or_insert_with(|| (date, project.clone(), model.to_owned(), tokens));
            if tokens.total > entry.3.total {
                *entry = (date, project.clone(), model.to_owned(), tokens);
            }
            true
        });
    }
    for (date, project, model, tokens) in records.into_values() {
        out.record(date, &project, &model, tokens);
    }
}
