//! Daily usage read from every local transcript. Nothing leaves this Mac.
use crate::{
    pricing::{self, Tokens},
    state::s,
    Callback,
};
use serde::Serialize;
use serde_json::Value;
use std::{
    collections::{BTreeMap, HashMap, HashSet},
    fs,
    io::{BufRead, BufReader},
    path::{Path, PathBuf},
    sync::{Mutex, OnceLock},
    time::SystemTime,
};
const DAYS: i64 = 30;

#[derive(Clone)]
struct Row {
    day: String,
    model: String,
    tokens: Tokens,
}
#[derive(Clone, Default)]
struct Day {
    prompts: usize,
    files: HashSet<String>,
    first: String,
    last: String,
}
#[derive(Clone, Default)]
struct File {
    session: String,
    title: String,
    prompt: String,
    cwd: String,
    branch: String,
    rows: HashMap<String, Row>,
    days: BTreeMap<String, Day>,
}
#[derive(Serialize)]
pub struct Entry {
    pub day: String,
    pub project: String,
    pub model: String,
    pub input: u64,
    pub output: u64,
    pub cost: f64,
    /// Tokens whose model has no known rate.
    pub unpriced: u64,
}
#[derive(Serialize)]
pub struct Work {
    pub id: String,
    pub day: String,
    pub cwd: String,
    pub branch: String,
    pub title: String,
    pub prompts: usize,
    pub files: Vec<String>,
    pub cost: f64,
    pub first: String,
    pub last: String,
}
#[derive(Serialize)]
pub struct Report {
    pub today: String,
    pub entries: Vec<Entry>,
    pub work: Vec<Work>,
}
type Cache = HashMap<PathBuf, (SystemTime, u64, File)>;
static CACHE: OnceLock<Mutex<Cache>> = OnceLock::new();

fn local(stamp: &str) -> Option<(String, String)> {
    let t = chrono::DateTime::parse_from_rfc3339(stamp)
        .ok()?
        .with_timezone(&chrono::Local);
    Some((t.format("%F").to_string(), t.format("%H:%M").to_string()))
}
/// Claude Code names a transcript folder after the folder the session belongs to.
fn folder_name(cwd: &str) -> String {
    let keep = |c: char| if c.is_ascii_alphanumeric() { c } else { '-' };
    cwd.chars().map(keep).collect()
}
fn parse(path: &Path) -> Option<File> {
    let mut f = File::default();
    let mut own = false;
    let lines = BufReader::new(fs::File::open(path).ok()?).split(b'\n');
    for line in lines.map_while(Result::ok) {
        let Ok(v) = serde_json::from_slice::<Value>(&line) else {
            continue;
        };
        let title = [s(&v, "customTitle"), s(&v, "aiTitle")];
        if let Some(t) = title.iter().find(|t| !t.is_empty()) {
            f.title = t.to_string();
        }
        let kind = s(&v, "type");
        if !matches!(kind, "user" | "assistant") {
            continue;
        }
        let Some((day, time)) = local(s(&v, "timestamp")) else {
            continue;
        };
        if f.session.is_empty() {
            f.session = s(&v, "sessionId").into();
        }
        // `claude --resume` only finds the session from that folder.
        let cwd = s(&v, "cwd");
        if !own && !cwd.is_empty() && f.cwd != cwd {
            let name = folder_name(cwd);
            own = path.iter().any(|p| p == name.as_str());
            f.cwd = cwd.into();
        }
        if !s(&v, "gitBranch").is_empty() {
            f.branch = s(&v, "gitBranch").into();
        }
        let m = &v["message"];
        let blocks = m["content"].as_array().map(Vec::as_slice).unwrap_or_default();
        let entry = f.days.entry(day.clone()).or_default();
        if entry.first.is_empty() {
            entry.first = time.clone();
        }
        entry.last = time;
        if kind == "user" {
            let text = m["content"].as_str().or_else(|| {
                let t = blocks.iter().find(|b| b["type"] == "text")?;
                t["text"].as_str()
            });
            let own = v["isMeta"] != true && v["isSidechain"] != true;
            let text = text.filter(|_| own).map(crate::state::request);
            if let Some(t) = text.filter(|t| !t.is_empty()) {
                entry.prompts += 1;
                if f.prompt.is_empty() {
                    f.prompt = t.split_whitespace().collect::<Vec<_>>().join(" ");
                    f.prompt = f.prompt.chars().take(140).collect();
                }
            }
            continue;
        }
        for b in blocks.iter().filter(|b| b["type"] == "tool_use") {
            if matches!(s(b, "name"), "Edit" | "Write" | "MultiEdit" | "NotebookEdit") {
                let path = [s(&b["input"], "file_path"), s(&b["input"], "notebook_path")];
                if let Some(p) = path.iter().find(|p| !p.is_empty()) {
                    entry.files.insert(p.to_string());
                }
            }
        }
        let model = s(m, "model");
        if let Some(tokens) = pricing::usage(model, &m["usage"]) {
            let id = s(m, "id");
            let key = if id.is_empty() { s(&v, "uuid") } else { id };
            f.rows.insert(
                key.into(),
                Row {
                    day,
                    model: model.into(),
                    tokens,
                },
            );
        }
    }
    Some(f)
}
pub fn build(root: &Path) -> Report {
    let mut paths = HashSet::new();
    crate::history::files(&root.join("projects"), &mut paths);
    let now = chrono::Local::now();
    let oldest = (now - chrono::Duration::days(DAYS - 1)).format("%F").to_string();
    let age = std::time::Duration::from_secs(86400 * (DAYS as u64 + 1));
    let mut cache = CACHE.get_or_init(Default::default).lock().unwrap();
    cache.retain(|p, _| paths.contains(p));
    for p in paths {
        let Ok(m) = p.metadata() else { continue };
        let Ok(t) = m.modified() else { continue };
        if t.elapsed().is_ok_and(|e| e > age)
            || cache.get(&p).is_some_and(|c| c.0 == t && c.1 == m.len())
        {
            continue;
        }
        if let Some(f) = parse(&p) {
            cache.insert(p, (t, m.len(), f));
        }
    }
    let mut files: Vec<_> = cache.iter().collect();
    files.sort_by_key(|(p, c)| (c.0, p.as_path()));
    // Resumed sessions copy earlier messages, so a message id counts only once.
    let mut seen = HashSet::new();
    let mut totals: BTreeMap<(String, String, String), Entry> = BTreeMap::new();
    let mut work: BTreeMap<(String, String), Work> = BTreeMap::new();
    for (_, (_, _, f)) in files {
        for (key, row) in f.rows.iter().filter(|(_, r)| r.day >= oldest) {
            if !seen.insert(key.as_str()) {
                continue;
            }
            let id = (row.day.clone(), f.cwd.clone(), row.model.clone());
            let e = totals.entry(id).or_insert_with(|| Entry {
                day: row.day.clone(),
                project: f.cwd.clone(),
                model: row.model.clone(),
                input: 0,
                output: 0,
                cost: 0.,
                unpriced: 0,
            });
            let t = row.tokens;
            e.input += t.prompt();
            e.output += t.output;
            match t.cost {
                Some(c) => {
                    e.cost += c;
                    if let Some(w) = work.get_mut(&(row.day.clone(), f.session.clone())) {
                        w.cost += c;
                    } else {
                        work.insert(
                            (row.day.clone(), f.session.clone()),
                            blank(&row.day, &f.session, c),
                        );
                    }
                }
                None => e.unpriced += t.prompt() + t.output,
            }
        }
        for (day, d) in f.days.iter().filter(|(day, _)| **day >= oldest) {
            let w = work
                .entry((day.clone(), f.session.clone()))
                .or_insert_with(|| blank(day, &f.session, 0.));
            w.prompts += d.prompts;
            w.files.extend(d.files.iter().cloned());
            if w.first.is_empty() || d.first < w.first {
                w.first = d.first.clone();
            }
            w.last = w.last.clone().max(d.last.clone());
            let title = if f.title.is_empty() { &f.prompt } else { &f.title };
            if w.title.is_empty() || d.prompts > 0 && !title.is_empty() {
                w.title = title.clone();
            }
            if w.cwd.is_empty() || d.prompts > 0 {
                w.cwd = f.cwd.clone();
                w.branch = f.branch.clone();
            }
        }
    }
    let mut work: Vec<_> = work.into_values().filter(|w| w.prompts > 0).collect();
    for w in &mut work {
        w.files.sort();
        w.files.dedup();
    }
    work.sort_by(|a, b| (&b.day, &b.last).cmp(&(&a.day, &a.last)));
    Report {
        today: now.format("%F").to_string(),
        entries: totals.into_values().collect(),
        work,
    }
}
fn blank(day: &str, id: &str, cost: f64) -> Work {
    Work {
        id: id.into(),
        day: day.into(),
        cwd: String::new(),
        branch: String::new(),
        title: String::new(),
        prompts: 0,
        files: vec![],
        cost,
        first: String::new(),
        last: String::new(),
    }
}
#[no_mangle]
pub extern "C" fn office_report(callback: Callback) {
    std::thread::spawn(move || {
        let bytes = serde_json::to_vec(&build(&crate::root())).unwrap();
        callback(bytes.as_ptr().cast(), bytes.len())
    });
}
#[test]
fn counts_each_message_once() {
    let root = std::env::temp_dir().join(uuid::Uuid::new_v4().to_string());
    let dir = root.join("projects/-repo");
    fs::create_dir_all(&dir).unwrap();
    let now = chrono::Utc::now().to_rfc3339();
    let line = |id: &str, session: &str| {
        format!(
            r#"{{"type":"assistant","sessionId":"{session}","cwd":"/repo","timestamp":"{now}","message":{{"id":"{id}","model":"claude-opus-5-6","usage":{{"input_tokens":1000000,"output_tokens":0}},"content":[{{"type":"tool_use","name":"Edit","input":{{"file_path":"/repo/a"}}}}]}}}}"#
        )
    };
    let ask = |session: &str| {
        format!(
            r#"{{"type":"user","sessionId":"{session}","cwd":"/repo","timestamp":"{now}","message":{{"content":"Düzelt"}}}}"#
        )
    };
    fs::write(
        dir.join("a.jsonl"),
        format!("{}\n{}\n{}\n", ask("a"), line("m1", "a"), line("m1", "a")),
    )
    .unwrap();
    let moved = ask("c").replace("/repo", "/repo/sub");
    fs::write(dir.join("c.jsonl"), format!("{}\n{moved}\n", ask("c"))).unwrap();
    fs::write(
        dir.join("b.jsonl"),
        format!("{}\n{}\n{}\n", ask("b"), line("m1", "b"), line("m2", "b")),
    )
    .unwrap();
    let r = build(&root);
    assert_eq!(r.entries.len(), 1);
    assert_eq!((r.entries[0].input, r.entries[0].cost), (2_000_000, 8.));
    assert_eq!(r.work.len(), 3);
    assert!(r.work.iter().all(|w| w.cwd == "/repo" && w.title == "Düzelt"));
    assert_eq!(r.work.iter().filter(|w| w.files == ["/repo/a"]).count(), 2);
    assert_eq!(r.work.iter().map(|w| w.cost).sum::<f64>(), 8.);
    fs::remove_dir_all(root).unwrap();
}
